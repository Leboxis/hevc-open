import Photos
import UIKit

@MainActor
final class ThumbnailLoader {
    static let shared = ThumbnailLoader()

    private let manager = PHCachingImageManager()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 600
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    private func cacheKey(for identifier: String, targetSize: CGSize) -> NSString {
        "\(identifier)-\(Int(targetSize.width))x\(Int(targetSize.height))" as NSString
    }

    func cachedImage(for identifier: String, targetSize: CGSize) -> UIImage? {
        cache.object(forKey: cacheKey(for: identifier, targetSize: targetSize))
    }

    func image(for identifier: String, targetSize: CGSize) async -> UIImage? {
        let key = cacheKey(for: identifier, targetSize: targetSize)
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        guard let asset = fetchResult.firstObject else { return nil }

        let scale = UIScreen.main.scale
        let pixelSize = CGSize(width: targetSize.width * scale, height: targetSize.height * scale)

        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast

        let requestBox = RequestIDBox()
        let gate = ResumeGate()

        let box: ImageBox? = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<ImageBox?, Never>) in
                let requestID = manager.requestImage(
                    for: asset,
                    targetSize: pixelSize,
                    contentMode: .aspectFill,
                    options: options
                ) { image, _ in
                    guard gate.claim() else { return }
                    continuation.resume(returning: image.map(ImageBox.init))
                }
                requestBox.set(requestID)
            }
        } onCancel: {
            let id = requestBox.get()
            if id != PHInvalidImageRequestID {
                Task { @MainActor in
                    ThumbnailLoader.shared.cancel(requestID: id)
                }
            }
        }

        guard let image = box?.image else { return nil }
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        cache.setObject(image, forKey: key, cost: cost)
        return image
    }

    private func cancel(requestID: PHImageRequestID) {
        manager.cancelImageRequest(requestID)
    }
}

private final class RequestIDBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: PHImageRequestID = PHInvalidImageRequestID

    func set(_ id: PHImageRequestID) {
        lock.lock()
        value = id
        lock.unlock()
    }

    func get() -> PHImageRequestID {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}
