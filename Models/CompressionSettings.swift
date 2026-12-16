import Foundation

enum CompressionLevel: String, CaseIterable, Identifiable, Codable, Sendable {
    case soft
    case gentle
    case standard
    case strong
    case compact
    case maximum

    var id: String { rawValue }

    var title: String {
        switch self {
        case .soft: "Doux"
        case .gentle: "Confort"
        case .standard: "Standard"
        case .strong: "Élevé"
        case .compact: "Compact"
        case .maximum: "Max"
        }
    }

    var videoQualityLabel: String {
        switch self {
        case .soft: "Qualité maximale"
        case .gentle: "Très haute qualité"
        case .standard: "Rendu similaire"
        case .strong: "Un peu plus doux"
        case .compact: "Plus doux"
        case .maximum: "Beaucoup plus doux"
        }
    }

    var photoQualityLabel: String {
        switch self {
        case .soft: "Qualité maximale"
        case .gentle: "Très haute qualité"
        case .standard: "Rendu similaire"
        case .strong: "Un peu plus doux"
        case .compact: "Plus doux"
        case .maximum: "Un peu plus doux"
        }
    }

    var quality: Double {
        switch self {
        case .soft: 0.85
        case .gentle: 0.75
        case .standard: 0.65
        case .strong: 0.5
        case .compact: 0.45
        case .maximum: 0.4
        }
    }
}

enum FrameRatePreference: String, CaseIterable, Identifiable, Codable, Sendable {
    case automatic
    case fps60
    case fps30

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "Auto"
        case .fps60: "60"
        case .fps30: "30"
        }
    }

    var fps: Double? {
        switch self {
        case .automatic: nil
        case .fps60: 60
        case .fps30: 30
        }
    }
}

struct VideoCompressionSettings: Codable, Equatable, Sendable {
    var level: CompressionLevel = .standard
    var keepOriginalResolution = false
    var frameRatePreference: FrameRatePreference = .automatic

    private enum CodingKeys: String, CodingKey {
        case level
        case keepOriginalResolution
        case frameRatePreference
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        level = try container.decodeIfPresent(CompressionLevel.self, forKey: .level) ?? .standard
        keepOriginalResolution = try container.decodeIfPresent(Bool.self, forKey: .keepOriginalResolution) ?? false
        frameRatePreference = try container.decodeIfPresent(FrameRatePreference.self, forKey: .frameRatePreference) ?? .automatic
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(level, forKey: .level)
        try container.encode(keepOriginalResolution, forKey: .keepOriginalResolution)
        try container.encode(frameRatePreference, forKey: .frameRatePreference)
    }

    var maxLongEdge: Int? {
        guard !keepOriginalResolution else { return nil }
        switch level {
        case .maximum: return 720
        case .compact: return 900
        default: return 1080
        }
    }

    var levelFrameRate: Double? {
        switch level {
        case .soft, .gentle: nil
        case .standard, .strong: 60
        case .compact, .maximum: 30
        }
    }

    var maxFrameRate: Double? {
        frameRatePreference.fps ?? levelFrameRate
    }

    var resolutionLabel: String {
        guard let maxLongEdge else { return "Originale" }
        return "Jusqu'à \(maxLongEdge)p"
    }

    var frameRateLabel: String {
        switch frameRatePreference {
        case .automatic:
            guard let maxFrameRate else { return "Originale" }
            return "Jusqu'à \(Int(maxFrameRate)) FPS"
        case .fps60: return "60 FPS"
        case .fps30: return "30 FPS"
        }
    }
}

struct PhotoCompressionSettings: Codable, Equatable, Sendable {
    var level: CompressionLevel = .standard
    var format: ImageFormat = .heic
    var keepLivePhoto = true

    var maxPixelSize: Int {
        switch level {
        case .soft, .gentle, .standard: 3840
        case .strong: 2560
        case .compact: 1920
        case .maximum: 1080
        }
    }

    var resolutionLabel: String { "Jusqu'à \(maxPixelSize)px" }
}
