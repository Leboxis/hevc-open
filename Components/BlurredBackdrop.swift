import SwiftUI

struct BlurredBackdrop: View {
    let identifier: String
    var targetSize: CGSize = CGSize(width: 240, height: 420)
    var opacity: Double = 0.45

    @State private var image: ImageBox?

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image.image)
                        .resizable()
                        .scaledToFill()
                        .opacity(opacity)
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .task(id: identifier) {
                let loaded = await ThumbnailLoader.shared.blurredImage(
                    for: identifier,
                    targetSize: targetSize
                )
                if !Task.isCancelled {
                    image = loaded
                }
            }
    }
}
