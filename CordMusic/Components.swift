import SwiftUI
import UIKit

/// Обложка: сначала скачанный файл, потом картинка по ссылке, иначе — значок диска.
struct ArtworkView: View {
    var localFile: String? = nil
    var remoteURL: String? = nil
    var size: CGFloat = 54
    var cornerRadius: CGFloat = 8

    var body: some View {
        Group {
            if let localFile, let image = UIImage(contentsOfFile: LibraryFiles.artworkURL(localFile).path) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let remoteURL, let url = URL(string: remoteURL) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }

    private var placeholder: some View {
        ZStack {
            Color.gray.opacity(0.15)
            Image(systemName: "opticaldisc")
                .font(.system(size: size * 0.45))
                .foregroundStyle(.indigo)
        }
    }
}

extension ArtworkView {
    init(track: Track, size: CGFloat = 54, cornerRadius: CGFloat = 8) {
        self.init(localFile: track.artworkFileName, remoteURL: track.thumbnailURL,
                  size: size, cornerRadius: cornerRadius)
    }
}

/// Значок плейлиста цвета его обложки.
struct PlaylistIcon: View {
    let color: PlaylistColor
    var size: CGFloat = 44

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.2)
            .fill(color.color.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: "music.note.list")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }
}

/// Строка «сервис · длительность».
func serviceLine(_ service: String, _ duration: String) -> String {
    duration.isEmpty ? service : "\(service) · \(duration)"
}
