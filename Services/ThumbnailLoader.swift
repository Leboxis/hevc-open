import Photos
import UIKit

final class ThumbnailLoader: @unchecked Sendable {
    static let shared = ThumbnailLoader()

    private let manager = PHCachingImageManager()
    private let cache = NSCache<NSString, UIImage>()
    private let scale: CGFloat

    private init() {
        cache.countLimit = 400
        cache.totalCostLimit = 48 * 1024 * 1024
        scale = max(UIScreen.main.scale, 2)
    }

    private func cacheKey(for identifier: String, targetSize: CGSize) -> NSString {
        "\(identifier)-\(Int(targetSize.width))x\(Int(targetSize.height))" as NSString
    }

    private func pixelSize(for targetSize: CGSize) -> CGSize {
        CGSize(width: targetSize.width * scale, height: targetSize.height * scale)
    }

    func cachedImage(for identifier: String, targetSize: CGSize) -> UIImage? {
        cache.object(forKey: cacheKey(for: identifier, targetSize: targetSize))
    }

    func image(for identifier: String, targetSize: CGSize) async -> ImageBox? {
        let key = cacheKey(for: identifier, targetSize: targetSize)
        if let cached = cache.object(forKey: key) {
            return ImageBox(cached)
        }

        let loader = self
        let size = pixelSize(for: targetSize)
        let requestBox = RequestIDBox()
        let gate = ResumeGate()

        let box: ImageBox? = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<ImageBox?, Never>) in
                let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
                guard let asset = fetchResult.firstObject else {
                    continuation.resume(returning: nil)
                    return
                }

                let options = PHImageRequestOptions()
                options.isNetworkAccessAllowed = false
                options.deliveryMode = .highQualityFormat
                options.resizeMode = .fast

                let requestID = loader.manager.requestImage(
                    for: asset,
                    targetSize: size,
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
                Task { ThumbnailLoader.shared.cancel(requestID: id) }
            }
        }

        guard let box else { return nil }
        let image = box.image
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        cache.setObject(image, forKey: key, cost: cost)
        return box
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
