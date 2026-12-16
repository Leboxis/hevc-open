import Foundation

enum MediaSortOrder: String, CaseIterable, Identifiable, Sendable {
    case newest
    case oldest
    case random
    case largest
    case lastModified
    case biggestSavings

    var id: String { rawValue }

    var label: String {
        switch self {
        case .newest: "Plus récents d'abord"
        case .oldest: "Plus anciens d'abord"
        case .random: "Aléatoire"
        case .largest: "Plus gros d'abord"
        case .lastModified: "Dernière modification"
        case .biggestSavings: "Plus d'économies"
        }
    }

    private static func shuffleKey(_ identifier: String, seed: Int) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in identifier.utf8 {
            hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
        return hash ^ UInt64(bitPattern: Int64(seed))
    }

    var icon: String {
        switch self {
        case .newest: "arrow.down"
        case .oldest: "arrow.up"
        case .random: "shuffle"
        case .largest: "arrow.up.left.and.arrow.down.right"
        case .lastModified: "clock.arrow.circlepath"
        case .biggestSavings: "arrow.down.circle"
        }
    }

    func sorted(
        _ items: [MediaItem],
        preset: CompressionPreset,
        videoQuality: Double? = nil,
        imageQuality: Double? = nil,
        seed: Int = 0
    ) -> [MediaItem] {
        switch self {
        case .newest:
            return items.sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
        case .oldest:
            return items.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
        case .random:
            return items.sorted {
                Self.shuffleKey($0.id, seed: seed) < Self.shuffleKey($1.id, seed: seed)
            }
        case .largest:
            return items.sorted { $0.byteCount > $1.byteCount }
        case .lastModified:
            return items.sorted {
                let left = $0.modificationDate ?? $0.creationDate ?? .distantPast
                let right = $1.modificationDate ?? $1.creationDate ?? .distantPast
                return left > right
            }
        case .biggestSavings:
            return items.sorted {
                $0.estimatedSavings(
                    using: preset,
                    videoQuality: videoQuality,
                    imageQuality: imageQuality
                ).savingsBytes > $1.estimatedSavings(
                    using: preset,
                    videoQuality: videoQuality,
                    imageQuality: imageQuality
                ).savingsBytes
            }
        }
    }
}

enum MediaTab: String, CaseIterable, Identifiable, Sendable {
    case videos
    case photos

    var id: String { rawValue }

    var title: String {
        switch self {
        case .videos: "Vidéos"
        case .photos: "Photos"
        }
    }

    var icon: String {
        switch self {
        case .videos: "video.fill"
        case .photos: "photo.fill"
        }
    }

    func matches(_ item: MediaItem) -> Bool {
        switch self {
        case .videos: item.isVideo
        case .photos: !item.isVideo
        }
    }
}