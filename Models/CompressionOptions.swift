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
    var replaceOriginals: Bool
    var originalsDeletionApproved: Bool
    var imageFormat: ImageFormat

    init(
        preset: CompressionPreset = .defaultPreset,
        replaceOriginals: Bool = false,
        originalsDeletionApproved: Bool = false,
        imageFormat: ImageFormat = .heic
    ) {
        self.preset = preset
        self.replaceOriginals = replaceOriginals
        self.originalsDeletionApproved = originalsDeletionApproved
        self.imageFormat = imageFormat
    }
}

enum PauseReason: String, Sendable, Equatable {
    case thermal
}

enum CompressionEvent: Sendable {
    case queueStarted(total: Int)
    case jobStarted(CompressionJob)
    case progress(assetIdentifier: String, fraction: Double)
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
}
