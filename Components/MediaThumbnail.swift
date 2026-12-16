import SwiftUI
import UIKit

struct MediaThumbnail: View {
    let identifier: String
    var targetSize: CGSize = CGSize(width: 420, height: 420)
    var contentMode: ContentMode = .fill

    @State private var image: UIImage?

    var body: some View {
        let displayImage = image ?? ThumbnailLoader.shared.cachedImage(for: identifier, targetSize: targetSize)

        Theme.surfaceElevated
            .overlay {
                if let displayImage {
                    Image(uiImage: displayImage)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                }
            }
            .clipped()
            .task(id: identifier) {
                if let cached = ThumbnailLoader.shared.cachedImage(for: identifier, targetSize: targetSize) {
                    if image !== cached {
                        image = cached
                    }
                    return
                }
                image = nil
                let loaded = await ThumbnailLoader.shared.image(for: identifier, targetSize: targetSize)
                if !Task.isCancelled {
                    image = loaded?.image
                }
            }
    }
}
