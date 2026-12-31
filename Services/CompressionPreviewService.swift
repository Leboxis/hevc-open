import AVFoundation
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

enum CompressionPreviewContent {
    case photo(original: UIImage, compressed: UIImage)
    case video(originalURL: URL, compressedURL: URL, clipDuration: Double)
}

private struct PreviewBox: Sendable {
    static let displaySize = CGSize(width: 900, height: 900)

    let result: ImageCompressionResult
    let original: ImageBox
    let compressed: ImageBox
}

struct CompressionPreview {
    let content: CompressionPreviewContent
    let measuredBytes: Int64?
    let measurementNote: String?
    let targetLabel: String

    var isMeasured: Bool { measuredBytes != nil }
}

@MainActor
final class CompressionPreviewService {
    static let shared = CompressionPreviewService()

    private static let clipSeconds = 3.0

    private let library = AppServices.library
    private var cache: [String: CompressionPreview] = [:]
    private var directories: [String: URL] = [:]
    private var order: [String] = []
    private let cacheLimit = 4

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
            built = await videoPreview(key: key, item: item, options: options)
        }

        if let built {
            cache[key] = built
            order.append(key)
            while order.count > cacheLimit {
                evict(order.removeFirst())
            }
        }
        return built
    }

    private func evict(_ key: String) {
        cache.removeValue(forKey: key)
        if let directory = directories.removeValue(forKey: key) {
            try? FileManager.default.removeItem(at: directory)
        }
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

        let box: PreviewBox? = await Task.detached(priority: .userInitiated) { () -> PreviewBox? in
            guard let result = try? ImageCompressor().compress(
                data: data,
                format: format,
                quality: quality,
                maxPixelSize: maxPixel,
                outputURL: url
            ) else {
                return nil
            }
            guard let originalDecoded = UIImage(data: data),
                  let compressedData = try? Data(contentsOf: url),
                  let compressedDecoded = UIImage(data: compressedData) else {
                return nil
            }
            let originalDisplay = await originalDecoded.byPreparingThumbnail(ofSize: PreviewBox.displaySize) ?? originalDecoded
            let compressedDisplay = await compressedDecoded.byPreparingThumbnail(ofSize: PreviewBox.displaySize) ?? compressedDecoded
            return PreviewBox(
                result: result,
                original: ImageBox(originalDisplay),
                compressed: ImageBox(compressedDisplay)
            )
        }.value

        guard let box else { return nil }

        return CompressionPreview(
            content: .photo(original: box.original.image, compressed: box.compressed.image),
            measuredBytes: box.result.outputByteCount,
            measurementNote: "Taille mesurée sur cet aperçu",
            targetLabel: "\(format.displayName) · \(box.result.pixelWidth)×\(box.result.pixelHeight)"
        )
    }

    private func videoPreview(
        key: String,
        item: MediaItem,
        options: CompressionOptions
    ) async -> CompressionPreview? {
        guard let source = await library.videoSource(for: item.id) else { return nil }
        var ownsTemporarySource = source.isTemporary
        defer {
            if ownsTemporarySource {
                try? FileManager.default.removeItem(at: source.url)
            }
        }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hevc-preview-\(UUID().uuidString)", isDirectory: true)
        guard (try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )) != nil else {
            return nil
        }

        let originalURL: URL
        if source.isTemporary {
            let movedURL = directory.appendingPathComponent("original.mov")
            do {
                try FileManager.default.moveItem(at: source.url, to: movedURL)
                ownsTemporarySource = false
                originalURL = movedURL
            } catch {
                try? FileManager.default.removeItem(at: directory)
                return nil
            }
        } else {
            originalURL = source.url
        }
        let compressedURL = directory.appendingPathComponent("compressed.mov")

        let clipDuration = min(Self.clipSeconds, item.duration > 0 ? item.duration : Self.clipSeconds)
        let range = CMTimeRange(
            start: .zero,
            duration: CMTime(seconds: clipDuration, preferredTimescale: 600)
        )

        let result: VideoCompressionResult?
        do {
            result = try await VideoCompressor().compress(
                sourceURL: originalURL,
                outputURL: compressedURL,
                quality: options.videoQuality,
                maxLongEdge: options.maxLongEdge,
                maxFrameRate: options.maxFrameRate,
                timeRange: range,
                cancellation: CancellationBox(),
                progress: { _ in }
            )
        } catch {
            result = nil
        }

        guard let result, clipDuration > 0 else {
            try? FileManager.default.removeItem(at: directory)
            return nil
        }

        let target = CompressionPredictor.videoTarget(
            pixelWidth: item.pixelWidth,
            pixelHeight: item.pixelHeight,
            nominalFrameRate: item.frameRate,
            isHDR: item.hdrFormat != nil,
            sourceVideoBitrate: item.duration > 0
                ? Double(item.byteCount) * 8 / item.duration
                : 0,
            quality: options.videoQuality,
            maxLongEdge: options.maxLongEdge,
            maxFrameRate: options.maxFrameRate
        )

        let projected = item.duration > 0
            ? Int64(Double(result.outputByteCount) / clipDuration * item.duration)
            : result.outputByteCount

        directories[key] = directory

        return CompressionPreview(
            content: .video(
                originalURL: originalURL,
                compressedURL: compressedURL,
                clipDuration: clipDuration
            ),
            measuredBytes: projected,
            measurementNote: "Taille mesurée sur un extrait de \(Int(clipDuration.rounded())) s",
            targetLabel: "HEVC \(target.width)×\(target.height) · \(Int(target.frameRate)) fps"
        )
    }

    private static func cacheKey(item: MediaItem, options: CompressionOptions) -> String {
        [
            item.id,
            String(format: "%.3f", options.videoQuality),
            String(format: "%.3f", options.imageQuality),
            options.effectiveImageFormat.rawValue,
            options.maxLongEdge.map(String.init) ?? "-",
            options.maxFrameRate.map { String(format: "%.0f", $0) } ?? "-",
            options.maxImagePixel == .max ? "-" : String(options.maxImagePixel)
        ].joined(separator: "|")
    }
}
