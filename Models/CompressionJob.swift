import Foundation

enum CompressionFailure: Error, Hashable, Sendable {
    case assetUnavailable
    case sourceUnreadable
    case unsupportedMedia
    case outputMissing
    case outputUnreadable
    case outputNotSmaller
    case dolbyVision
    case cancelled
    case encodingFailed(String)
}

extension CompressionFailure: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .assetUnavailable:
            "This item is no longer in your photo library."
        case .sourceUnreadable:
            "The original file could not be read."
        case .unsupportedMedia:
            "This media type is not supported."
        case .outputMissing:
            "The compressed file was not created."
        case .outputUnreadable:
            "The compressed file could not be opened."
        case .outputNotSmaller:
            "The compressed file is not smaller than the original."
        case .dolbyVision:
            "Dolby Vision videos are preserved to avoid tone-mapping."
        case .cancelled:
            "Compression was cancelled."
        case .encodingFailed(let reason):
            "Encoding failed: \(reason)"
        }
    }
}

enum CompressionPhase: Hashable, Sendable {
    case queued
    case preparing
    case compressing(progress: Double)
    case verifying
    case completed(savedBytes: Int64)
    case failed(CompressionFailure)
    case cancelled

    var isTerminal: Bool {
        switch self {
        case .completed, .failed, .cancelled: true
        case .queued, .preparing, .compressing, .verifying: false
        }
    }

    var progress: Double {
        switch self {
        case .queued, .preparing: 0
        case .compressing(let progress): min(max(progress, 0), 1)
        case .verifying, .completed, .failed, .cancelled: 1
        }
    }
}

struct CompressionJob: Identifiable, Hashable, Sendable {
    let id: UUID
    let assetIdentifier: String
    let kind: MediaKind
    let presetID: String
    let sourceBytes: Int64
    let estimatedBytes: Int64
    let createdAt: Date
    var phase: CompressionPhase
    var updatedAt: Date
    var outputByteCount: Int64?

    init(
        id: UUID = UUID(),
        assetIdentifier: String,
        kind: MediaKind,
        presetID: String,
        sourceBytes: Int64,
        estimatedBytes: Int64,
        createdAt: Date = .now,
        phase: CompressionPhase = .queued,
        updatedAt: Date = .now,
        outputByteCount: Int64? = nil
    ) {
        self.id = id
        self.assetIdentifier = assetIdentifier
        self.kind = kind
        self.presetID = presetID
        self.sourceBytes = sourceBytes
        self.estimatedBytes = estimatedBytes
        self.createdAt = createdAt
        self.phase = phase
        self.updatedAt = updatedAt
        self.outputByteCount = outputByteCount
    }

    var savedBytes: Int64 {
        if case .completed(let savedBytes) = phase {
            return savedBytes
        }
        return 0
    }

    var savingsPercent: Int? {
        guard sourceBytes > 0, savedBytes > 0 else { return nil }
        return Int((Double(savedBytes) / Double(sourceBytes) * 100).rounded(.down))
    }
}
