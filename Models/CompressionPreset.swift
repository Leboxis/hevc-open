import Foundation

struct CompressionPreset: Identifiable, Hashable, Sendable, Codable {
    let id: String
    let name: String
    let summary: String
    let defaultQuality: Double
    let videoBitsPerPixelPerFrame: Double
    let imageBitsPerPixel: Double
    let imageQuality: Double
    let avifQuality: Double

    static let highQuality = CompressionPreset(
        id: "high-quality",
        name: L10n.text("High quality"),
        summary: L10n.text("Keeps fine detail and HDR"),
        defaultQuality: 0.85,
        videoBitsPerPixelPerFrame: 0.085,
        imageBitsPerPixel: 1.15,
        imageQuality: 0.82,
        avifQuality: 0.62
    )

    static let balanced = CompressionPreset(
        id: "balanced",
        name: L10n.text("Balanced"),
        summary: L10n.text("Best size-to-quality ratio"),
        defaultQuality: 0.60,
        videoBitsPerPixelPerFrame: 0.06,
        imageBitsPerPixel: 0.8,
        imageQuality: 0.62,
        avifQuality: 0.48
    )

    static let maximumSavings = CompressionPreset(
        id: "maximum-savings",
        name: L10n.text("Maximum savings"),
        summary: L10n.text("Smallest files, softer detail"),
        defaultQuality: 0.40,
        videoBitsPerPixelPerFrame: 0.035,
        imageBitsPerPixel: 0.5,
        imageQuality: 0.45,
        avifQuality: 0.34
    )

    static let all: [CompressionPreset] = [.highQuality, .balanced, .maximumSavings]
    static let defaultPreset: CompressionPreset = .balanced

    var shortName: String {
        switch id {
        case "high-quality": L10n.text("High")
        case "maximum-savings": L10n.text("Max")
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

    static func imageBitsPerPixel(for quality: Double) -> Double {
        let clamped = min(max(quality, 0.35), 0.9)
        return 0.25 + clamped * 0.95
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

    var savingsLabel: String { L10n.format("Save %lld%%", savingsPercent) }

    var estimatedSizeLabel: String {
        estimatedBytes.formatted(.byteCount(style: .file))
    }

    static func zero(sourceBytes: Int64) -> CompressionEstimate {
        CompressionEstimate(sourceBytes: sourceBytes, estimatedBytes: sourceBytes)
    }
}

extension CompressionPreset {
    func estimate(
        for item: MediaItem,
        videoQuality: Double? = nil,
        imageQuality: Double? = nil
    ) -> CompressionEstimate {
        let sourceBytes = Double(item.byteCount)
        guard sourceBytes > 0, item.pixelWidth > 1, item.pixelHeight > 1 else {
            return .zero(sourceBytes: item.byteCount)
        }

        let pixels = Double(item.pixelWidth) * Double(item.pixelHeight)
        let resolvedVideoBPP = videoQuality.map { Self.videoBitsPerPixel(for: $0) }
            ?? videoBitsPerPixelPerFrame
        let resolvedImageBPP = imageQuality.map { Self.imageBitsPerPixel(for: $0) }
            ?? imageBitsPerPixel

        let targetBytes: Double
        switch item.kind {
        case .video:
            guard item.duration > 0 else { return .zero(sourceBytes: item.byteCount) }
            let frameRate = item.frameRate > 0 ? min(max(item.frameRate, 23.976), 60) : 30
            let hdrMultiplier = item.hdrFormat != nil ? 1.25 : 1.0
            targetBytes = resolvedVideoBPP * pixels * frameRate * item.duration / 8 * hdrMultiplier
        case .photo:
            targetBytes = resolvedImageBPP * pixels / 8
        }

        let floorBytes = sourceBytes * 0.02
        let cappedBytes = min(max(targetBytes, floorBytes), sourceBytes * 0.95)
        let estimatedBytes = min(item.byteCount, Int64(cappedBytes.rounded(.down)))
        return CompressionEstimate(sourceBytes: item.byteCount, estimatedBytes: estimatedBytes)
    }
}
