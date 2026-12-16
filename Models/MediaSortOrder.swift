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
        case .newest: "Newest first"
        case .oldest: "Oldest first"
        case .random: "Random"
        case .largest: "Largest first"
        case .lastModified: "Last modified"
        case .biggestSavings: "Biggest savings"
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
        case .videos: "Videos"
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

enum MediaFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case videos
    case photos
    case favorites
    case hdr

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "All"
        case .videos: "Videos"
        case .photos: "Photos"
        case .favorites: "Favorites"
        case .hdr: "HDR"
        }
    }

    var icon: String {
        switch self {
        case .all: "square.grid.2x2"
        case .videos: "video"
        case .photos: "photo"
        case .favorites: "heart"
        case .hdr: "sparkles"
        }
    }

    static func filters(for tab: MediaTab) -> [MediaFilter] {
        switch tab {
        case .videos: [.all, .favorites, .hdr]
        case .photos: [.all, .favorites]
        }
    }

    func matches(_ item: MediaItem) -> Bool {
        switch self {
        case .all: true
        case .videos: item.isVideo
        case .photos: !item.isVideo
        case .favorites: item.isFavorite
        case .hdr: item.hdrFormat != nil
        }
    }
}
