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

    func fetchItems(progress: (@Sendable (Int, Int) -> Void)? = nil) async -> [MediaItem] {
        guard authorizationStatus().canReadLibrary else { return [] }

        let identifiers = Self.assetIdentifiers()
        Self.logger.debug("Found \(identifiers.count, privacy: .public) assets")
        let items = await Self.resolve(identifiers, progress: progress)
        Self.logger.debug("Resolved \(items.count, privacy: .public) library items")

        return items.sorted { lhs, rhs in
            (lhs.creationDate ?? .distantPast) > (rhs.creationDate ?? .distantPast)
        }
    }

    func fetchItem(identifier: String) async -> MediaItem? {
        await Self.mediaItem(for: identifier)
    }

    private static func assetIdentifiers() -> [String] {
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
        var identifiers: [String] = []
        identifiers.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            identifiers.append(asset.localIdentifier)
        }
        return identifiers
    }

    private static func resolve(
        _ identifiers: [String],
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) async -> [MediaItem] {
        guard !identifiers.isEmpty else { return [] }

        var items: [MediaItem] = []
        items.reserveCapacity(identifiers.count)
        var processed = 0

        await withTaskGroup(of: MediaItem?.self) { group in
            var nextIndex = 0
            let workerCount = min(6, identifiers.count)

            for _ in 0..<workerCount {
                let identifier = identifiers[nextIndex]
                nextIndex += 1
                group.addTask { await mediaItem(for: identifier) }
            }

            for await item in group {
                processed += 1
                if let item {
                    items.append(item)
                }
                progress?(processed, identifiers.count)
                if nextIndex < identifiers.count {
                    let identifier = identifiers[nextIndex]
                    nextIndex += 1
                    group.addTask { await mediaItem(for: identifier) }
                }
            }
        }

        return items
    }

    private static func mediaItem(for identifier: String) async -> MediaItem? {
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        guard let asset = fetchResult.firstObject else { return nil }

        let kind: MediaKind = asset.mediaType == .video ? .video : .photo
        let resource = originalResource(for: asset)
        let seconds = asset.duration

        let creationDate = asset.creationDate
        let assetWidth = asset.pixelWidth
        let assetHeight = asset.pixelHeight
        let isFavorite = asset.isFavorite
        let inCloud = isInCloud(asset)
        let coordinate = asset.location.map {
            GeoCoordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
        }
        let uniformTypeIdentifier = resource?.uniformTypeIdentifier ?? fallbackTypeIdentifier(for: kind)
        let originalFilename = resource?.originalFilename
        let byteCount = fileSize(of: resource)

        let video = kind == .video && !inCloud ? await videoDescriptor(for: identifier) : nil

        return MediaItem(
            id: identifier,
            kind: kind,
            creationDate: creationDate,
            pixelWidth: video?.width ?? assetWidth,
            pixelHeight: video?.height ?? assetHeight,
            duration: kind == .video && seconds.isFinite ? max(seconds, 0) : 0,
            byteCount: byteCount,
            uniformTypeIdentifier: uniformTypeIdentifier,
            isFavorite: isFavorite,
            isInCloud: inCloud,
            codec: video?.codec,
            frameRate: video?.frameRate ?? 0,
            hdrFormat: video?.hdrFormat,
            hasAudio: video?.hasAudio ?? false,
            coordinate: coordinate,
            originalFilename: originalFilename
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
        await withTimeout(seconds: 4) {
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
                try? await Task.sleep(for: .milliseconds(2_500))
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
