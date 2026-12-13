import SwiftUI

/// Мини-плеер над вкладками — виден на всех экранах, пока что-то играет.
struct MiniPlayerView: View {
    @Environment(PlayerController.self) private var player

    var body: some View {
        if let track = player.current {
            HStack(spacing: 12) {
                ArtworkView(track: track, size: 40, cornerRadius: 6)
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button { player.togglePlay() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3)
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.title3)
                }
                .disabled(!player.hasNext)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
            .contentShape(Rectangle())
            .onTapGesture { player.showFullPlayer = true }
        }
    }
}

extension View {
    /// Оставляет место под мини-плеер внизу экрана.
    func miniPlayerInset() -> some View {
        safeAreaInset(edge: .bottom) { MiniPlayerView() }
    }
}

/// Полный плеер.
struct PlayerView: View {
    @Environment(PlayerController.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var scrubbing: Double?

    var body: some View {
        VStack(spacing: 24) {
            Capsule().fill(.secondary.opacity(0.4)).frame(width: 40, height: 5).padding(.top, 8)
            if let track = player.current {
                ArtworkView(track: track, size: 300, cornerRadius: 18)
                    .shadow(radius: 12, y: 6)
                    .padding(.top, 20)

                VStack(spacing: 6) {
                    Text(track.title).font(.title3.bold()).multilineTextAlignment(.center).lineLimit(2)
                    Text(track.artist).font(.body).foregroundStyle(.secondary)
                }
                .padding(.horizontal)

                VStack(spacing: 4) {
                    Slider(value: Binding(get: { scrubbing ?? player.currentTime },
                                          set: { scrubbing = $0 }),
                           in: 0...max(player.duration, 1)) { editing in
                        if !editing, let value = scrubbing {
                            player.seek(to: value)
                            scrubbing = nil
                        }
                    }
                    HStack {
                        Text(formatTime(scrubbing ?? player.currentTime))
                        Spacer()
                        Text("-" + formatTime(max(0, player.duration - (scrubbing ?? player.currentTime))))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 28)

                HStack(spacing: 48) {
                    Button { player.previous() } label: { Image(systemName: "backward.fill") }
                    Button { player.togglePlay() } label: {
                        Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 64))
                    }
                    Button { player.next() } label: { Image(systemName: "forward.fill") }
                        .disabled(!player.hasNext)
                }
                .font(.title)
                .buttonStyle(.plain)

                Text("Очередь: \(player.index + 1) из \(player.queue.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Spacer()
                Text("Ничего не играет").foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = Int(seconds.isFinite ? seconds : 0)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
