import Foundation
import AVFoundation
import MediaPlayer
import Observation
import UIKit

/// Офлайн-плеер: играет только скачанные файлы. Очередь фиксируется при запуске,
/// как в Windows-версии: песни, добавленные позже, попадут в неё при новом запуске.
@MainActor
@Observable
final class PlayerController {
    private(set) var queue: [Track] = []
    private(set) var index = 0
    private(set) var isPlaying = false
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0
    var showFullPlayer = false

    var current: Track? { queue.indices.contains(index) ? queue[index] : nil }
    var hasNext: Bool { index + 1 < queue.count }

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
                                                      queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.currentTime = time.seconds.isFinite ? time.seconds : 0
                // Файл YouTube (DASH m4a) сообщает AVPlayer неверную длительность — примерно вдвое больше.
                // Поэтому берём длительность из каталога, а длительность файла — только если её нет.
                let known = Double(self.current?.durationSeconds ?? 0)
                if known > 0 {
                    self.duration = known
                    if self.isPlaying, self.currentTime >= known - 0.25 { self.next() }
                } else if let item = self.player.currentItem, item.duration.seconds.isFinite {
                    self.duration = item.duration.seconds
                }
            }
        }
        setupRemoteCommands()
    }

    /// Запуск с песни `track`; очередь — скачанные песни списка, начиная с порядка списка.
    func play(_ track: Track, in list: [Track]) {
        let playable = list.filter { isPlayable($0) }
        guard let start = playable.firstIndex(where: { $0.key == track.key }) else { return }
        queue = playable
        load(start)
    }

    func isPlayable(_ track: Track) -> Bool {
        guard let name = track.audioFileName else { return false }
        return FileManager.default.fileExists(atPath: LibraryFiles.audioURL(name).path)
    }

    func togglePlay() {
        guard current != nil else { return }
        if isPlaying { player.pause() } else { player.play() }
        isPlaying.toggle()
        updateNowPlaying()
    }

    func next() {
        guard hasNext else {
            player.pause(); isPlaying = false; seek(to: 0)
            return
        }
        load(index + 1)
    }

    func previous() {
        if currentTime > 3 || index == 0 { seek(to: 0) } else { load(index - 1) }
    }

    func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
        currentTime = seconds
        updateNowPlaying()
    }

    private func load(_ newIndex: Int) {
        guard queue.indices.contains(newIndex), let name = queue[newIndex].audioFileName else { return }
        index = newIndex
        let item = AVPlayerItem(url: LibraryFiles.audioURL(name))
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
                                                             object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.next() }   // следующий трек очереди
        }
        player.replaceCurrentItem(with: item)
        currentTime = 0
        duration = Double(queue[newIndex].durationSeconds)
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        updateNowPlaying()
    }

    // MARK: Экран блокировки и пульт

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { if self?.isPlaying == false { self?.togglePlay() } }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { if self?.isPlaying == true { self?.togglePlay() } }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.togglePlay() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            MainActor.assumeIsolated { self?.seek(to: event.positionTime) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let track = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let name = track.artworkFileName,
           let image = UIImage(contentsOfFile: LibraryFiles.artworkURL(name).path) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
