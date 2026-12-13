import Foundation

// MARK: - InnerTube — внутреннее API YouTube
// Вариант Б: всё работает в самом приложении, без сервера и без yt-dlp.
// Клиенты и формат запросов те же, что использует yt-dlp; YouTube может их менять.

struct InnerTubeClient {
    let name: String
    let version: String
    let headerID: String
    let userAgent: String
    var extra: [String: Any] = [:]

    private static let desktopAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    /// Поиск YouTube.
    static let web = InnerTubeClient(name: "WEB", version: "2.20251120.01.00", headerID: "1",
                                     userAgent: desktopAgent)
    /// Поиск YouTube Music.
    static let webRemix = InnerTubeClient(name: "WEB_REMIX", version: "1.20251117.01.00", headerID: "67",
                                          userAgent: desktopAgent)
    /// Получение аудио: прямые адреса без шифрованной подписи.
    static let androidVR = InnerTubeClient(
        name: "ANDROID_VR", version: "1.65.10", headerID: "28",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
        extra: ["deviceMake": "Oculus", "deviceModel": "Quest 3", "androidSdkVersion": 32,
                "osName": "Android", "osVersion": "12L"])
    /// Получение аудио (как в yt-dlp 2026.10): клиент visionOS не требует JS-плеера и PO-токена.
    static let visionOS = InnerTubeClient(
        name: "VISIONOS", version: "1.02", headerID: "101",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        extra: ["deviceMake": "Apple", "deviceModel": "RealityDevice17,1", "osName": "visionOS",
                "osVersion": "26.5.23O471"])
    /// Запасной клиент для аудио.
    static let ios = InnerTubeClient(
        name: "IOS", version: "20.10.4", headerID: "5",
        userAgent: "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
        extra: ["deviceMake": "Apple", "deviceModel": "iPhone16,2", "osName": "iPhone",
                "osVersion": "18.3.2.22D82"])
}

enum InnerTube {
    /// visitorData — «гостевой» идентификатор, который YouTube выдаёт в ответах.
    /// Без него запросы player чаще получают проверку «вы не бот».
    @MainActor static var visitorData: String?

    @MainActor static func ensureVisitorData() async {
        guard visitorData == nil else { return }
        _ = try? await post(host: "www.youtube.com", endpoint: "search", client: .web,
                            body: ["query": "music", "params": "EgIQAQ%3D%3D"])
    }

    static func post(host: String, endpoint: String, client: InnerTubeClient,
                     body: [String: Any]) async throws -> [String: Any] {
        let visitor = await MainActor.run { visitorData }
        let url = URL(string: "https://\(host)/youtubei/v1/\(endpoint)?prettyPrint=false")!
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"

        var clientInfo: [String: Any] = ["clientName": client.name, "clientVersion": client.version,
                                         "hl": "ru", "gl": "KZ"]
        for (key, value) in client.extra { clientInfo[key] = value }
        if let visitor { clientInfo["visitorData"] = visitor }
        var payload = body
        payload["context"] = ["client": clientInfo]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(client.headerID, forHTTPHeaderField: "X-Youtube-Client-Name")
        request.setValue(client.version, forHTTPHeaderField: "X-Youtube-Client-Version")
        request.setValue("https://\(host)", forHTTPHeaderField: "Origin")
        request.setValue("https://\(host)/", forHTTPHeaderField: "Referer")
        if let visitor { request.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id") }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ServiceError.unreadable }
        guard (200..<300).contains(http.statusCode) else { throw ServiceError.badResponse(http.statusCode) }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ServiceError.unreadable
        }
        if let context = json["responseContext"] as? [String: Any],
           let newVisitor = context["visitorData"] as? String, !newVisitor.isEmpty {
            await MainActor.run { if visitorData == nil { visitorData = newVisitor } }
        }
        return json
    }

    // MARK: Разбор JSON

    /// Текст из {"simpleText": …} или {"runs": [{"text": …}]}.
    static func text(_ node: Any?) -> String? {
        guard let dict = node as? [String: Any] else { return nil }
        if let simple = dict["simpleText"] as? String { return simple }
        if let runs = dict["runs"] as? [[String: Any]] {
            let joined = runs.compactMap { $0["text"] as? String }.joined()
            return joined.isEmpty ? nil : joined
        }
        return nil
    }

    /// Все объекты с ключом `key` в порядке массивов ответа.
    static func collect(_ key: String, in node: Any) -> [[String: Any]] {
        var found: [[String: Any]] = []
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                if let match = dict[key] as? [String: Any] {
                    found.append(match)
                    return
                }
                // Ключи словаря обходим в постоянном порядке.
                for childKey in dict.keys.sorted() { walk(dict[childKey]!) }
            } else if let array = node as? [Any] {
                for child in array { walk(child) }
            }
        }
        walk(node)
        return found
    }

    /// "3:01" или "1:02:03" → секунды.
    static func seconds(from text: String?) -> Int? {
        guard let text else { return nil }
        let parts = text.split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard (2...3).contains(parts.count), parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }

    static func isVideoID(_ value: String) -> Bool {
        value.count == 11 && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    static func thumbnail(for videoID: String) -> String {
        "https://i.ytimg.com/vi/\(videoID)/hqdefault.jpg"
    }

    // MARK: Плеер — метаданные и адрес аудио

    struct AudioStream {
        let url: URL
        let contentLength: Int64?
        let userAgent: String
        let clientName: String
    }

    /// Ответ player для записи. Пробует клиентов по очереди, пока запись не станет доступна.
    static func player(videoID: String,
                       clients: [InnerTubeClient] = [.visionOS, .androidVR]) async throws -> (json: [String: Any], client: InnerTubeClient) {
        await ensureVisitorData()
        var lastError: Error = ServiceError.notFound
        for client in clients {
            do {
                let json = try await post(host: "www.youtube.com", endpoint: "player", client: client,
                                          body: ["videoId": videoID, "contentCheckOk": true, "racyCheckOk": true])
                let status = json["playabilityStatus"] as? [String: Any]
                if (status?["status"] as? String) == "OK" { return (json, client) }
                lastError = ServiceError.unplayable(status?["reason"] as? String ?? "")
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    /// Метаданные записи по ID (для вставленной ссылки).
    static func details(videoID: String, service: String) async throws -> SearchResult {
        let (json, _) = try await player(videoID: videoID)
        guard let details = json["videoDetails"] as? [String: Any],
              let title = details["title"] as? String else { throw ServiceError.notFound }
        if (details["isLive"] as? Bool) == true || (details["isLiveContent"] as? Bool) == true,
           (details["lengthSeconds"] as? String).flatMap(Int.init) ?? 0 == 0 {
            throw ServiceError.unplayable("Прямые трансляции не поддерживаются.")
        }
        var author = details["author"] as? String ?? ""
        if author.hasSuffix(" - Topic") { author = String(author.dropLast(8)) }
        return SearchResult(service: service, serviceTrackID: videoID, title: title, artist: author,
                            durationSeconds: (details["lengthSeconds"] as? String).flatMap(Int.init),
                            thumbnailURL: thumbnail(for: videoID))
    }

    /// Аудиопоток M4A/AAC (itag 140), иначе лучший другой audio/mp4 — от одного клиента.
    static func audioStream(videoID: String, client: InnerTubeClient) async throws -> AudioStream {
        let (json, used) = try await player(videoID: videoID, clients: [client])
        let streaming = json["streamingData"] as? [String: Any]
        let formats = streaming?["adaptiveFormats"] as? [[String: Any]] ?? []
        let audio = formats.filter {
            ($0["mimeType"] as? String)?.hasPrefix("audio/mp4") == true && $0["url"] is String
        }
        let chosen = audio.first { ($0["itag"] as? Int) == 140 }
            ?? audio.max { ($0["bitrate"] as? Int ?? 0) < ($1["bitrate"] as? Int ?? 0) }
        guard let chosen, let urlText = chosen["url"] as? String, let url = URL(string: urlText) else {
            throw ServiceError.noAudio
        }
        let length = (chosen["contentLength"] as? String).flatMap(Int64.init)
        return AudioStream(url: url, contentLength: length, userAgent: used.userAgent, clientName: used.name)
    }

    /// Пробует клиентов по очереди: если поток одного отвечает 403, берёт следующий.
    static func downloadAudio(videoID: String, to destination: URL,
                              progress: @escaping @Sendable (Double) -> Void) async throws {
        var problems: [String] = []
        for client in [InnerTubeClient.visionOS, .androidVR] {
            do {
                let stream = try await audioStream(videoID: videoID, client: client)
                try await download(stream, to: destination, progress: progress)
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                problems.append("\(client.name): \(error.localizedDescription)")
            }
        }
        throw ServiceError.downloadFailed(problems.joined(separator: "\n"))
    }

    /// Скачивает поток кусками по 10 МБ — YouTube режет скорость при скачивании одним запросом.
    static func download(_ stream: AudioStream, to destination: URL,
                         progress: @escaping @Sendable (Double) -> Void) async throws {
        let temp = destination.appendingPathExtension("part")
        try? FileManager.default.removeItem(at: temp)
        FileManager.default.createFile(atPath: temp.path, contents: nil)
        let handle = try FileHandle(forWritingTo: temp)
        defer { try? handle.close() }

        let chunk: Int64 = 10 * 1024 * 1024
        var total = stream.contentLength
        var offset: Int64 = 0
        progress(0)

        // Как передать диапазон: параметром range= (как yt-dlp), заголовком Range или без диапазона.
        enum RangeMode { case query, header, none }
        var modes: [RangeMode] = [.query, .header, .none]
        var codes: [String] = []

        while true {
            try Task.checkCancellation()
            guard let mode = modes.first else { throw ServiceError.badResponse(0) }
            var end = offset + chunk - 1
            if let total { end = min(end, total - 1) }

            // Адрес подписан — не перекодируем его, только дописываем &range= в конец строки.
            let url = mode == .query
                ? URL(string: stream.url.absoluteString + "&range=\(offset)-\(end)") ?? stream.url
                : stream.url
            var request = URLRequest(url: url, timeoutInterval: 30)
            request.setValue(stream.userAgent, forHTTPHeaderField: "User-Agent")
            if mode == .header { request.setValue("bytes=\(offset)-\(end)", forHTTPHeaderField: "Range") }

            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard [200, 206].contains(code) else {
                // На первом куске пробуем следующий способ, дальше — ошибка.
                codes.append("\(mode)=\(code)")
                if offset == 0, modes.count > 1 { modes.removeFirst(); continue }
                throw ServiceError.downloadFailed("HTTP " + codes.joined(separator: ", "))
            }
            modes = [mode]
            if data.isEmpty { break }
            try handle.write(contentsOf: data)
            offset += Int64(data.count)
            if mode == .none { break }
            if let total {
                progress(min(1, Double(offset) / Double(total)))
                if offset >= total { break }
            } else if Int64(data.count) < chunk {
                break
            }
        }
        guard offset > 0 else { throw ServiceError.noAudio }
        try handle.close()
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: temp, to: destination)
        progress(1)
    }
}

// MARK: - Ссылки YouTube в поле поиска

enum YouTubeLink {
    /// nil — строка не ссылка YouTube. Ошибка — ссылка на плейлист или канал.
    static func parse(_ input: String) throws -> (service: String, videoID: String)? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.lowercased().contains("youtu"), !text.contains(" ") else { return nil }
        if text.hasPrefix("//") { text = "https:" + text }
        if !text.lowercased().hasPrefix("http") { text = "https://" + text }
        guard let components = URLComponents(string: text), var host = components.host?.lowercased() else {
            return nil
        }
        for prefix in ["www.", "m."] where host.hasPrefix(prefix) { host.removeFirst(prefix.count) }

        let service = host == "music.youtube.com" ? "youtube-music" : "youtube"
        let path = components.path.split(separator: "/").map(String.init)
        var videoID: String?

        if host == "youtu.be" {
            videoID = path.first
        } else if ["youtube.com", "music.youtube.com", "youtube-nocookie.com"].contains(host) {
            if path.first == "watch" {
                videoID = components.queryItems?.first { $0.name == "v" }?.value
            } else if path.count >= 2, ["shorts", "live", "embed", "v"].contains(path[0]) {
                videoID = path[1]
            }
        } else {
            return nil
        }

        guard let videoID, InnerTube.isVideoID(videoID) else { throw ServiceError.unsupportedLink }
        return (service, videoID)
    }
}
