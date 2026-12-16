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

extension CompressionFailure {
    var keepsOriginal: Bool {
        switch self {
        case .outputNotSmaller, .dolbyVision, .unsupportedMedia: true
        case .assetUnavailable, .sourceUnreadable, .outputMissing, .outputUnreadable,
             .cancelled, .encodingFailed: false
        }
    }
}

extension CompressionFailure: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .assetUnavailable:
            "Cet élément n'est plus dans votre photothèque."
        case .sourceUnreadable:
            "Le fichier d'origine n'a pas pu être lu."
        case .unsupportedMedia:
            "Ce type de média n'est pas pris en charge."
        case .outputMissing:
            "Le fichier compressé n'a pas été créé."
        case .outputUnreadable:
            "Le fichier compressé n'a pas pu être ouvert."
        case .outputNotSmaller:
            "Le fichier compressé n'est pas plus petit que l'original."
        case .dolbyVision:
            "Les vidéos Dolby Vision sont préservées pour éviter le tone-mapping."
        case .cancelled:
            "La compression a été annulée."
        case .encodingFailed(let reason):
            "Échec de l'encodage : \(reason)"
        }
    }
}

enum CompressionPhase: Hashable, Sendable {
    case queued
    case preparing
    case compressing(progress: Double)
    case verifying
    case completed(savedBytes: Int64)
    case keptOriginal
    case failed(CompressionFailure)
    case cancelled

    var isTerminal: Bool {
        switch self {
        case .completed, .keptOriginal, .failed, .cancelled: true
        case .queued, .preparing, .compressing, .verifying: false
        }
    }

    var progress: Double {
        switch self {
        case .queued, .preparing: 0
        case .compressing(let progress): min(max(progress, 0), 1)
        case .verifying, .completed, .keptOriginal, .failed, .cancelled: 1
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
    var outputIdentifier: String?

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
        outputByteCount: Int64? = nil,
        outputIdentifier: String? = nil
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
        self.outputIdentifier = outputIdentifier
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