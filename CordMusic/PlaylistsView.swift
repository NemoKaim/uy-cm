import SwiftUI
import SwiftData

/// Вкладка «Плейлисты»: все плейлисты из SwiftData.
struct PlaylistsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Playlist.sortIndex) private var playlists: [Playlist]
    @State private var showNewPlaylist = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(playlists) { playlist in
                    NavigationLink {
                        PlaylistDetailView(playlist: playlist)
                    } label: {
                        HStack(spacing: 12) {
                            PlaylistIcon(color: playlist.color, size: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name).font(.headline)
                                Text(tracksCountText(playlist.entries.count))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(playlists[index]) }
                    try? context.save()
                }
            }
            .overlay {
                if playlists.isEmpty {
                    ContentUnavailableView {
                        Label("Плейлистов пока нет", systemImage: "music.note.list")
                    } description: {
                        Text("Создайте первый плейлист — потом добавляйте в него песни из поиска.")
                    } actions: {
                        Button("Новый плейлист") { showNewPlaylist = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Плейлисты")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showNewPlaylist = true
                    } label: {
                        Label("Новый плейлист", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showNewPlaylist) {
                NewPlaylistView()
            }
            .miniPlayerInset()
        }
    }
}

/// Экран 7 плана сборки: открытый плейлист.
struct PlaylistDetailView: View {
    let playlist: Playlist

    @Environment(\.modelContext) private var context
    @Environment(DownloadManager.self) private var downloads
    @Environment(PlayerController.self) private var player

    private var entries: [PlaylistEntry] { playlist.orderedEntries }
    private var tracks: [Track] { entries.compactMap(\.track) }

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    PlaylistIcon(color: playlist.color, size: 88)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(playlist.name).font(.title2.bold())
                        Text(summary).font(.subheadline).foregroundStyle(.secondary)
                        Button {
                            if let first = tracks.first(where: player.isPlayable) {
                                player.play(first, in: tracks)
                            }
                        } label: {
                            Label("Слушать", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!tracks.contains(where: player.isPlayable))
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                if entries.isEmpty {
                    Text("Плейлист пуст. Найдите песню в поиске и нажмите на неё, чтобы добавить сюда.")
                        .foregroundStyle(.secondary)
                }
                ForEach(entries) { entry in
                    if let track = entry.track {
                        PlaylistTrackRow(track: track,
                                         isCurrent: player.current?.key == track.key) {
                            if player.isPlayable(track) {
                                player.play(track, in: tracks)
                            } else {
                                downloads.download(track, in: context)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    let list = entries
                    for index in offsets { LibraryActions.remove(list[index], in: context) }
                }
            }
        }
        .navigationTitle(playlist.name)
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerInset()
    }

    private var summary: String {
        let downloaded = tracks.filter(player.isPlayable).count
        var text = tracksCountText(tracks.count)
        if downloaded < tracks.count { text += " · скачано \(downloaded)" }
        return text
    }
}

/// Строка песни в плейлисте: обложка, название, исполнитель и состояние скачивания.
struct PlaylistTrackRow: View {
    let track: Track
    let isCurrent: Bool
    let onTap: () -> Void

    @Environment(DownloadManager.self) private var downloads

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                ArtworkView(track: track, size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(.body.weight(isCurrent ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                        .lineLimit(2)
                    Text(serviceLine(track.artist.isEmpty ? track.serviceTitle : track.artist, track.durationText))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    status
                }
                Spacer(minLength: 4)
                if isCurrent {
                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(Color.accentColor)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var status: some View {
        switch downloads.state(for: track) {
        case .queued?:
            Text("В очереди на скачивание…").font(.caption2).foregroundStyle(.secondary)
        case .downloading(let value)?:
            ProgressView(value: value).frame(maxWidth: 160)
        case .failed(let message)?:
            VStack(alignment: .leading, spacing: 2) {
                Label("Не скачано — нажмите, чтобы повторить", systemImage: "exclamationmark.triangle")
                Text(message).lineLimit(4)
            }
            .font(.caption2).foregroundStyle(.red)
        case nil:
            if !downloads.fileExists(track) {
                Label("Не скачано — нажмите, чтобы скачать", systemImage: "arrow.down.circle")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}
