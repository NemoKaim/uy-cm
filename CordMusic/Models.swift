import Foundation
import SwiftUI

// MARK: - Результат поиска (не хранится — приходит из сервиса)

/// Одна строка выдачи поиска. Не сохраняется: это ответ сервиса на конкретный запрос.
struct SearchResult: Identifiable, Hashable {
    let service: String          // id сервиса: "youtube", "youtube-music"
    let serviceTrackID: String   // ID записи в сервисе (у YouTube — 11 символов)
    let title: String
    let artist: String
    let durationSeconds: Int?
    let thumbnailURL: String?

    /// Уникальный ключ песни, как serviceId + serviceTrackId в Windows-версии.
    var key: String { "\(service):\(serviceTrackID)" }
    var id: String { key }

    var durationText: String { formatDuration(durationSeconds) }
    var serviceTitle: String { ServiceRegistry.title(for: service) }
}

/// «3:01» или «1:02:03». Пустая строка, если длительность неизвестна.
func formatDuration(_ seconds: Int?) -> String {
    guard let seconds, seconds > 0 else { return "" }
    let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

/// «1 трек», «3 трека», «12 треков».
func tracksCountText(_ n: Int) -> String {
    let mod10 = n % 10, mod100 = n % 100
    let word: String
    if mod10 == 1 && mod100 != 11 { word = "трек" }
    else if (2...4).contains(mod10) && !(12...14).contains(mod100) { word = "трека" }
    else { word = "треков" }
    return "\(n) \(word)"
}

// MARK: - Цвет обложки плейлиста

enum PlaylistColor: String, CaseIterable, Identifiable {
    case indigo, teal, orange, pink

    var id: String { rawValue }

    var title: String {
        switch self {
        case .indigo: return "Синий"
        case .teal: return "Бирюзовый"
        case .orange: return "Оранжевый"
        case .pink: return "Розовый"
        }
    }

    var color: Color {
        switch self {
        case .indigo: return .indigo
        case .teal: return .teal
        case .orange: return .orange
        case .pink: return .pink
        }
    }
}

// MARK: - Учебные данные — только для превью в Xcode

extension SearchResult {
    static let samples: [SearchResult] = [
        SearchResult(service: "youtube", serviceTrackID: "nW7rQ2kLx0A", title: "Night Walk (Original)",
                     artist: "Cord Demo", durationSeconds: 181, thumbnailURL: nil),
        SearchResult(service: "youtube-music", serviceTrackID: "S4t1eGymn01", title: "Gymnopédie No. 1",
                     artist: "Erik Satie", durationSeconds: 185, thumbnailURL: nil)
    ]
}
