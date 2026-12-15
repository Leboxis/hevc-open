import SwiftUI
import UIKit

struct MediaThumbnail: View {
    let identifier: String
    var targetSize: CGSize = CGSize(width: 420, height: 420)

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Theme.surfaceElevated
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .task(id: identifier) {
            image = await ThumbnailLoader.shared.image(for: identifier, targetSize: targetSize)
        }
    }
}
