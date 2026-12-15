import AVFoundation
import Foundation
import ImageIO

struct CompressionVerifier: Sendable {
    static func verifyVideo(
        at url: URL,
        sourceBytes: Int64,
        expectsAudio: Bool = false
    ) async throws -> Int64 {
        let size = try fileSize(at: url)
        guard size > 0 else { throw CompressionFailure.outputMissing }
        guard size < sourceBytes else { throw CompressionFailure.outputNotSmaller }

        let asset = AVURLAsset(url: url)
        let isPlayable = (try? await asset.load(.isPlayable)) ?? false
        guard isPlayable else { throw CompressionFailure.outputUnreadable }

        let videoTracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
        guard !videoTracks.isEmpty else { throw CompressionFailure.outputUnreadable }

        if expectsAudio {
            let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
            guard !audioTracks.isEmpty else {
                throw CompressionFailure.encodingFailed("The audio track was lost during encoding.")
            }
        }

        let duration = (try? await asset.load(.duration))?.seconds ?? 0
        guard duration.isFinite, duration > 0 else { throw CompressionFailure.outputUnreadable }

        return size
    }

    static func verifyPhoto(at url: URL, sourceBytes: Int64) throws -> Int64 {
        let size = try fileSize(at: url)
        guard size > 0 else { throw CompressionFailure.outputMissing }
        guard size < sourceBytes else { throw CompressionFailure.outputNotSmaller }

        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw CompressionFailure.outputUnreadable
        }

        return size
    }

    private static func fileSize(at url: URL) throws -> Int64 {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes[.size] as? NSNumber)?.int64Value ?? 0
    }
}
