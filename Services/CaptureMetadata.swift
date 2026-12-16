import Foundation
import ImageIO

struct CaptureMetadata: Sendable, Equatable {
    let cameraModel: String?
    let lensModel: String?
    let iso: Int?

    var hasDevice: Bool { cameraModel != nil || lensModel != nil }
    var hasExposure: Bool { iso != nil }
}

extension PhotoLibraryService {
    func captureMetadata(for identifier: String) async -> CaptureMetadata? {
        guard let image = await imageData(for: identifier),
              let source = CGImageSourceCreateWithData(image.data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
            return nil
        }

        let tiff = properties[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
        let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any]

        let model = tiff?[kCGImagePropertyTIFFModel as String] as? String
        let lens = exif?[kCGImagePropertyExifLensModel as String] as? String
        let iso = (exif?[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.intValue

        guard model != nil || lens != nil || iso != nil else { return nil }

        return CaptureMetadata(cameraModel: model, lensModel: lens, iso: iso)
    }
}
