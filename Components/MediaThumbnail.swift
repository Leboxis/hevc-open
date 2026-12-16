import SwiftUI
import UIKit

struct MediaThumbnail: View {
    let identifier: String
    var targetSize: CGSize = CGSize(width: 420, height: 420)

    @State private var image: UIImage?

    var body: some View {
        Theme.surfaceElevated
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .task(id: identifier) {
                image = await ThumbnailLoader.shared.image(for: identifier, targetSize: targetSize)
            }
    }
}
