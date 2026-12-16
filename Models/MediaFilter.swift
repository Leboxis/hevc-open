import Foundation

enum MediaTypeFilter: String, CaseIterable, Identifiable, Codable, Sendable {
    case all
    case photos
    case videos

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "Tous les médias"
        case .photos: "Photos"
        case .videos: "Vidéos"
        }
    }

    var shortLabel: String {
        switch self {
        case .all: "Tout"
        case .photos: "Photos"
        case .videos: "Vidéos"
        }
    }

    var icon: String {
        switch self {
        case .all: "square.grid.2x2"
        case .photos: "photo"
        case .videos: "video"
        }
    }
}

enum MediaDateWindow: String, CaseIterable, Identifiable, Codable, Sendable {
    case any
    case week
    case month
    case year

    var id: String { rawValue }

    var label: String {
        switch self {
        case .any: "Toutes les dates"
        case .week: "7 derniers jours"
        case .month: "30 derniers jours"
        case .year: "L'année dernière"
        }
    }

    var startDate: Date? {
        let component: Calendar.Component = self == .year ? .year : .day
        let value = switch self {
        case .any: 0
        case .week: -7
        case .month: -30
        case .year: -1
        }
        guard value != 0 else { return nil }
        return Calendar.current.date(byAdding: component, value: value, to: .now)
    }
}

enum MediaCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case any
    case livePhoto
    case screenshot
    case panorama

    var id: String { rawValue }

    var label: String {
        switch self {
        case .any: "Toutes les catégories"
        case .livePhoto: "Live Photos"
        case .screenshot: "Captures d'écran"
        case .panorama: "Panoramas"
        }
    }

    var icon: String {
        switch self {
        case .any: "square.stack"
        case .livePhoto: "livephoto"
        case .screenshot: "camera.viewfinder"
        case .panorama: "pano"
        }
    }
}

enum MediaExclusion: String, CaseIterable, Identifiable, Codable, Sendable {
    case none
    case favorites
    case inCloud

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "Rien"
        case .favorites: "Favoris"
        case .inCloud: "iCloud uniquement"
        }
    }
}

struct MediaFilter: Equatable, Codable, Sendable {
    var type: MediaTypeFilter = .all
    var dateWindow: MediaDateWindow = .any
    var category: MediaCategory = .any
    var exclusion: MediaExclusion = .none
    var albumID: String?

    var isActive: Bool {
        type != .all
            || dateWindow != .any
            || category != .any
            || exclusion != .none
            || albumID != nil
    }

    func matches(_ item: MediaItem, albumIdentifiers: Set<String>?) -> Bool {
        switch type {
        case .all: break
        case .photos: if item.isVideo { return false }
        case .videos: if !item.isVideo { return false }
        }

        if let albumIdentifiers, !albumIdentifiers.contains(item.id) {
            return false
        }

        if let start = dateWindow.startDate {
            guard let date = item.creationDate ?? item.modificationDate, date >= start else {
                return false
            }
        }

        switch category {
        case .any: break
        case .livePhoto: if !item.isLivePhoto { return false }
        case .screenshot: if !item.isScreenshot { return false }
        case .panorama: if !item.isPanorama { return false }
        }

        switch exclusion {
        case .none: break
        case .favorites: if item.isFavorite { return false }
        case .inCloud: if item.isInCloud { return false }
        }

        return true
    }
}