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
        let destinationProperties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: min(max(quality, 0.1), 1.0)
        ]
        CGImageDestinationSetProperties(destination, destinationProperties as CFDictionary)

        let longEdge = max(
            properties[kCGImagePropertyPixelWidth as String] as? Int ?? 0,
            properties[kCGImagePropertyPixelHeight as String] as? Int ?? 0
        )

        if maxPixelSize > 0, longEdge > maxPixelSize {
            let thumbnailOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
            ]
            guard let scaled = CGImageSourceCreateThumbnailAtIndex(
                source,
                0,
                thumbnailOptions as CFDictionary
            ) else {
                throw CompressionFailure.encodingFailed("The photo could not be resized.")
            }

            var scaledProperties = properties
            scaledProperties.removeValue(forKey: kCGImagePropertyPixelWidth as String)
            scaledProperties.removeValue(forKey: kCGImagePropertyPixelHeight as String)
            scaledProperties[kCGImagePropertyOrientation as String] = 1
            CGImageDestinationAddImage(destination, scaled, scaledProperties as CFDictionary)
        } else {
            CGImageDestinationAddImageFromSource(destination, source, 0, properties as CFDictionary)
        }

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
