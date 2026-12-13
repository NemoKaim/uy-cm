import SwiftUI
import SwiftData

/// Неделя 11: окно «Новый плейлист». Неделя 12: плейлист сохраняется в SwiftData.
struct NewPlaylistView: View {
    /// Что сделать после создания (необязательно).
    var onCreate: ((Playlist) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var color: PlaylistColor = .indigo
    @State private var downloadsOffline = true

    /// Название без пробелов по краям: из одних пробелов плейлист не создаём.
    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Например, Ночные поездки", text: $name)
                } header: {
                    Text("Название")
                } footer: {
                    Text("Обязательное поле — без него кнопка «Создать» неактивна.")
                }

                Section("Цвет обложки") {
                    Picker("Цвет обложки", selection: $color) {
                        ForEach(PlaylistColor.allCases) { item in
                            Label(item.title, systemImage: "circle.fill")
                                .foregroundStyle(item.color)
                                .tag(item)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section {
                    Toggle("Скачивать песни для офлайна", isOn: $downloadsOffline)
                } footer: {
                    Text("Песни из этого плейлиста будут скачиваться сразу при добавлении.")
                }
            }
            .navigationTitle("Новый плейлист")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Создать") {
                        let playlist = LibraryActions.createPlaylist(name: trimmedName, color: color,
                                                                     downloadsOffline: downloadsOffline,
                                                                     in: context)
                        onCreate?(playlist)
                        dismiss()
                    }
                    .disabled(trimmedName.isEmpty)
                }
            }
        }
    }
}
