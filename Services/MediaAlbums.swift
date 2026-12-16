import Foundation
import Photos

enum AlbumFailure: LocalizedError {
    case albumNotFound
    case creationFailed
    case emptySelection

    var errorDescription: String? {
        switch self {
        case .albumNotFound: "Cet album n'existe plus dans votre photothèque."
        case .creationFailed: "L'album n'a pas pu être créé."
        case .emptySelection: "Aucun média à ajouter."
        }
    }
}

struct MediaAlbum: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let count: Int
}

extension PhotoLibraryService {
    func albums() async -> [MediaAlbum] {
        await Task.detached(priority: .userInitiated) {
            let collections = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
            var found: [MediaAlbum] = []
            collections.enumerateObjects { collection, _, _ in
                let assets = PHAsset.fetchAssets(in: collection, options: nil)
                guard assets.count > 0, let title = collection.localizedTitle else { return }
                found.append(
                    MediaAlbum(id: collection.localIdentifier, title: title, count: assets.count)
                )
            }
            return found.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }.value
    }

    func identifiers(inAlbum albumIdentifier: String) async -> Set<String> {
        await Task.detached(priority: .userInitiated) {
            let collections = PHAssetCollection.fetchAssetCollections(
                withLocalIdentifiers: [albumIdentifier],
                options: nil
            )
            guard let collection = collections.firstObject else { return Set<String>() }
            let assets = PHAsset.fetchAssets(in: collection, options: nil)
            var identifiers = Set<String>()
            assets.enumerateObjects { asset, _, _ in
                identifiers.insert(asset.localIdentifier)
            }
            return identifiers
        }.value
    }
}

extension PhotoLibraryService {
    func addAssets(_ identifiers: [String], toAlbum albumIdentifier: String) async throws {
        guard !identifiers.isEmpty else { throw AlbumFailure.emptySelection }

        let collection = PHAssetCollection.fetchAssetCollections(
            withLocalIdentifiers: [albumIdentifier],
            options: nil
        ).firstObject
        guard let collection else { throw AlbumFailure.albumNotFound }

        try await PHPhotoLibrary.shared().performChanges {
            let fetched = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
            var assets: [PHAsset] = []
            fetched.enumerateObjects { asset, _, _ in assets.append(asset) }
            guard !assets.isEmpty, let request = PHAssetCollectionChangeRequest(for: collection) else {
                return
            }
            request.addAssets(assets as NSArray)
        }
    }

    @discardableResult
    func createAlbum(named title: String, assets identifiers: [String]) async throws -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AlbumFailure.creationFailed }

        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: trimmed)
        }

        let collections = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        let box = LockedBox<PHAssetCollection>()
        collections.enumerateObjects { collection, _, stop in
            guard collection.localizedTitle == trimmed else { return }
            box.value = collection
            stop.pointee = true
        }

        guard let created = box.value else { throw AlbumFailure.creationFailed }
        try await addAssets(identifiers, toAlbum: created.localIdentifier)
        return created.localIdentifier
    }
}
