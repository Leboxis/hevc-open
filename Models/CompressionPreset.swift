import Foundation

struct CompressionPreset: Identifiable, Hashable, Sendable, Codable {
    let id: String
    let name: String
    let summary: String
    let defaultQuality: Double

    static let highQuality = CompressionPreset(
        id: "high-quality",
        name: "Haute qualité",
        summary: "Conserve les détails fins et le HDR",
        defaultQuality: 0.85
    )

    static let balanced = CompressionPreset(
        id: "balanced",
        name: "Équilibré",
        summary: "Meilleur rapport taille-qualité",
        defaultQuality: 0.60
    )

    static let maximumSavings = CompressionPreset(
        id: "maximum-savings",
        name: "Économies maximales",
        summary: "Fichiers plus petits, détails doux",
        defaultQuality: 0.40
    )

    static let all: [CompressionPreset] = [.highQuality, .balanced, .maximumSavings]
    static let defaultPreset: CompressionPreset = .balanced

    var shortName: String {
        switch id {
        case "high-quality": "Élevée"
        case "maximum-savings": "Max"
        default: name
        }
    }

    static func preset(id: String) -> CompressionPreset? {
        all.first { $0.id == id }
    }

    static func closest(to quality: Double) -> CompressionPreset {
        all.min {
            abs($0.defaultQuality - quality) < abs($1.defaultQuality - quality)
        } ?? .balanced
    }

    static func videoBitsPerPixel(for quality: Double) -> Double {
        let clamped = min(max(quality, 0.35), 0.9)
        return 0.02 + (clamped - 0.35) * 0.16
    }

    static func imageCompressionQuality(for quality: Double) -> Double {
        min(max(quality + 0.02, 0.3), 0.92)
    }
}

struct CompressionEstimate: Hashable, Sendable {
    let sourceBytes: Int64
    let estimatedBytes: Int64

    var savingsBytes: Int64 { max(0, sourceBytes - estimatedBytes) }

    var savingsFraction: Double {
        guard sourceBytes > 0 else { return 0 }
        return Double(savingsBytes) / Double(sourceBytes)
    }

    var savingsPercent: Int {
        Int((savingsFraction * 100).rounded(.down))
    }

    var hasSavings: Bool { savingsBytes > 0 }

    var savingsLabel: String {
        hasSavings ? "Économisez \(savingsPercent)%" : "Aucun gain"
    }

    var estimatedSizeLabel: String {
        estimatedBytes.formatted(.byteCount(style: .file))
    }

    static func zero(sourceBytes: Int64) -> CompressionEstimate {
        CompressionEstimate(sourceBytes: sourceBytes, estimatedBytes: sourceBytes)
    }
}
