import AVFoundation
import CoreLocation
import CoreMedia
import Foundation
import os
import Photos
import UniformTypeIdentifiers

struct PhotoLibraryService: Sendable {
    private static let logger = Logger(
        subsystem: "com.leboxis.hevcutopen",
        category: "PhotoLibrary"
    )

    func authorizationStatus() -> PhotoAuthorization {
        PhotoAuthorization(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    func requestAuthorization() async -> PhotoAuthorization {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return PhotoAuthorization(status)
    }

    private static var cacheURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("library-items-v3.json")
    }

    func loadCachedItems() -> [MediaItem] {
        guard let url = Self.cacheURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([MediaItem].self, from: data) else {
            return []
        }
        return decoded
    }

    func saveCachedItems(_ items: [MediaItem]) {
        guard let url = Self.cacheURL else { return }
        let snapshot = items
        Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    func fetchItems(
        cachedByID: [String: MediaItem] = [:],
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) async -> [MediaItem] {
        guard authorizationStatus().canReadLibrary else { return [] }

        return await Task.detached(priority: .userInitiated) {
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            options.predicate = NSPredicate(
                format: "mediaType == %d || mediaType == %d",
                PHAssetMediaType.image.rawValue,
                PHAssetMediaType.video.rawValue
            )
            options.includeHiddenAssets = false
            options.includeAllBurstAssets = false

            let result = PHAsset.fetchAssets(with: options)
            let total = result.count
            Self.logger.debug("Found \(total, privacy: .public) assets")

            var items: [MediaItem] = []
            items.reserveCapacity(total)

            let reportStep = max(1, total / 50)
            result.enumerateObjects { asset, index, _ in
                let identifier = asset.localIdentifier
                if let cached = cachedByID[identifier],
                   cached.modificationDate == asset.modificationDate {
                    if cached.isFavorite != asset.isFavorite {
                        items.append(cached.settingFavorite(asset.isFavorite))
                    } else {
                        items.append(cached)
                    }
                } else {
                    items.append(Self.fastMediaItem(from: asset))
                }

                let processed = index + 1
                if processed == total || processed % reportStep == 0 {
                    progress?(processed, total)
                }
            }

            Self.logger.debug("Resolved \(items.count, privacy: .public) library items")
            return items
        }.value
    }

    func enrichVideoMetadata(
        for items: [MediaItem],
        onBatch: @escaping @Sendable ([MediaItem]) -> Void
    ) async {
        let targets = items.filter { $0.isVideo && !$0.isInCloud && $0.codec == nil }
        guard !targets.isEmpty else { return }

        await withTaskGroup(of: MediaItem?.self) { group in
            var nextIndex = 0
            let workerCount = min(8, targets.count)

            for _ in 0..<workerCount {
                let item = targets[nextIndex]
                nextIndex += 1
                group.addTask {
                    guard !Task.isCancelled,
                          let descriptor = await Self.videoDescriptor(for: item.id) else {
                        return nil
                    }
                    return item.mergingVideoMetadata(
                        codec: descriptor.codec,
                        width: descriptor.width,
                        height: descriptor.height,
                        frameRate: descriptor.frameRate,
                        hdrFormat: descriptor.hdrFormat,
                        hasAudio: descriptor.hasAudio
                    )
                }
            }

            var batch: [MediaItem] = []
            for await updated in group {
                if let updated {
                    batch.append(updated)
                    if batch.count >= 12 {
                        onBatch(batch)
                        batch.removeAll(keepingCapacity: true)
                    }
                }
                if !Task.isCancelled, nextIndex < targets.count {
                    let item = targets[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        guard !Task.isCancelled,
                              let descriptor = await Self.videoDescriptor(for: item.id) else {
                            return nil
                        }
                        return item.mergingVideoMetadata(
                            codec: descriptor.codec,
                            width: descriptor.width,
                            height: descriptor.height,
                            frameRate: descriptor.frameRate,
                            hdrFormat: descriptor.hdrFormat,
                            hasAudio: descriptor.hasAudio
                        )
                    }
                }
            }

            if !batch.isEmpty {
                onBatch(batch)
            }
        }
    }

    func fetchItem(identifier: String) async -> MediaItem? {
        await Self.mediaItem(for: identifier)
    }

    private static func fastMediaItem(from asset: PHAsset) -> MediaItem {
        let kind: MediaKind = asset.mediaType == .video ? .video : .photo
        let resource = originalResource(for: asset)
        let seconds = asset.duration
        let coordinate = asset.location.map {
            GeoCoordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
        }

        return MediaItem(
            id: asset.localIdentifier,
            kind: kind,
            creationDate: asset.creationDate,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight,
            duration: kind == .video && seconds.isFinite ? max(seconds, 0) : 0,
            byteCount: fileSize(of: resource),
            uniformTypeIdentifier: resource?.uniformTypeIdentifier ?? fallbackTypeIdentifier(for: kind),
            isFavorite: asset.isFavorite,
            isInCloud: isInCloud(asset),
            codec: nil,
            frameRate: 0,
            hdrFormat: nil,
            hasAudio: false,
            coordinate: coordinate,
            originalFilename: resource?.originalFilename,
            modificationDate: asset.modificationDate,
            isLivePhoto: asset.mediaSubtypes.contains(.photoLive),
            isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
            isPanorama: asset.mediaSubtypes.contains(.photoPanorama)
        )
    }

    private static func mediaItem(for identifier: String) async -> MediaItem? {
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        guard let asset = fetchResult.firstObject else { return nil }

        let base = fastMediaItem(from: asset)
        guard base.isVideo, !base.isInCloud,
              let video = await videoDescriptor(for: identifier) else {
            return base
        }

        return base.mergingVideoMetadata(
            codec: video.codec,
            width: video.width,
            height: video.height,
            frameRate: video.frameRate,
            hdrFormat: video.hdrFormat,
            hasAudio: video.hasAudio
        )
    }

    private static func originalResource(for asset: PHAsset) -> PHAssetResource? {
        let resources = PHAssetResource.assetResources(for: asset)
        let preferredTypes: [PHAssetResourceType] = switch asset.mediaType {
        case .video: [.fullSizeVideo, .video]
        case .image: [.fullSizePhoto, .photo]
        default: []
        }
        return resources.first { preferredTypes.contains($0.type) } ?? resources.first
    }

    private static func fileSize(of resource: PHAssetResource?) -> Int64 {
        guard let resource else { return 0 }
        // PHAssetResource has no public byte-count API; `fileSize` is its documented private key.
        guard resource.responds(to: NSSelectorFromString("fileSize")),
              let value = resource.value(forKey: "fileSize") as? NSNumber else {
            return 0
        }
        return value.int64Value
    }

    private static func isInCloud(_ asset: PHAsset) -> Bool {
        guard asset.responds(to: NSSelectorFromString("isCloud")),
              let value = asset.value(forKey: "isCloud") as? NSNumber else {
            return false
        }
        return value.boolValue
    }

    private static func fallbackTypeIdentifier(for kind: MediaKind) -> String {
        kind == .video ? UTType.quickTimeMovie.identifier : UTType.jpeg.identifier
    }

    private static func videoDescriptor(for identifier: String) async -> VideoDescriptor? {
        await withTimeout(seconds: 12) {
            await loadVideoDescriptor(for: identifier)
        }
    }

    private static func loadVideoDescriptor(for identifier: String) async -> VideoDescriptor? {
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        guard let asset = fetchResult.firstObject,
              let avAsset = await requestAVAsset(for: asset) else {
            return nil
        }

        do {
            let tracks = try await avAsset.loadTracks(withMediaType: .video)
            guard let track = tracks.first else { return nil }

            let naturalSize = try await track.load(.naturalSize)
            let transform = try await track.load(.preferredTransform)
            let nominalFrameRate = try await track.load(.nominalFrameRate)
            let descriptions = try await track.load(.formatDescriptions)
            let audioTracks = try await avAsset.loadTracks(withMediaType: .audio)

            let orientedSize = naturalSize.applying(transform)
            let subtype = descriptions.first.map { CMFormatDescriptionGetMediaSubType($0) }

            return VideoDescriptor(
                codec: subtype.map { VideoCodec(fourCC: fourCCString($0)) },
                width: Int(abs(orientedSize.width).rounded()),
                height: Int(abs(orientedSize.height).rounded()),
                frameRate: Double(nominalFrameRate),
                hdrFormat: hdrFormat(for: descriptions, subtype: subtype),
                hasAudio: !audioTracks.isEmpty
            )
        } catch {
            logger.error("Video metadata failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private static func requestAVAsset(for asset: PHAsset) async -> AVAsset? {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .automatic

        let gate = ResumeGate()
        let box: AVAssetBox? = await withCheckedContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
                guard gate.claim() else { return }
                continuation.resume(returning: avAsset.map { AVAssetBox(asset: $0) })
            }

            Task {
                try? await Task.sleep(for: .milliseconds(15_000))
                if gate.claim() {
                    continuation.resume(returning: nil)
                }
            }
        }
        return box?.asset
    }

    private static func withTimeout<T: Sendable>(
        seconds: Double,
        operation: @escaping @Sendable () async -> T?
    ) async -> T? {
        let gate = ResumeGate()
        return await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
            Task {
                let value = await operation()
                if gate.claim() {
                    continuation.resume(returning: value)
                }
            }

            Task {
                try? await Task.sleep(for: .milliseconds(Int(seconds * 1_000)))
                if gate.claim() {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private static func hdrFormat(
        for descriptions: [CMFormatDescription],
        subtype: FourCharCode?
    ) -> HDRFormat? {
        if let subtype {
            let code = fourCCString(subtype)
            if code == "dvh1" || code == "dvhe" {
                return .dolbyVision
            }
        }

        for description in descriptions {
            guard let extensions = CMFormatDescriptionGetExtensions(description) as? [String: Any] else {
                continue
            }

            let transfer = extensions[kCMFormatDescriptionExtension_TransferFunction as String] as? String
            if transfer == (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String) {
                return .hlg
            }
            if transfer == (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String) {
                return .hdr10
            }

            let primaries = extensions[kCMFormatDescriptionExtension_ColorPrimaries as String] as? String
            let bits = (extensions[kCMFormatDescriptionExtension_BitsPerComponent as String] as? NSNumber)?.intValue ?? 8
            if bits > 8, primaries == (kCMFormatDescriptionColorPrimaries_ITU_R_2020 as String) {
                return .hdr10
            }
        }

        return nil
    }

    private static func fourCCString(_ value: FourCharCode) -> String {
        let bytes: [UInt8] = [
            UInt8((value >> 24) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8(value & 0xFF)
        ]
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }
}

extension PhotoAuthorization {
    init(_ status: PHAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .denied: self = .denied
        case .restricted: self = .restricted
        case .limited: self = .limited
        case .authorized: self = .authorized
        @unknown default: self = .denied
        }
    }
}

private struct VideoDescriptor: Sendable {
    let codec: VideoCodec?
    let width: Int
    let height: Int
    let frameRate: Double
    let hdrFormat: HDRFormat?
    let hasAudio: Bool
}

// AVAsset is immutable for our read-only metadata pass; PhotoKit hands it over once.
private struct AVAssetBox: @unchecked Sendable {
    let asset: AVAsset
}
