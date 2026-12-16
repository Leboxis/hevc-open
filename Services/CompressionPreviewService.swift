import AVFoundation
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

struct CompressionPreview {
    let original: UIImage
    let compressed: UIImage
    let measuredBytes: Int64?
    let isMeasured: Bool
    let targetLabel: String
}

@MainActor
final class CompressionPreviewService {
    static let shared = CompressionPreviewService()

    private let library = AppServices.library
    private var cache: [String: CompressionPreview] = [:]
    private var order: [String] = []
    private let cacheLimit = 6

    func preview(for item: MediaItem, options: CompressionOptions) async -> CompressionPreview? {
        let key = Self.cacheKey(item: item, options: options)
        if let cached = cache[key] {
            return cached
        }

        let built: CompressionPreview?
        switch item.kind {
        case .photo:
            built = await photoPreview(item: item, options: options)
        case .video:
            built = await videoPreview(item: item, options: options)
        }

        if let built {
            cache[key] = built
            order.append(key)
            while order.count > cacheLimit {
                cache.removeValue(forKey: order.removeFirst())
            }
        }
        return built
    }

    private func photoPreview(item: MediaItem, options: CompressionOptions) async -> CompressionPreview? {
        guard let source = await library.imageData(for: item.id) else { return nil }

        let format = options.effectiveImageFormat
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("hevc-preview-\(UUID().uuidString)")
            .appendingPathExtension(format.fileExtension)
        defer { try? FileManager.default.removeItem(at: url) }

        let data = source.data
        let quality = options.imageQuality
        let maxPixel = options.maxImagePixel

        let result: ImageCompressionResult? = try? await Task.detached(priority: .userInitiated) {
            try ImageCompressor().compress(
                data: data,
                format: format,
                quality: quality,
                maxPixelSize: maxPixel,
                outputURL: url
            )
        }.value

        guard let result,
              let compressedData = try? Data(contentsOf: url),
              let compressed = UIImage(data: compressedData),
              let original = await ThumbnailLoader.shared.image(
                  for: item.id,
                  targetSize: CGSize(width: 400, height: 400)
              ) else {
            return nil
        }

        return CompressionPreview(
            original: original,
            compressed: compressed,
            measuredBytes: result.outputByteCount,
            isMeasured: true,
            targetLabel: "\(format.displayName) · \(result.pixelWidth)×\(result.pixelHeight)"
        )
    }

    private func videoPreview(item: MediaItem, options: CompressionOptions) async -> CompressionPreview? {
        guard let source = await library.videoSource(for: item.id) else { return nil }
        defer {
            if source.isTemporary {
                try? FileManager.default.removeItem(at: source.url)
            }
        }

        let asset = AVURLAsset(url: source.url)
        let duration = (try? await asset.load(.duration))?.seconds ?? 0
        guard duration > 0 else { return nil }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.maximumSize = CGSize(width: 1920, height: 1920)

        let seconds = min(max(duration * 0.15, 0), max(duration - 0.1, 0))
        let generated = try? await generator.image(
            at: CMTime(seconds: seconds, preferredTimescale: 600)
        )
        guard let frame = generated?.image else { return nil }

        let target = CompressionPredictor.videoTarget(
            pixelWidth: item.pixelWidth,
            pixelHeight: item.pixelHeight,
            nominalFrameRate: item.frameRate,
            isHDR: item.hdrFormat != nil,
            sourceVideoBitrate: Double(item.byteCount) * 8 / duration,
            quality: options.videoQuality,
            maxLongEdge: options.maxLongEdge
        )
        let bitsPerPixel = Double(target.bitrate) / (Double(target.width * target.height) * target.frameRate)
        let quality = CompressionPredictor.heicQuality(forBitsPerPixel: bitsPerPixel)
        let longEdge = max(target.width, target.height)
        let box = CGImageBox(frame)

        let encoded: Data? = await Task.detached(priority: .userInitiated) {
            Self.renderPreview(from: box.image, longEdge: longEdge, quality: quality)
        }.value

        guard let encoded, let compressed = UIImage(data: encoded) else { return nil }

        return CompressionPreview(
            original: UIImage(cgImage: frame),
            compressed: compressed,
            measuredBytes: nil,
            isMeasured: false,
            targetLabel: "HEVC · \(target.width)×\(target.height) · \(Int(target.frameRate)) fps"
        )
    }

    nonisolated private static func renderPreview(
        from image: CGImage,
        longEdge: Int,
        quality: Double
    ) -> Data? {
        let sourceLongEdge = max(image.width, image.height)
        let scale = longEdge > 1 && sourceLongEdge > longEdge
            ? Double(longEdge) / Double(sourceLongEdge)
            : 1
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))

        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: space,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else {
            return nil
        }

        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        guard let scaled = context.makeImage() else { return nil }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("hevc-frame-\(UUID().uuidString)")
            .appendingPathExtension("heic")
        defer { try? FileManager.default.removeItem(at: url) }

        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.heic.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }

        let properties = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, scaled, properties)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return try? Data(contentsOf: url)
    }

    private static func cacheKey(item: MediaItem, options: CompressionOptions) -> String {
        [
            item.id,
            String(format: "%.3f", options.videoQuality),
            String(format: "%.3f", options.imageQuality),
            options.effectiveImageFormat.rawValue,
            options.maxLongEdge.map(String.init) ?? "-",
            options.maxImagePixel == .max ? "-" : String(options.maxImagePixel)
        ].joined(separator: "|")
    }
}
