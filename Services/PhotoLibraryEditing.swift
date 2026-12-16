import AVFoundation
import CoreLocation
import Foundation
import Photos
import UniformTypeIdentifiers

struct ImageSourceData: Sendable {
    let data: Data
    let uniformTypeIdentifier: String
}

struct VideoSource: Sendable {
    let url: URL
    let isTemporary: Bool
}

extension PhotoLibraryService {
    func imageData(for identifier: String) async -> ImageSourceData? {
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        guard let asset = fetchResult.firstObject else { return nil }

        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .none
        options.version = .current

        let gate = ResumeGate()
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, uti, _, _ in
                guard gate.claim() else { return }
                guard let data, let uti else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: ImageSourceData(data: data, uniformTypeIdentifier: uti))
            }

            Task {
                try? await Task.sleep(for: .milliseconds(30_000))
                if gate.claim() {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    func videoSource(for identifier: String) async -> VideoSource? {
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        guard let asset = fetchResult.firstObject else { return nil }

        let requestOptions = PHVideoRequestOptions()
        requestOptions.isNetworkAccessAllowed = false
        requestOptions.deliveryMode = .automatic

        let gate = ResumeGate()
        let directURL: URL? = await withCheckedContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: requestOptions) { avAsset, _, _ in
                guard gate.claim() else { return }
                continuation.resume(returning: (avAsset as? AVURLAsset)?.url)
            }

            Task {
                try? await Task.sleep(for: .milliseconds(20_000))
                if gate.claim() {
                    continuation.resume(returning: nil)
                }
            }
        }

        if let directURL, FileManager.default.fileExists(atPath: directURL.path) {
            return VideoSource(url: directURL, isTemporary: false)
        }

        guard let resource = originalVideoResource(for: asset) else { return nil }
        let fileExtension = UTType(resource.uniformTypeIdentifier)?.preferredFilenameExtension ?? "mov"
        let temporaryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("hevc-source-\(UUID().uuidString)")
            .appendingPathExtension(fileExtension)

        do {
            try await writeResource(resource, to: temporaryURL)
            return VideoSource(url: temporaryURL, isTemporary: true)
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            return nil
        }
    }

    func saveVideo(
        at url: URL,
        creationDate: Date?,
        coordinate: GeoCoordinate?,
        isFavorite: Bool,
        sourceAssetIdentifier: String? = nil,
        originalFilename: String? = nil
    ) async throws -> String {
        try await saveResource(
            at: url,
            type: .video,
            creationDate: creationDate,
            coordinate: coordinate,
            isFavorite: isFavorite,
            sourceAssetIdentifier: sourceAssetIdentifier,
            originalFilename: originalFilename
        )
    }

    func savePhoto(
        at url: URL,
        creationDate: Date?,
        coordinate: GeoCoordinate?,
        isFavorite: Bool,
        sourceAssetIdentifier: String? = nil,
        originalFilename: String? = nil,
        pairedVideoURL: URL? = nil
    ) async throws -> String {
        try await saveResource(
            at: url,
            type: .photo,
            creationDate: creationDate,
            coordinate: coordinate,
            isFavorite: isFavorite,
            sourceAssetIdentifier: sourceAssetIdentifier,
            originalFilename: originalFilename,
            pairedVideoURL: pairedVideoURL
        )
    }

    func deleteAssets(identifiers: [String]) async throws {
        guard !identifiers.isEmpty else { return }
        try await PHPhotoLibrary.shared().performChanges {
            let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
            var assets: [PHAsset] = []
            fetchResult.enumerateObjects { asset, _, _ in assets.append(asset) }
            guard !assets.isEmpty else { return }
            PHAssetChangeRequest.deleteAssets(assets as NSArray)
        }
    }

    func setFavorite(identifiers: [String], isFavorite: Bool) async throws {
        guard !identifiers.isEmpty else { return }
        try await PHPhotoLibrary.shared().performChanges {
            let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
            fetchResult.enumerateObjects { asset, _, _ in
                let request = PHAssetChangeRequest(for: asset)
                request.isFavorite = isFavorite
            }
        }
    }

    private func saveResource(
        at url: URL,
        type: PHAssetResourceType,
        creationDate: Date?,
        coordinate: GeoCoordinate?,
        isFavorite: Bool,
        sourceAssetIdentifier: String? = nil,
        originalFilename: String? = nil,
        pairedVideoURL: URL? = nil
    ) async throws -> String {
        let identifierBox = LockedBox<String>()

        try await PHPhotoLibrary.shared().performChanges {
            let sourceAsset: PHAsset? = sourceAssetIdentifier.flatMap {
                PHAsset.fetchAssets(withLocalIdentifiers: [$0], options: nil).firstObject
            }

            let request = PHAssetCreationRequest.forAsset()
            request.creationDate = sourceAsset?.creationDate ?? creationDate
            if let sourceLocation = sourceAsset?.location {
                request.location = sourceLocation
            } else if let coordinate {
                request.location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            }
            request.isFavorite = sourceAsset?.isFavorite ?? isFavorite

            let options = PHAssetResourceCreationOptions()
            options.shouldMoveFile = true
            if let originalFilename, !originalFilename.isEmpty {
                let targetExtension = url.pathExtension
                if !targetExtension.isEmpty {
                    let base = (originalFilename as NSString).deletingPathExtension
                    options.originalFilename = base.isEmpty ? originalFilename : "\(base).\(targetExtension)"
                } else {
                    options.originalFilename = originalFilename
                }
            }
            request.addResource(with: type, fileURL: url, options: options)
            if let pairedVideoURL, FileManager.default.fileExists(atPath: pairedVideoURL.path) {
                let motionOptions = PHAssetResourceCreationOptions()
                motionOptions.shouldMoveFile = true
                request.addResource(with: .pairedVideo, fileURL: pairedVideoURL, options: motionOptions)
            }
            identifierBox.value = request.placeholderForCreatedAsset?.localIdentifier
        }

        guard let identifier = identifierBox.value else {
            throw CompressionFailure.outputMissing
        }
        return identifier
    }

    private func writeResource(_ resource: PHAssetResource, to url: URL) async throws {
        let gate = ResumeGate()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHAssetResourceManager.default().writeData(for: resource, toFile: url, options: nil) { error in
                guard gate.claim() else { return }
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }

            Task {
                try? await Task.sleep(for: .milliseconds(180_000))
                if gate.claim() {
                    continuation.resume(throwing: CompressionFailure.sourceUnreadable)
                }
            }
        }
    }

    func livePhotoMotionSource(for identifier: String) async -> VideoSource? {
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        guard let asset = fetchResult.firstObject else { return nil }
        let resources = PHAssetResource.assetResources(for: asset)
        guard let motion = resources.first(where: { $0.type == .pairedVideo }) else { return nil }

        let fileExtension = UTType(motion.uniformTypeIdentifier)?.preferredFilenameExtension ?? "mov"
        let temporaryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("hevc-live-\(UUID().uuidString)")
            .appendingPathExtension(fileExtension)

        do {
            try await writeResource(motion, to: temporaryURL)
            return VideoSource(url: temporaryURL, isTemporary: true)
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            return nil
        }
    }

    private func originalVideoResource(for asset: PHAsset) -> PHAssetResource? {
        let resources = PHAssetResource.assetResources(for: asset)
        return resources.first { $0.type == .fullSizeVideo || $0.type == .video } ?? resources.first
    }
}
