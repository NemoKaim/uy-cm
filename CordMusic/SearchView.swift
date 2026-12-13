import SwiftUI
import SwiftData

extension Color {
    /// Тёмно-синий акцент из прототипа (кнопка «Найти»).
    static let cordNavy = Color(red: 0.0, green: 0.0, blue: 0.55)
}

/// Экраны 1–2 плана сборки: поиск и результаты — теперь настоящие, из YouTube и YouTube Music.
struct SearchView: View {
    enum Phase {
        case idle
        case loading
        case results([SearchResult])
        case empty
        case failed(String)
    }

    @State private var query = ""
    @State private var appliedQuery = ""
    @State private var serviceID: String? = nil      // nil — «Все»
    @State private var phase: Phase = .idle
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Название, исполнитель или ссылка", text: $query)
                            .textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .onSubmit(runSearch)
                        Button("Найти", action: runSearch)
                            .buttonStyle(.borderedProminent)
                            .tint(.cordNavy)
                            .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    Picker("Каталог", selection: $serviceID) {
                        Text("Все").tag(String?.none)
                        ForEach(ServiceRegistry.searchProviders.map { ($0.id, $0.title) }, id: \.0) { item in
                            Text(item.1).tag(String?.some(item.0))
                        }
                    }
                    .pickerStyle(.segmented)
                }

                resultsSection
            }
            .navigationTitle("Поиск музыки")
            .onChange(of: serviceID) {
                if !appliedQuery.isEmpty { start(appliedQuery) }
            }
            .miniPlayerInset()
        }
    }

    @ViewBuilder
    private var resultsSection: some View {
        switch phase {
        case .idle:
            Section {
                Text("Найдите песню по названию или вставьте ссылку YouTube / YouTube Music.")
                    .foregroundStyle(.secondary)
            }
        case .loading:
            Section {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Ищем «\(appliedQuery)»…").foregroundStyle(.secondary)
                }
            }
        case .empty:
            Section { Text("Ничего не нашлось").foregroundStyle(.secondary) }
        case .failed(let message):
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label(message, systemImage: "exclamationmark.triangle")
                    Button("Повторить") { start(appliedQuery) }
                }
            }
        case .results(let results):
            Section("Результаты: \(results.count)") {
                ForEach(results) { result in
                    NavigationLink {
                        AddToPlaylistView(result: result)
                    } label: {
                        SearchResultRow(result: result)
                    }
                }
            }
        }
    }

    private func runSearch() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        start(text)
    }

    private func start(_ text: String) {
        searchTask?.cancel()
        appliedQuery = text
        phase = .loading
        let service = serviceID
        searchTask = Task {
            do {
                let results = try await SearchCoordinator.search(text, serviceID: service)
                guard !Task.isCancelled else { return }
                phase = results.isEmpty ? .empty : .results(results)
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                if (error as? URLError)?.code == .cancelled { return }
                phase = .failed(error.localizedDescription)
            }
        }
    }
}

/// Строка результата: обложка, название, исполнитель, сервис и длительность.
struct SearchResultRow: View {
    let result: SearchResult

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(remoteURL: result.thumbnailURL, size: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text(result.title)
                    .font(.headline)
                    .lineLimit(2)
                if !result.artist.isEmpty {
                    Text(result.artist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(serviceLine(result.serviceTitle, result.durationText))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Image(systemName: "plus.circle")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .accessibilityLabel("В плейлист")
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    SearchView()
        .environment(PlayerController())
        .environment(DownloadManager())
        .modelContainer(for: [Track.self, Playlist.self, PlaylistEntry.self], inMemory: true)
}
