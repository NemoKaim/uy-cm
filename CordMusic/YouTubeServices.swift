import Foundation

// MARK: - YouTube

struct YouTubeService: SearchProvider, DownloadProvider {
    let id = "youtube"
    let title = "YouTube"
    let systemImage = "play.rectangle.fill"

    func search(_ query: String, limit: Int) async throws -> [SearchResult] {
        // params "EgIQAQ%3D%3D" — только видео (без каналов и плейлистов)
        let json = try await InnerTube.post(host: "www.youtube.com", endpoint: "search", client: .web,
                                            body: ["query": query, "params": "EgIQAQ%3D%3D"])
        var results: [SearchResult] = []
        var seen = Set<String>()
        for video in InnerTube.collect("videoRenderer", in: json) {
            guard let videoID = video["videoId"] as? String, InnerTube.isVideoID(videoID),
                  let title = InnerTube.text(video["title"]) else { continue }
            // Без длительности — прямой эфир или премьера: пропускаем, как в Windows-версии.
            guard let duration = InnerTube.seconds(from: InnerTube.text(video["lengthText"])) else { continue }
            guard seen.insert(videoID).inserted else { continue }
            results.append(SearchResult(service: id, serviceTrackID: videoID, title: title,
                                        artist: InnerTube.text(video["ownerText"]) ?? "",
                                        durationSeconds: duration,
                                        thumbnailURL: InnerTube.thumbnail(for: videoID)))
            if results.count >= limit { break }
        }
        return results
    }

    func lookup(trackID: String) async throws -> SearchResult {
        try await InnerTube.details(videoID: trackID, service: id)
    }

    func downloadAudio(trackID: String, to destination: URL,
                       progress: @escaping @Sendable (Double) -> Void) async throws {
        try await InnerTube.downloadAudio(videoID: trackID, to: destination, progress: progress)
    }
}

// MARK: - YouTube Music

struct YouTubeMusicService: SearchProvider, DownloadProvider {
    let id = "youtube-music"
    let title = "YouTube Music"
    let systemImage = "music.note"

    func search(_ query: String, limit: Int) async throws -> [SearchResult] {
        // params — раздел «Песни», как music.youtube.com/search?q=…#songs в Windows-версии
        let json = try await InnerTube.post(host: "music.youtube.com", endpoint: "search", client: .webRemix,
                                            body: ["query": query, "params": "EgWKAQIIAWoMEA4QChADEAQQCRAF"])
        var results: [SearchResult] = []
        var seen = Set<String>()
        for item in InnerTube.collect("musicResponsiveListItemRenderer", in: json) {
            let columns = (item["flexColumns"] as? [[String: Any]] ?? []).map {
                ($0["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any]
            }
            guard let titleText = columns.first ?? nil, let title = InnerTube.text(titleText) else { continue }

            var videoID = (item["playlistItemData"] as? [String: Any])?["videoId"] as? String
            if videoID == nil, let runs = titleText["runs"] as? [[String: Any]] {
                videoID = ((runs.first?["navigationEndpoint"] as? [String: Any])?["watchEndpoint"]
                           as? [String: Any])?["videoId"] as? String
            }
            guard let videoID, InnerTube.isVideoID(videoID), seen.insert(videoID).inserted else { continue }

            // Вторая колонка: «Исполнитель • Альбом • 3:01»
            let detailRuns = (columns.count > 1 ? columns[1]?["runs"] as? [[String: Any]] : nil) ?? []
            let parts = detailRuns.compactMap { $0["text"] as? String }
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && $0 != "•" && $0 != "&" && $0 != "," }
            let duration = parts.compactMap { InnerTube.seconds(from: $0) }.last
            let labels: Set<String> = ["Песня", "Song", "Видео", "Video"]
            let artist = parts.first { !labels.contains($0) && InnerTube.seconds(from: $0) == nil } ?? ""

            let thumbRoot = (item["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any]
            let thumbInner = thumbRoot?["thumbnail"] as? [String: Any]
            let thumbs = thumbInner?["thumbnails"] as? [[String: Any]]
            let thumbnail = thumbs?.last?["url"] as? String ?? InnerTube.thumbnail(for: videoID)

            results.append(SearchResult(service: id, serviceTrackID: videoID, title: title, artist: artist,
                                        durationSeconds: duration, thumbnailURL: thumbnail))
            if results.count >= limit { break }
        }
        return results
    }

    func lookup(trackID: String) async throws -> SearchResult {
        try await InnerTube.details(videoID: trackID, service: id)
    }

    func downloadAudio(trackID: String, to destination: URL,
                       progress: @escaping @Sendable (Double) -> Void) async throws {
        // У YouTube Music те же video ID — аудио берём тем же способом.
        try await InnerTube.downloadAudio(videoID: trackID, to: destination, progress: progress)
    }
}
