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
    func encode(source: Data, quality: Double, to url: URL) throws
}

struct HEICEncoder: ImageEncoding {
    let format: ImageFormat = .heic

    func encode(source data: Data, quality: Double, to url: URL) throws {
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
        let destinationProperties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: min(max(quality, 0.1), 1.0)
        ]
        CGImageDestinationSetProperties(destination, destinationProperties as CFDictionary)
        CGImageDestinationAddImageFromSource(destination, source, 0, properties as CFDictionary)

        guard CGImageDestinationFinalize(destination) else {
            throw CompressionFailure.encodingFailed("ImageIO could not finalize the HEIC file.")
        }
    }
}

struct AVIFEncoder: ImageEncoding {
    let format: ImageFormat = .avif

    func encode(source data: Data, quality: Double, to url: URL) throws {
        throw CompressionFailure.encodingFailed(
            "AVIF encoding needs the libavif XCFramework. HEIC is used in this build."
        )
    }
}

struct ImageCompressor: Sendable {
    func compress(
        data: Data,
        preset: CompressionPreset,
        format: ImageFormat,
        outputURL: URL
    ) throws -> ImageCompressionResult {
        try? FileManager.default.removeItem(at: outputURL)

        let encoder: any ImageEncoding = switch format {
        case .heic: HEICEncoder()
        case .avif: AVIFEncoder()
        }

        try encoder.encode(source: data, quality: preset.imageQuality, to: outputURL)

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
