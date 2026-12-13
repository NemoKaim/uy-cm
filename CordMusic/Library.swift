import Foundation
import SwiftData

// MARK: - Модели SwiftData (неделя 12)
// Схема повторяет Windows-версию: общий каталог песен (catalog.json),
// плейлисты и связи «песня в плейлисте» с порядком.

/// Песня из общего каталога. Одна запись на песню, даже если она в нескольких плейлистах.
@Model
final class Track {
    /// "сервис:ID" — песня не появится в каталоге дважды.
    @Attribute(.unique) var key: String
    var service: String
    var serviceTrackID: String
    var title: String
    var artist: String
    var durationSeconds: Int
    var thumbnailURL: String?
    /// Имя скачанного файла в Library/Audio. nil — ещё не скачана.
    var audioFileName: String?
    /// Имя файла обложки в Library/Artwork.
    var artworkFileName: String?
    var addedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \PlaylistEntry.track)
    var entries: [PlaylistEntry] = []

    init(from result: SearchResult) {
        key = result.key
        service = result.service
        serviceTrackID = result.serviceTrackID
        title = result.title
        artist = result.artist
        durationSeconds = result.durationSeconds ?? 0
        thumbnailURL = result.thumbnailURL
        addedAt = .now
    }

    var isDownloaded: Bool { audioFileName != nil }
    var durationText: String { formatDuration(durationSeconds) }
    var serviceTitle: String { ServiceRegistry.title(for: service) }
}

/// Плейлист пользователя — «папка» со ссылками на песни каталога.
@Model
final class Playlist {
    var name: String
    var colorRaw: String
    var downloadsOffline: Bool
    var createdAt: Date
    var sortIndex: Int

    /// Связи удаляются вместе с плейлистом; сами песни остаются в каталоге.
    @Relationship(deleteRule: .cascade, inverse: \PlaylistEntry.playlist)
    var entries: [PlaylistEntry] = []

    init(name: String, color: PlaylistColor, downloadsOffline: Bool, sortIndex: Int) {
        self.name = name
        self.colorRaw = color.rawValue
        self.downloadsOffline = downloadsOffline
        self.createdAt = .now
        self.sortIndex = sortIndex
    }

    var color: PlaylistColor { PlaylistColor(rawValue: colorRaw) ?? .indigo }

    /// Песни в порядке добавления (SwiftData не хранит порядок массива — поэтому position).
    var orderedEntries: [PlaylistEntry] {
        entries.sorted { $0.position < $1.position }
    }

    func contains(trackKey: String) -> Bool {
        entries.contains { $0.track?.key == trackKey }
    }
}

/// Связь «песня в плейлисте» с позицией.
@Model
final class PlaylistEntry {
    var position: Int
    var addedAt: Date
    var playlist: Playlist?
    var track: Track?

    init(position: Int) {
        self.position = position
        self.addedAt = .now
    }
}

// MARK: - Действия с медиатекой

@MainActor
enum LibraryActions {
    static func existingTrack(key: String, in context: ModelContext) -> Track? {
        let descriptor = FetchDescriptor<Track>(predicate: #Predicate { $0.key == key })
        return try? context.fetch(descriptor).first
    }

    /// Находит песню в каталоге или создаёт новую — как matchingTrack в Windows-версии.
    static func track(for result: SearchResult, in context: ModelContext) -> Track {
        if let track = existingTrack(key: result.key, in: context) { return track }
        let track = Track(from: result)
        context.insert(track)
        return track
    }

    /// Добавляет песню в конец плейлиста. Повторно в тот же плейлист не добавляет.
    @discardableResult
    static func add(_ track: Track, to playlist: Playlist, in context: ModelContext) -> Bool {
        guard !playlist.contains(trackKey: track.key) else { return false }
        let position = (playlist.entries.map(\.position).max() ?? -1) + 1
        let entry = PlaylistEntry(position: position)
        context.insert(entry)
        entry.playlist = playlist
        entry.track = track
        try? context.save()
        return true
    }

    /// Убирает песню из плейлиста. Файл и запись каталога остаются (как в Windows-версии).
    static func remove(_ entry: PlaylistEntry, in context: ModelContext) {
        context.delete(entry)
        try? context.save()
    }

    static func createPlaylist(name: String, color: PlaylistColor, downloadsOffline: Bool,
                               in context: ModelContext) -> Playlist {
        let all = (try? context.fetch(FetchDescriptor<Playlist>())) ?? []
        let index = (all.map(\.sortIndex).max() ?? -1) + 1
        let playlist = Playlist(name: name, color: color, downloadsOffline: downloadsOffline, sortIndex: index)
        context.insert(playlist)
        try? context.save()
        return playlist
    }
}

// MARK: - Файлы медиатеки на устройстве

enum LibraryFiles {
    static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Library", isDirectory: true)
    }
    static var audioFolder: URL { root.appendingPathComponent("Audio", isDirectory: true) }
    static var artworkFolder: URL { root.appendingPathComponent("Artwork", isDirectory: true) }

    static func prepare() {
        for folder in [audioFolder, artworkFolder] {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    /// Имя файла без запрещённых символов: "youtube-nW7rQ2kLx0A".
    static func baseName(service: String, trackID: String) -> String {
        let safe = trackID.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : "_" }
        return "\(service)-\(String(safe))"
    }

    static func audioURL(_ name: String) -> URL { audioFolder.appendingPathComponent(name) }
    static func artworkURL(_ name: String) -> URL { artworkFolder.appendingPathComponent(name) }
}
