import Foundation
import UniformTypeIdentifiers

enum CompressionPredictor {
    static let audioBitsPerSecond = 160_000.0
    static let minimumVideoBitrate = 500_000.0
    static let maximumVideoBitrate = 150_000_000.0
    static let videoContainerOverhead = 0.0075
    static let photoOverheadBytes = 12_000.0
    static let sourceBitrateSafeCap = 0.85

    struct VideoTarget: Hashable, Sendable {
        let width: Int
        let height: Int
        let frameRate: Double
        let bitrate: Int
    }

    static func videoTarget(
        pixelWidth: Int,
        pixelHeight: Int,
        nominalFrameRate: Double,
        isHDR: Bool,
        sourceVideoBitrate: Double,
        quality: Double,
        maxLongEdge: Int?
    ) -> VideoTarget {
        var width = max(2, pixelWidth)
        var height = max(2, pixelHeight)

        if let maxLongEdge, maxLongEdge > 1, max(width, height) > maxLongEdge {
            let factor = Double(maxLongEdge) / Double(max(width, height))
            width = max(2, Int((Double(width) * factor).rounded()) & ~1)
            height = max(2, Int((Double(height) * factor).rounded()) & ~1)
        }

        let frameRate = nominalFrameRate > 0 ? min(max(nominalFrameRate, 24), 60) : 30
        let desiredBitrate = CompressionPreset.videoBitsPerPixel(for: quality)
            * Double(width * height)
            * frameRate
            * (isHDR ? 1.25 : 1)
        let cappedBitrate = sourceVideoBitrate > 0
            ? min(desiredBitrate, sourceVideoBitrate * sourceBitrateSafeCap)
            : desiredBitrate
        let bitrate = Int(min(max(cappedBitrate, minimumVideoBitrate), maximumVideoBitrate))

        return VideoTarget(
            width: width,
            height: height,
            frameRate: frameRate,
            bitrate: bitrate
        )
    }

    static func heicBitsPerPixel(for quality: Double) -> Double {
        let resolved = min(max(quality, 0.1), 1)
        return 0.08 + 2.2 * pow(resolved, 3)
    }

    static func heicQuality(forBitsPerPixel bitsPerPixel: Double) -> Double {
        let normalized = max(0, (bitsPerPixel - 0.08) / 2.2)
        return min(max(pow(normalized, 1.0 / 3.0), 0.1), 1.0)
    }

    static func estimatedVideoSize(
        for item: MediaItem,
        options: CompressionOptions
    ) -> Int64? {
        guard item.duration > 0, item.pixelWidth > 1, item.pixelHeight > 1 else { return nil }

        let containerBitrate = Double(item.byteCount) * 8 / item.duration
        let audioBitrate = item.hasAudio
            ? min(audioBitsPerSecond, containerBitrate * 0.4)
            : 0
        let sourceVideoBitrate = max(0, containerBitrate - audioBitrate)

        let target = videoTarget(
            pixelWidth: item.pixelWidth,
            pixelHeight: item.pixelHeight,
            nominalFrameRate: item.frameRate,
            isHDR: item.hdrFormat != nil,
            sourceVideoBitrate: sourceVideoBitrate,
            quality: options.videoQuality,
            maxLongEdge: options.maxLongEdge
        )

        let videoBytes = Double(target.bitrate) / 8 * item.duration
        let audioBytes = audioBitrate / 8 * item.duration
        let projected = (videoBytes + audioBytes) * (1 + videoContainerOverhead)
        return Int64(projected.rounded(.down))
    }

    static func estimatedPhotoSize(
        for item: MediaItem,
        options: CompressionOptions
    ) -> Int64? {
        guard item.pixelWidth > 1, item.pixelHeight > 1 else { return nil }

        let sourcePixels = Double(item.pixelWidth) * Double(item.pixelHeight)
        let longEdge = max(item.pixelWidth, item.pixelHeight)
        let scaledPixels: Double

        if options.maxImagePixel > 1, longEdge > options.maxImagePixel {
            let factor = Double(options.maxImagePixel) / Double(longEdge)
            let width = (Double(item.pixelWidth) * factor).rounded()
            let height = (Double(item.pixelHeight) * factor).rounded()
            scaledPixels = max(1, width * height)
        } else {
            scaledPixels = sourcePixels
        }

        let sourceBitsPerPixel = Double(item.byteCount) * 8 / sourcePixels
        let complexity = min(
            max(sourceBitsPerPixel / typicalBitsPerPixel(for: item), 0.7),
            1.6
        )
        let targetBitsPerPixel = heicBitsPerPixel(for: options.imageQuality) * complexity
        let projected = scaledPixels * targetBitsPerPixel / 8 + photoOverheadBytes
        return Int64(projected.rounded(.down))
    }

    static func estimate(for item: MediaItem, options: CompressionOptions) -> CompressionEstimate {
        guard item.byteCount > 0 else { return .zero(sourceBytes: item.byteCount) }

        let projected: Int64? = switch item.kind {
        case .video: estimatedVideoSize(for: item, options: options)
        case .photo: estimatedPhotoSize(for: item, options: options)
        }

        guard let projected else { return .zero(sourceBytes: item.byteCount) }
        let capped = min(max(projected, 0), item.byteCount)
        return CompressionEstimate(sourceBytes: item.byteCount, estimatedBytes: capped)
    }

    static func typicalBitsPerPixel(for item: MediaItem) -> Double {
        guard let type = UTType(item.uniformTypeIdentifier) else { return 1.6 }
        if type.conforms(to: .heic) || type.conforms(to: .heif) {
            return 1.0
        }
        if type.conforms(to: .jpeg) {
            return 2.2
        }
        if type.conforms(to: .png) || type.conforms(to: .tiff) {
            return 6.0
        }
        return 1.6
    }
}
