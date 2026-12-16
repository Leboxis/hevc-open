import Photos
import UIKit

@MainActor
final class ThumbnailLoader {
    static let shared = ThumbnailLoader()

    private let manager = PHCachingImageManager()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 500
    }

    func image(for identifier: String, targetSize: CGSize) async -> UIImage? {
        let key = "\(identifier)-\(Int(targetSize.width))x\(Int(targetSize.height))" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        guard let asset = fetchResult.firstObject else { return nil }

        let scale = UIScreen.main.scale
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat

        let gate = ResumeGate()
        let box = await withCheckedContinuation { (continuation: CheckedContinuation<ImageBox?, Never>) in
            manager.requestImage(
                for: asset,
                targetSize: CGSize(width: targetSize.width * scale, height: targetSize.height * scale),
                contentMode: .aspectFill,
                options: options
            ) { image, _ in
                guard gate.claim() else { return }
                continuation.resume(returning: image.map(ImageBox.init))
            }

            Task {
                try? await Task.sleep(for: .milliseconds(10_000))
                if gate.claim() {
                    continuation.resume(returning: nil)
                }
            }
        }

        guard let image = box?.image else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}
