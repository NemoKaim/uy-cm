import SwiftUI
import SwiftData

/// Экран 3 плана сборки: «Добавить в плейлист».
/// Неделя 12: плейлисты из SwiftData; песня сохраняется в каталог и скачивается.
struct AddToPlaylistView: View {
    let result: SearchResult

    @Environment(\.modelContext) private var context
    @Environment(DownloadManager.self) private var downloads
    @Query(sort: \Playlist.sortIndex) private var playlists: [Playlist]

    @State private var showNewPlaylist = false
    /// Куда добавили песню на этом экране.
    @State private var addedTo: Playlist?

    /// Песня в каталоге, если её уже добавляли раньше.
    private var track: Track? { LibraryActions.existingTrack(key: result.key, in: context) }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    ArtworkView(localFile: track?.artworkFileName, remoteURL: result.thumbnailURL, size: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(result.title).font(.headline)
                        Text([result.artist, result.serviceTitle, result.durationText]
                                .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Label("Аудио скачается на устройство и будет играть без интернета.",
                      systemImage: "arrow.down.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Выберите плейлист") {
                if playlists.isEmpty {
                    Text("Плейлистов пока нет — создайте первый.")
                        .foregroundStyle(.secondary)
                }
                ForEach(playlists) { playlist in
                    let already = playlist.contains(trackKey: result.key)
                    Button {
                        add(to: playlist)
                    } label: {
                        HStack(spacing: 12) {
                            PlaylistIcon(color: playlist.color, size: 36)
                            VStack(alignment: .leading) {
                                Text(playlist.name)
                                Text(tracksCountText(playlist.entries.count))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if already {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                    // Песня уже в этом плейлисте — второй раз не добавить.
                    .disabled(already || addedTo != nil)
                }

                Button {
                    showNewPlaylist = true
                } label: {
                    Label("Новый плейлист", systemImage: "plus.circle.fill")
                }
                .disabled(addedTo != nil)
            }

            if let addedTo {
                Section {
                    Label("Добавлено в «\(addedTo.name)»", systemImage: "checkmark")
                        .font(.headline)
                    if let track {
                        DownloadStatusView(track: track)
                    }
                    NavigationLink("Открыть плейлист") {
                        PlaylistDetailView(playlist: addedTo)
                    }
                }
            }
        }
        .navigationTitle("Добавить в плейлист")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showNewPlaylist) {
            NewPlaylistView()
        }
        .miniPlayerInset()
    }

    private func add(to playlist: Playlist) {
        let track = LibraryActions.track(for: result, in: context)
        guard LibraryActions.add(track, to: playlist, in: context) else { return }
        withAnimation { addedTo = playlist }
        // Переключатель «Скачивать песни для офлайна» из недели 11:
        // выключен — песня добавляется без скачивания, её можно скачать потом из плейлиста.
        if playlist.downloadsOffline {
            downloads.download(track, in: context)
        }
    }
}

/// Строка состояния скачивания: прогресс, «Скачано», ошибка с «Повторить» или «Скачать».
struct DownloadStatusView: View {
    let track: Track
    @Environment(\.modelContext) private var context
    @Environment(DownloadManager.self) private var downloads

    var body: some View {
        switch downloads.state(for: track) {
        case .queued?:
            HStack { ProgressView(); Text("Готовим скачивание…").foregroundStyle(.secondary) }
        case .downloading(let value)?:
            VStack(alignment: .leading, spacing: 4) {
                Text("Скачивание… \(Int(value * 100))%").foregroundStyle(.secondary)
                ProgressView(value: value)
            }
        case .failed(let message)?:
            VStack(alignment: .leading, spacing: 6) {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                Button("Повторить") { downloads.download(track, in: context) }
            }
        case nil:
            if downloads.fileExists(track) {
                Label("Скачано — можно слушать без интернета", systemImage: "checkmark.circle")
                    .foregroundStyle(.green)
            } else {
                Button {
                    downloads.download(track, in: context)
                } label: {
                    Label("Скачать", systemImage: "arrow.down.circle")
                }
            }
        }
    }
}
