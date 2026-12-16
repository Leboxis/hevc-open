import Foundation

enum CompressionLevel: String, CaseIterable, Identifiable, Codable, Sendable {
    case soft
    case standard
    case strong
    case maximum

    var id: String { rawValue }

    var title: String {
        switch self {
        case .soft: "Doux"
        case .standard: "Standard"
        case .strong: "Élevé"
        case .maximum: "Max"
        }
    }

    var videoQualityLabel: String {
        switch self {
        case .soft: "Qualité maximale"
        case .standard: "Rendu similaire"
        case .strong: "Un peu plus doux"
        case .maximum: "Beaucoup plus doux"
        }
    }

    var photoQualityLabel: String {
        switch self {
        case .soft: "Qualité maximale"
        case .standard: "Rendu similaire"
        case .strong: "Un peu plus doux"
        case .maximum: "Un peu plus doux"
        }
    }

    var quality: Double {
        switch self {
        case .soft: 0.85
        case .standard: 0.65
        case .strong: 0.5
        case .maximum: 0.4
        }
    }
}

struct VideoCompressionSettings: Codable, Equatable, Sendable {
    var level: CompressionLevel = .standard
    var keepOriginalResolution = false

    var maxLongEdge: Int? {
        guard !keepOriginalResolution else { return nil }
        return level == .maximum ? 720 : 1080
    }

    var maxFrameRate: Double? {
        switch level {
        case .soft: nil
        case .standard, .strong: 60
        case .maximum: 30
        }
    }

    var resolutionLabel: String {
        guard let maxLongEdge else { return "Originale" }
        return "Jusqu'à \(maxLongEdge)p"
    }

    var frameRateLabel: String {
        guard let maxFrameRate else { return "Originale" }
        return "Jusqu'à \(Int(maxFrameRate)) FPS"
    }
}

struct PhotoCompressionSettings: Codable, Equatable, Sendable {
    var level: CompressionLevel = .standard
    var format: ImageFormat = .heic
    var keepLivePhoto = true

    var maxPixelSize: Int {
        switch level {
        case .soft, .standard: 3840
        case .strong: 2560
        case .maximum: 1080
        }
    }

    var resolutionLabel: String { "Jusqu'à \(maxPixelSize)px" }
}