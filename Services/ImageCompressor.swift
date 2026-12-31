import Foundation
import ImageIO
import UniformTypeIdentifiers

struct ImageCompressionResult: Sendable {
    let outputByteCount: Int64
    let pixelWidth: Int
    let pixelHeight: Int
}

protocol ImageEncoding: Sendable {
    var format: ImageFormat { get }
    func encode(source: Data, quality: Double, maxPixelSize: Int, to url: URL) throws
}

struct HEICEncoder: ImageEncoding {
    let format: ImageFormat = .heic

    func encode(source data: Data, quality: Double, maxPixelSize: Int, to url: URL) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw CompressionFailure.sourceUnreadable
        }
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.heic.identifier as CFString,
            1,
            nil
        ) else {
            throw CompressionFailure.encodingFailed("The HEIC encoder could not be created.")
        }

        let properties = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]) ?? [:]
        let clampedQuality = min(max(quality, 0.1), 1.0)
        let longEdge = max(
            properties[kCGImagePropertyPixelWidth as String] as? Int ?? 0,
            properties[kCGImagePropertyPixelHeight as String] as? Int ?? 0
        )

        var encodeOptions: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: clampedQuality,
            kCGImageDestinationPreserveGainMap: true
        ]
        if maxPixelSize > 0, longEdge > maxPixelSize {
            encodeOptions[kCGImageDestinationImageMaxPixelSize] = maxPixelSize
        }

        CGImageDestinationSetProperties(destination, encodeOptions as CFDictionary)
        // Automatically inherits ICC/Display P3 profile, EXIF/GPS/TIFF metadata, orientation,
        // and rescales any embedded HDR gain map alongside kCGImageDestinationImageMaxPixelSize.
        CGImageDestinationAddImageFromSource(destination, source, 0, encodeOptions as CFDictionary)

        guard CGImageDestinationFinalize(destination) else {
            throw CompressionFailure.encodingFailed("ImageIO could not finalize the HEIC file.")
        }
    }
}

struct AVIFEncoder: ImageEncoding {
    let format: ImageFormat = .avif

    func encode(source data: Data, quality: Double, maxPixelSize: Int, to url: URL) throws {
        throw CompressionFailure.encodingFailed(
            "AVIF encoding needs the libavif XCFramework. HEIC is used in this build."
        )
    }
}

struct ImageCompressor: Sendable {
    func compress(
        data: Data,
        format: ImageFormat,
        quality: Double,
        maxPixelSize: Int,
        outputURL: URL
    ) throws -> ImageCompressionResult {
        try? FileManager.default.removeItem(at: outputURL)

        let encoder: any ImageEncoding = switch format {
        case .heic: HEICEncoder()
        case .avif: AVIFEncoder()
        }

        try encoder.encode(source: data, quality: quality, maxPixelSize: maxPixelSize, to: outputURL)

        guard let source = CGImageSourceCreateWithURL(outputURL as CFURL, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw CompressionFailure.outputUnreadable
        }

        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        let width = properties?[kCGImagePropertyPixelWidth as String] as? Int ?? 0
        let height = properties?[kCGImagePropertyPixelHeight as String] as? Int ?? 0
        let bytes = (try? FileManager.default.attributesOfItem(atPath: outputURL.path))?[.size] as? NSNumber

        guard let outputBytes = bytes?.int64Value, outputBytes > 0 else {
            throw CompressionFailure.outputMissing
        }

        return ImageCompressionResult(
            outputByteCount: outputBytes,
            pixelWidth: width,
            pixelHeight: height
        )
    }
}
