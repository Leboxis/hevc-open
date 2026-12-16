import Foundation

enum MediaSortOrder: String, CaseIterable, Identifiable, Sendable {
    case newest
    case oldest
    case largest
    case biggestSavings

    var id: String { rawValue }

    var label: String {
        switch self {
        case .newest: L10n.text("Newest first")
        case .oldest: L10n.text("Oldest first")
        case .largest: L10n.text("Largest first")
        case .biggestSavings: L10n.text("Biggest savings")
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

enum MediaTab: String, CaseIterable, Identifiable, Sendable {
    case videos
    case photos

    var id: String { rawValue }

    var title: String {
        switch self {
        case .videos: L10n.text("Videos")
        case .photos: L10n.text("Photos")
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
        case .all: L10n.text("All")
        case .videos: L10n.text("Videos")
        case .photos: L10n.text("Photos")
        case .favorites: L10n.text("Favorites")
        case .hdr: L10n.text("HDR")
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
