import Foundation
import Photos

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
