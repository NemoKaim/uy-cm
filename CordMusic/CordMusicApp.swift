import SwiftUI
import SwiftData

@main
struct CordMusicApp: App {
    @State private var player = PlayerController()
    @State private var downloads = DownloadManager()

    init() {
        LibraryFiles.prepare()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(player)
                .environment(downloads)
        }
        // Неделя 12: данные сохраняются между запусками.
        .modelContainer(for: [Track.self, Playlist.self, PlaylistEntry.self])
    }
}
