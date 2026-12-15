import Foundation

enum MediaSortOrder: String, CaseIterable, Identifiable, Sendable {
    case newest
    case oldest
    case largest
    case biggestSavings

    var id: String { rawValue }

    var label: String {
        switch self {
        case .newest: "Newest first"
        case .oldest: "Oldest first"
        case .largest: "Largest first"
        case .biggestSavings: "Biggest savings"
        }
    }

    var icon: String {
        switch self {
        case .newest: "arrow.down"
        case .oldest: "arrow.up"
        case .largest: "arrow.up.left.and.arrow.down.right"
        case .biggestSavings: "arrow.down.circle"
        }
    }

    func sorted(
        _ items: [MediaItem],
        preset: CompressionPreset,
        videoQuality: Double? = nil,
        imageQuality: Double? = nil
    ) -> [MediaItem] {
        switch self {
        case .newest:
            return items.sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
        case .oldest:
            return items.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
        case .largest:
            return items.sorted { $0.byteCount > $1.byteCount }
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

enum MediaFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case videos
    case photos
    case favorites
    case hdr

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "All media"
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
