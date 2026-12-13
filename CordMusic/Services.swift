import Foundation

// MARK: - Сервисы музыки
// Те же роли, что у провайдеров Windows-версии (search / audio), но без плагинов:
// список сервисов задан в коде (ServiceRegistry). Новый сервис = новый тип + одна строка в реестре.

/// Сервис, из которого приходят песни.
protocol MusicService {
    /// Как serviceId в Windows-версии: "youtube", "youtube-music".
    var id: String { get }
    var title: String { get }
    var systemImage: String { get }
}

/// Поиск по сервису.
protocol SearchProvider: MusicService {
    func search(_ query: String, limit: Int) async throws -> [SearchResult]
    /// Карточка одной записи по ID — для вставленной ссылки.
    func lookup(trackID: String) async throws -> SearchResult
}

/// Скачивание аудио на устройство.
protocol DownloadProvider: MusicService {
    /// Скачивает аудио в файл `destination`. progress — от 0 до 1.
    func downloadAudio(trackID: String, to destination: URL,
                       progress: @escaping @Sendable (Double) -> Void) async throws
}

/// Ошибки сервисов — текстом для пользователя.
enum ServiceError: LocalizedError {
    case badResponse(Int)
    case unreadable
    case unplayable(String)
    case noAudio
    case unsupportedLink
    case notFound
    case unknownService(String)
    case downloadFailed(String)

    var errorDescription: String? {
        switch self {
        case .badResponse(let code): return "Сервис ответил ошибкой \(code). Попробуйте ещё раз."
        case .unreadable: return "Не удалось разобрать ответ сервиса."
        case .unplayable(let reason): return reason.isEmpty ? "Эта запись недоступна." : reason
        case .noAudio: return "У записи не нашлось аудио для скачивания."
        case .unsupportedLink: return "Ссылки на плейлисты и каналы не поддерживаются — вставьте ссылку на ролик."
        case .notFound: return "Запись не найдена."
        case .unknownService(let id): return "Сервис «\(id)» не подключён."
        case .downloadFailed(let details): return "Не удалось скачать аудио.\n\(details)"
        }
    }
}

// MARK: - Реестр сервисов (захардкожен)

enum ServiceRegistry {
    /// Порядок здесь = порядок в фильтре поиска.
    static let services: [any MusicService] = [
        YouTubeService(),
        YouTubeMusicService()
        // SoundCloudService() — добавить сюда, когда будет готов
    ]

    static var searchProviders: [any SearchProvider] {
        services.compactMap { $0 as? any SearchProvider }
    }

    static func searchProvider(for id: String) -> (any SearchProvider)? {
        services.first { $0.id == id } as? any SearchProvider
    }

    static func downloadProvider(for id: String) -> (any DownloadProvider)? {
        services.first { $0.id == id } as? any DownloadProvider
    }

    static func title(for id: String) -> String {
        services.first { $0.id == id }?.title ?? id
    }
}

// MARK: - Поиск по нескольким сервисам сразу

enum SearchCoordinator {
    /// Если в строке ссылка — одна карточка этой записи. Иначе поиск по выбранному сервису
    /// (или по всем, если serviceID == nil), до 5 результатов от каждого.
    static func search(_ query: String, serviceID: String?) async throws -> [SearchResult] {
        if let link = try YouTubeLink.parse(query) {
            guard let provider = ServiceRegistry.searchProvider(for: link.service) else {
                throw ServiceError.unknownService(link.service)
            }
            return [try await provider.lookup(trackID: link.videoID)]
        }

        let providers = serviceID.flatMap { id in ServiceRegistry.searchProvider(for: id).map { [$0] } }
            ?? ServiceRegistry.searchProviders

        var lists = [[SearchResult]](repeating: [], count: providers.count)
        var firstError: Error?
        await withTaskGroup(of: (Int, Result<[SearchResult], Error>).self) { group in
            for (index, provider) in providers.enumerated() {
                group.addTask {
                    do { return (index, .success(try await provider.search(query, limit: 5))) }
                    catch { return (index, .failure(error)) }
                }
            }
            for await (index, result) in group {
                switch result {
                case .success(let list): lists[index] = list
                case .failure(let error): if firstError == nil { firstError = error }
                }
            }
        }
        try Task.checkCancellation()
        if lists.allSatisfy(\.isEmpty), let firstError { throw firstError }

        // Перемешиваем по очереди: 1-й YouTube, 1-й YouTube Music, 2-й YouTube…
        var merged: [SearchResult] = []
        var seen = Set<String>()
        let longest = lists.map(\.count).max() ?? 0
        for i in 0..<longest {
            for list in lists where i < list.count {
                if seen.insert(list[i].key).inserted { merged.append(list[i]) }
            }
        }
        return merged
    }
}
