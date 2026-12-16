import Foundation
import UniformTypeIdentifiers

enum MediaKind: String, Codable, CaseIterable, Sendable {
    case photo
    case video
}

enum VideoCodec: Hashable, Codable, Sendable {
    case hevc
    case h264
    case av1
    case vp9
    case proRes
    case other(String)

    init(fourCC: String) {
        switch fourCC {
        case "hvc1", "hev1", "dvh1", "dvhe":
            self = .hevc
        case "avc1", "avc3":
            self = .h264
        case "av01":
            self = .av1
        case "vp09":
            self = .vp9
        case "ap4h", "apch", "apcn", "apcs", "apco":
            self = .proRes
        default:
            self = .other(fourCC)
        }
    }

    var displayName: String {
        switch self {
        case .hevc: "HEVC"
        case .h264: "H.264"
        case .av1: "AV1"
        case .vp9: "VP9"
        case .proRes: "ProRes"
        case .other(let code): code.isEmpty ? "Unknown" : code
        }
    }

    var isHEVC: Bool { self == .hevc }
}

enum HDRFormat: String, Codable, CaseIterable, Sendable {
    case hlg
    case hdr10
    case dolbyVision

    var displayName: String {
        switch self {
        case .hlg: "HLG"
        case .hdr10: "HDR10"
        case .dolbyVision: "Dolby Vision"
        }
    }
}

struct GeoCoordinate: Hashable, Codable, Sendable {
    let latitude: Double
    let longitude: Double
}

struct MediaItem: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let kind: MediaKind
    let creationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    let duration: TimeInterval
    let byteCount: Int64
    let uniformTypeIdentifier: String
    let isFavorite: Bool
    let isInCloud: Bool
    let codec: VideoCodec?
    let frameRate: Double
    let hdrFormat: HDRFormat?
    let hasAudio: Bool
    let coordinate: GeoCoordinate?
    let originalFilename: String?
    let modificationDate: Date?
    let isLivePhoto: Bool
    let isScreenshot: Bool
    let isPanorama: Bool

    init(
        id: String,
        kind: MediaKind,
        creationDate: Date?,
        pixelWidth: Int,
        pixelHeight: Int,
        duration: TimeInterval,
        byteCount: Int64,
        uniformTypeIdentifier: String,
        isFavorite: Bool,
        isInCloud: Bool,
        codec: VideoCodec? = nil,
        frameRate: Double = 0,
        hdrFormat: HDRFormat? = nil,
        hasAudio: Bool = false,
        coordinate: GeoCoordinate? = nil,
        originalFilename: String? = nil,
        modificationDate: Date? = nil,
        isLivePhoto: Bool = false,
        isScreenshot: Bool = false,
        isPanorama: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.creationDate = creationDate
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.duration = duration
        self.byteCount = byteCount
        self.uniformTypeIdentifier = uniformTypeIdentifier
        self.isFavorite = isFavorite
        self.isInCloud = isInCloud
        self.codec = codec
        self.frameRate = frameRate
        self.hdrFormat = hdrFormat
        self.hasAudio = hasAudio
        self.coordinate = coordinate
        self.originalFilename = originalFilename
        self.modificationDate = modificationDate
        self.isLivePhoto = isLivePhoto
        self.isScreenshot = isScreenshot
        self.isPanorama = isPanorama
    }

    var isVideo: Bool { kind == .video }

    var isOptimized: Bool {
        switch kind {
        case .video: codec?.isHEVC == true
        case .photo: UTType(uniformTypeIdentifier)?.conforms(to: .heic) == true
        }
    }

    var longEdge: Int { max(pixelWidth, pixelHeight) }

    var resolutionLabel: String {
        switch longEdge {
        case 7680...: "8K"
        case 3840...: "4K"
        case 1920...: "Full HD"
        case 1280...: "HD"
        default: pixelWidth > 0 ? "\(pixelWidth)×\(pixelHeight)" : "Unknown"
        }
    }

    var megapixelLabel: String {
        guard pixelWidth > 0, pixelHeight > 0 else { return "Photo" }
        let megapixels = Double(pixelWidth * pixelHeight) / 1_000_000
        let value = megapixels.formatted(.number.precision(.fractionLength(0)))
        return "\(value) MP"
    }

    var durationLabel: String {
        guard isVideo, duration > 0 else { return "" }
        let totalSeconds = Int(duration.rounded())
        if totalSeconds < 60 {
            return "\(totalSeconds)s"
        }
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        if minutes < 60 {
            return String(format: "%d:%02d", minutes, seconds)
        }
        return String(format: "%d:%02d:%02d", minutes / 60, minutes % 60, seconds)
    }

    var formatLabel: String {
        guard let type = UTType(uniformTypeIdentifier) else {
            return isVideo ? "Video" : "Photo"
        }
        if type.conforms(to: .heic) { return "HEIC" }
        if type.conforms(to: .heif) { return "HEIF" }
        if type.conforms(to: .jpeg) { return "JPEG" }
        if type.conforms(to: .png) { return "PNG" }
        if type.conforms(to: .quickTimeMovie) { return "MOV" }
        if type.conforms(to: .mpeg4Movie) { return "MP4" }
        return type.preferredFilenameExtension?.uppercased() ?? (isVideo ? "Video" : "Photo")
    }

    var byteCountLabel: String {
        byteCount.formatted(.byteCount(style: .file))
    }

    var detailSubtitle: String {
        switch kind {
        case .video:
            [durationLabel, resolutionLabel].filter { !$0.isEmpty }.joined(separator: " · ")
        case .photo:
            "\(megapixelLabel) · \(formatLabel)"
        }
    }

    func estimatedSavings(
        using preset: CompressionPreset,
        videoQuality: Double? = nil,
        imageQuality: Double? = nil
    ) -> CompressionEstimate {
        preset.estimate(for: self, videoQuality: videoQuality, imageQuality: imageQuality)
    }

    func settingFavorite(_ value: Bool) -> MediaItem {
        MediaItem(
            id: id,
            kind: kind,
            creationDate: creationDate,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            duration: duration,
            byteCount: byteCount,
            uniformTypeIdentifier: uniformTypeIdentifier,
            isFavorite: value,
            isInCloud: isInCloud,
            codec: codec,
            frameRate: frameRate,
            hdrFormat: hdrFormat,
            hasAudio: hasAudio,
            coordinate: coordinate,
            originalFilename: originalFilename,
            modificationDate: modificationDate,
            isLivePhoto: isLivePhoto,
            isScreenshot: isScreenshot,
            isPanorama: isPanorama
        )
    }

    func mergingVideoMetadata(
        codec: VideoCodec?,
        width: Int,
        height: Int,
        frameRate: Double,
        hdrFormat: HDRFormat?,
        hasAudio: Bool
    ) -> MediaItem {
        MediaItem(
            id: id,
            kind: kind,
            creationDate: creationDate,
            pixelWidth: width > 0 ? width : pixelWidth,
            pixelHeight: height > 0 ? height : pixelHeight,
            duration: duration,
            byteCount: byteCount,
            uniformTypeIdentifier: uniformTypeIdentifier,
            isFavorite: isFavorite,
            isInCloud: isInCloud,
            codec: codec ?? self.codec,
            frameRate: frameRate > 0 ? frameRate : self.frameRate,
            hdrFormat: hdrFormat ?? self.hdrFormat,
            hasAudio: hasAudio,
            coordinate: coordinate,
            originalFilename: originalFilename,
            modificationDate: modificationDate,
            isLivePhoto: isLivePhoto,
            isScreenshot: isScreenshot,
            isPanorama: isPanorama
        )
    }
}
