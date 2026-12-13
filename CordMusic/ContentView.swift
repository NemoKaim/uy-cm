import SwiftUI

/// Корень приложения: вкладки «Поиск» и «Плейлисты», мини-плеер и полный плеер.
struct ContentView: View {
    @Environment(PlayerController.self) private var player

    var body: some View {
        @Bindable var player = player
        TabView {
            SearchView()
                .tabItem { Label("Поиск", systemImage: "magnifyingglass") }
            PlaylistsView()
                .tabItem { Label("Плейлисты", systemImage: "music.note.list") }
        }
        .sheet(isPresented: $player.showFullPlayer) {
            PlayerView()
        }
    }
}
