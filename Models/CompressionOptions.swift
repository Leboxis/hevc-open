import Foundation

enum ImageFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case heic
    case avif

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .heic: "HEIC"
        case .avif: "AVIF"
        }
    }

    var uniformTypeIdentifier: String {
        switch self {
        case .heic: "public.heic"
        case .avif: "public.avif"
        }
    }

    var fileExtension: String {
        switch self {
        case .heic: "heic"
        case .avif: "avif"
        }
    }

    var isAvailable: Bool {
        switch self {
        case .heic: true
        case .avif: false
        }
    }
}

struct CompressionOptions: Sendable, Equatable {
    var preset: CompressionPreset
    var videoQuality: Double
    var imageQuality: Double
    var replaceOriginals: Bool
    var originalsDeletionApproved: Bool
    var imageFormat: ImageFormat
    var maxLongEdge: Int?
    var maxFrameRate: Double?
    var maxImagePixel: Int
    var keepLivePhoto: Bool

    init(
        preset: CompressionPreset = .defaultPreset,
        videoQuality: Double? = nil,
        imageQuality: Double? = nil,
        replaceOriginals: Bool = false,
        originalsDeletionApproved: Bool = false,
        imageFormat: ImageFormat = .heic,
        maxLongEdge: Int? = nil,
        maxFrameRate: Double? = nil,
        maxImagePixel: Int = .max,
        keepLivePhoto: Bool = true
    ) {
        let resolvedVideoQuality = min(max(videoQuality ?? preset.defaultQuality, 0.35), 0.9)
        self.preset = preset
        self.videoQuality = resolvedVideoQuality
        self.imageQuality = min(
            max(imageQuality ?? CompressionPreset.imageCompressionQuality(for: resolvedVideoQuality), 0.3),
            0.92
        )
        self.replaceOriginals = replaceOriginals
        self.originalsDeletionApproved = originalsDeletionApproved
        self.imageFormat = imageFormat
        self.maxLongEdge = maxLongEdge
        self.maxFrameRate = maxFrameRate
        self.maxImagePixel = maxImagePixel
        self.keepLivePhoto = keepLivePhoto
    }
}

extension CompressionOptions {
    var effectiveImageFormat: ImageFormat {
        imageFormat.isAvailable ? imageFormat : .heic
    }

    func estimate(for item: MediaItem) -> CompressionEstimate {
        CompressionPredictor.estimate(for: item, options: self)
    }
}

enum PauseReason: String, Sendable, Equatable {
    case thermal
}

enum CompressionEvent: Sendable {
    case queueStarted(total: Int)
    case jobStarted(CompressionJob)
    case progress(assetIdentifier: String, fraction: Double)
    case jobVerifying(assetIdentifier: String)
    case jobCompleted(CompressionJob)
    case jobFailed(CompressionJob)
    case queuePaused(PauseReason)
    case queueResumed
    case queueFinished(CompressionStats)
}

enum QueuePhase: Sendable, Equatable {
    case idle
    case running(total: Int)
    case paused(PauseReason)
    case finished

    var isPaused: Bool {
        if case .paused = self { return true }
        return false
    }
}
