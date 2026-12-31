import CoreImage
import Photos
import UIKit

final class ThumbnailLoader: @unchecked Sendable {
    static let shared = ThumbnailLoader()

    private nonisolated(unsafe) static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    private let manager = PHCachingImageManager()
    private let cache = NSCache<NSString, UIImage>()
    private let blurCache = NSCache<NSString, UIImage>()
    private let scale: CGFloat

    private init() {
        cache.countLimit = 400
        cache.totalCostLimit = 48 * 1024 * 1024
        blurCache.countLimit = 24
        blurCache.totalCostLimit = 16 * 1024 * 1024
        scale = max(UITraitCollection.current.displayScale, 2)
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
        let state = ThumbnailRequestState()

        let box: ImageBox? = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<ImageBox?, Never>) in
                guard state.attach(continuation: continuation) else {
                    continuation.resume(returning: nil)
                    return
                }

                let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
                guard let asset = fetchResult.firstObject else {
                    state.resume(with: nil)
                    return
                }

                let options = Self.imageOptions()

                let requestID = loader.manager.requestImage(
                    for: asset,
                    targetSize: size,
                    contentMode: .aspectFill,
                    options: options
                ) { image, _ in
                    state.resume(with: image.map(ImageBox.init))
                }
                if !state.set(requestID: requestID) {
                    loader.cancel(requestID: requestID)
                }
            }
        } onCancel: {
            if let id = state.cancel() {
                ThumbnailLoader.shared.cancel(requestID: id)
            }
        }

        guard let box else { return nil }
        let image = box.image
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        cache.setObject(image, forKey: key, cost: cost)
        return box
    }

    func startCaching(identifiers: [String], targetSize: CGSize) async {
        guard !identifiers.isEmpty else { return }

        manager.stopCachingImagesForAllAssets()

        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        var assets: [PHAsset] = []
        assets.reserveCapacity(fetchResult.count)
        fetchResult.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        guard !assets.isEmpty else { return }

        manager.startCachingImages(
            for: assets,
            targetSize: pixelSize(for: targetSize),
            contentMode: .aspectFill,
            options: Self.imageOptions()
        )
    }

    func blurredImage(
        for identifier: String,
        targetSize: CGSize,
        sigma: Double = 18
    ) async -> ImageBox? {
        let key = "\(identifier)-blur-\(Int(targetSize.width))x\(Int(targetSize.height))" as NSString
        if let cached = blurCache.object(forKey: key) {
            return ImageBox(cached)
        }

        guard let base = await image(for: identifier, targetSize: targetSize)?.image,
              let source = CIImage(image: base) else {
            return nil
        }

        let blurred = source
            .clampedToExtent()
            .applyingGaussianBlur(sigma: sigma)
            .cropped(to: source.extent)

        guard let rendered = Self.ciContext.createCGImage(blurred, from: source.extent) else {
            return nil
        }

        let result = UIImage(cgImage: rendered)
        let cost = Int(result.size.width * result.size.height * 4)
        blurCache.setObject(result, forKey: key, cost: cost)
        return ImageBox(result)
    }

    private static func imageOptions() -> PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        return options
    }

    private func cancel(requestID: PHImageRequestID) {
        manager.cancelImageRequest(requestID)
    }
}

private final class ThumbnailRequestState: @unchecked Sendable {
    private let lock = NSLock()
    private var requestID: PHImageRequestID = PHInvalidImageRequestID
    private var continuation: CheckedContinuation<ImageBox?, Never>?
    private var finished = false
    private var cancelled = false

    func attach(continuation: CheckedContinuation<ImageBox?, Never>) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if cancelled || finished {
            finished = true
            return false
        }
        self.continuation = continuation
        return true
    }

    func set(requestID: PHImageRequestID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        self.requestID = requestID
        return !cancelled
    }

    func resume(with value: ImageBox?) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }

    func cancel() -> PHImageRequestID? {
        lock.lock()
        cancelled = true
        let id = requestID != PHInvalidImageRequestID ? requestID : nil
        let pending: CheckedContinuation<ImageBox?, Never>?
        if !finished {
            finished = true
            pending = continuation
            continuation = nil
        } else {
            pending = nil
        }
        lock.unlock()
        pending?.resume(returning: nil)
        return id
    }
}
