import Foundation
import SwiftData
import Observation

/// Скачивания аудио и обложек. Прогресс живёт только в памяти (на экране),
/// а результат — имя файла — сохраняется в Track (SwiftData).
@MainActor
@Observable
final class DownloadManager {
    enum State: Equatable {
        case queued
        case downloading(Double)
        case failed(String)
    }

    /// Состояние по ключу песни ("youtube:ID"). Нет ключа — не качается.
    private(set) var states: [String: State] = [:]
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]

    func state(for track: Track) -> State? { states[track.key] }

    func download(_ track: Track, in context: ModelContext) {
        let key = track.key
        guard track.audioFileName == nil || !fileExists(track), tasks[key] == nil else { return }
        guard let provider = ServiceRegistry.downloadProvider(for: track.service) else {
            states[key] = .failed(ServiceError.unknownService(track.service).localizedDescription)
            return
        }
        LibraryFiles.prepare()
        states[key] = .queued

        let trackID = track.serviceTrackID
        let base = LibraryFiles.baseName(service: track.service, trackID: trackID)
        let thumbnail = track.thumbnailURL

        tasks[key] = Task {
            // Обложка — необязательна: её ошибка не отменяет скачивание (как в Windows-версии).
            if track.artworkFileName == nil, let thumbnail,
               let name = await Self.downloadArtwork(from: thumbnail, baseName: base) {
                track.artworkFileName = name
                try? context.save()
            }
            do {
                let fileName = base + ".m4a"
                try await provider.downloadAudio(trackID: trackID, to: LibraryFiles.audioURL(fileName)) { value in
                    Task { @MainActor in
                        if self.tasks[key] != nil { self.states[key] = .downloading(value) }
                    }
                }
                track.audioFileName = fileName
                try? context.save()
                states[key] = nil
            } catch is CancellationError {
                states[key] = nil
            } catch {
                states[key] = .failed(error.localizedDescription)
            }
            tasks[key] = nil
        }
    }

    func cancel(_ track: Track) {
        tasks[track.key]?.cancel()
    }

    func fileExists(_ track: Track) -> Bool {
        guard let name = track.audioFileName else { return false }
        return FileManager.default.fileExists(atPath: LibraryFiles.audioURL(name).path)
    }

    nonisolated private static func downloadArtwork(from urlText: String, baseName: String) async -> String? {
        guard let url = URL(string: urlText),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty,
              data.count <= 6 * 1024 * 1024 else { return nil }
        let name = baseName + ".jpg"
        do {
            try data.write(to: LibraryFiles.artworkURL(name), options: .atomic)
            return name
        } catch {
            return nil
        }
    }
}
