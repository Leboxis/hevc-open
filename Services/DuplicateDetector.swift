import CryptoKit
import Foundation
import Photos
import UIKit
import Vision

struct DuplicateDetector: Sendable {
    let library: PhotoLibraryService

    func findDuplicates(
        in items: [MediaItem],
        progress: @escaping @Sendable (Double) -> Void
    ) async -> [DuplicateGroup] {
        guard items.count > 1 else { return [] }

        var unionFind = UnionFind(ids: items.map(\.id))
        var exactIdentifiers: Set<String> = []

        let buckets = Dictionary(
            grouping: items.filter { $0.byteCount > 0 },
            by: { ExactKey(kind: $0.kind, byteCount: $0.byteCount) }
        )

        let exactCandidates = buckets.values.filter { $0.count > 1 }.flatMap { $0 }
        if !exactCandidates.isEmpty {
            let hashes = await hashes(for: exactCandidates) { fraction in
                progress(min(max(fraction * 0.35, 0), 0.35))
            }
            let byHash = Dictionary(grouping: hashes, by: \.hash)
            for group in byHash.values where group.count > 1 {
                let identifiers = group.map(\.id)
                for identifier in identifiers.dropFirst() {
                    unionFind.union(identifiers[0], identifier)
                }
                exactIdentifiers.formUnion(identifiers)
            }
        } else {
            progress(0.35)
        }

        let similarCandidates = Array(
            items
                .sorted { $0.byteCount > $1.byteCount }
                .prefix(300)
        )

        let pairs = await similarPairs(in: similarCandidates) { fraction in
            progress(min(max(0.35 + fraction * 0.65, 0), 1))
        }
        for pair in pairs {
            unionFind.union(pair.0, pair.1)
        }

        var components: [String: [String]] = [:]
        for item in items {
            components[unionFind.find(item.id), default: []].append(item.id)
        }
        let itemsByID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })

        var groups: [DuplicateGroup] = []
        for identifiers in components.values where identifiers.count > 1 {
            let groupItems = identifiers
                .compactMap { itemsByID[$0] }
                .sorted { $0.byteCount > $1.byteCount }
            guard groupItems.count > 1 else { continue }

            let potentialSavings = groupItems.dropFirst().reduce(Int64(0)) { $0 + $1.byteCount }
            let kind: DuplicateKind = groupItems.contains { exactIdentifiers.contains($0.id) }
                ? .exact
                : .similar

            groups.append(
                DuplicateGroup(kind: kind, items: groupItems, potentialSavingsBytes: potentialSavings)
            )
        }

        progress(1)
        return groups.sorted { $0.potentialSavingsBytes > $1.potentialSavingsBytes }
    }

    private func hashes(
        for items: [MediaItem],
        progress: @escaping @Sendable (Double) -> Void
    ) async -> [ItemHash] {
        var results: [ItemHash] = []
        for (index, item) in items.enumerated() {
            if Task.isCancelled { break }
            if let digest = await hash(for: item) {
                results.append(ItemHash(id: item.id, hash: digest))
            }
            progress(Double(index + 1) / Double(max(items.count, 1)))
        }
        return results
    }

    private func hash(for item: MediaItem) async -> Data? {
        switch item.kind {
        case .photo:
            guard let image = await library.imageData(for: item.id) else { return nil }
            return Data(SHA256.hash(data: image.data))

        case .video:
            guard let source = await library.videoSource(for: item.id) else { return nil }
            defer {
                if source.isTemporary {
                    try? FileManager.default.removeItem(at: source.url)
                }
            }
            guard let handle = try? FileHandle(forReadingFrom: source.url) else { return nil }
            defer { try? handle.close() }

            var hasher = SHA256()
            while let chunk = try? handle.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
                hasher.update(data: chunk)
                if Task.isCancelled { return nil }
            }
            return Data(hasher.finalize())
        }
    }

    private func similarPairs(
        in items: [MediaItem],
        progress: @escaping @Sendable (Double) -> Void
    ) async -> [(String, String)] {
        guard items.count > 1 else {
            progress(1)
            return []
        }

        let candidates = items

        return await Task.detached(priority: .utility) {
            var prints: [(item: MediaItem, observation: VNFeaturePrintObservation)] = []

            for (index, item) in candidates.enumerated() {
                if Task.isCancelled { break }
                if let box = await Self.thumbnail(for: item.id, size: CGSize(width: 256, height: 256)),
                   let cgImage = box.image.cgImage {
                    let request = VNGenerateImageFeaturePrintRequest()
                    request.imageCropAndScaleOption = .scaleFill
                    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                    if (try? handler.perform([request])) != nil,
                       let observation = request.results?.first as? VNFeaturePrintObservation {
                        prints.append((item, observation))
                    }
                }
                progress(Double(index + 1) / Double(candidates.count) * 0.85)
            }

            guard prints.count > 1 else { return [] }

            var pairs: [(String, String)] = []
            for leftIndex in 0..<(prints.count - 1) {
                for rightIndex in (leftIndex + 1)..<prints.count {
                    let left = prints[leftIndex]
                    let right = prints[rightIndex]

                    guard left.item.kind == right.item.kind,
                          Self.aspectRatiosMatch(left.item, right.item) else {
                        continue
                    }

                    var distance: Float = .greatestFiniteMagnitude
                    do {
                        try left.observation.computeDistance(&distance, to: right.observation)
                        if distance < 0.32 {
                            pairs.append((left.item.id, right.item.id))
                        }
                    } catch {
                        continue
                    }
                }
                progress(0.85 + 0.15 * Double(leftIndex + 1) / Double(prints.count))
            }
            return pairs
        }.value
    }

    private static func thumbnail(for identifier: String, size: CGSize) async -> ImageBox? {
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        guard let asset = fetchResult.firstObject else { return nil }

        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact

        let gate = ResumeGate()
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: size,
                contentMode: .aspectFill,
                options: options
            ) { image, _ in
                guard gate.claim() else { return }
                continuation.resume(returning: image.map(ImageBox.init))
            }

            Task {
                try? await Task.sleep(for: .milliseconds(3_000))
                if gate.claim() {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private static func aspectRatiosMatch(_ lhs: MediaItem, _ rhs: MediaItem) -> Bool {
        let left = Double(lhs.pixelWidth) / Double(max(lhs.pixelHeight, 1))
        let right = Double(rhs.pixelWidth) / Double(max(rhs.pixelHeight, 1))
        let larger = max(left, right)
        guard larger > 0 else { return true }
        return abs(left - right) / larger < 0.15
    }
}

private struct ExactKey: Hashable, Sendable {
    let kind: MediaKind
    let byteCount: Int64
}

private struct ItemHash: Sendable {
    let id: String
    let hash: Data
}

private struct UnionFind {
    private var parent: [String: String] = [:]

    init(ids: [String]) {
        for id in ids {
            parent[id] = id
        }
    }

    mutating func find(_ identifier: String) -> String {
        var root = identifier
        while let parentID = parent[root], parentID != root {
            root = parentID
        }

        var current = identifier
        while let parentID = parent[current], parentID != root {
            parent[current] = root
            current = parentID
        }
        return root
    }

    mutating func union(_ lhs: String, _ rhs: String) {
        let leftRoot = find(lhs)
        let rightRoot = find(rhs)
        if leftRoot != rightRoot {
            parent[rightRoot] = leftRoot
        }
    }
}
