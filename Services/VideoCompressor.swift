import AudioToolbox
import AVFoundation
import CoreMedia
import CoreVideo
import Darwin
import Foundation
import os
import VideoToolbox

struct VideoCompressionResult: Sendable {
    let outputByteCount: Int64
    let duration: TimeInterval
}

struct VideoCompressor: Sendable {
    private static let logger = Logger(subsystem: "com.leboxis.hevcutopen", category: "VideoCompressor")
    private static let flushTimeout: DispatchTimeInterval = .seconds(600)
    private static let stallLimit = 60_000

    func compress(
        sourceURL: URL,
        outputURL: URL,
        quality: Double,
        creationDate: Date? = nil,
        coordinate: GeoCoordinate? = nil,
        maxLongEdge: Int? = nil,
        maxFrameRate: Double? = nil,
        timeRange: CMTimeRange? = nil,
        cancellation: CancellationBox,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> VideoCompressionResult {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<VideoCompressionResult, Error>) in
            let thread = Thread {
                do {
                    let result = try Self.run(
                        sourceURL: sourceURL,
                        outputURL: outputURL,
                        quality: quality,
                        creationDate: creationDate,
                        coordinate: coordinate,
                        maxLongEdge: maxLongEdge,
                        maxFrameRate: maxFrameRate,
                        timeRange: timeRange,
                        cancellation: cancellation,
                        progress: progress
                    )
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            thread.name = "HEVCut.VideoCompressor"
            thread.qualityOfService = .userInitiated
            thread.start()
        }
    }

    private static func run(
        sourceURL: URL,
        outputURL: URL,
        quality: Double,
        creationDate: Date?,
        coordinate: GeoCoordinate?,
        maxLongEdge: Int?,
        maxFrameRate: Double?,
        timeRange: CMTimeRange?,
        cancellation: CancellationBox,
        progress: @escaping @Sendable (Double) -> Void
    ) throws -> VideoCompressionResult {
        let fileManager = FileManager.default
        try? fileManager.removeItem(at: outputURL)

        let asset = AVURLAsset(url: sourceURL)
        guard let videoTrack = asset.tracks(withMediaType: .video).first,
              let rawFormat = videoTrack.formatDescriptions.first else {
            throw CompressionFailure.sourceUnreadable
        }
        let formatDescription = rawFormat as! CMFormatDescription

        let subtype = CMFormatDescriptionGetMediaSubType(formatDescription)
        let codec = fourCCString(subtype)
        if codec == "dvh1" || codec == "dvhe" {
            throw CompressionFailure.dolbyVision
        }
        guard codec == "hvc1" || codec == "hev1" || codec == "avc1" || codec == "avc3" else {
            throw CompressionFailure.unsupportedMedia
        }

        let naturalSize = videoTrack.naturalSize
        let width = Int(abs(naturalSize.width).rounded())
        let height = Int(abs(naturalSize.height).rounded())
        guard width > 1, height > 1 else { throw CompressionFailure.sourceUnreadable }

        let extensions = CMFormatDescriptionGetExtensions(formatDescription) as? [String: Any]
        let bits = (extensions?[kCMFormatDescriptionExtension_BitsPerComponent as String] as? NSNumber)?.intValue ?? 8
        let transfer = extensions?[kCMFormatDescriptionExtension_TransferFunction as String] as? String
        let isHDR = transfer == (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String)
            || transfer == (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String)
        let isTenBit = bits > 8 || isHDR
        let pixelFormat = isTenBit
            ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
            : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange

        let target = CompressionPredictor.videoTarget(
            pixelWidth: width,
            pixelHeight: height,
            nominalFrameRate: Double(videoTrack.nominalFrameRate),
            isHDR: isHDR,
            sourceVideoBitrate: Double(videoTrack.estimatedDataRate),
            quality: quality,
            maxLongEdge: maxLongEdge,
            maxFrameRate: maxFrameRate
        )
        let outputWidth = target.width
        let outputHeight = target.height
        let frameRate = target.frameRate
        let targetBitrate = target.bitrate

        let reader = try AVAssetReader(asset: asset)
        if let timeRange {
            reader.timeRange = timeRange
        }
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        writer.shouldOptimizeForNetworkUse = false
        writer.metadata = collectContainerMetadata(
            from: asset,
            creationDate: creationDate,
            coordinate: coordinate
        )

        var readerSettings: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: pixelFormat]
        if outputWidth != width || outputHeight != height {
            readerSettings[kCVPixelBufferWidthKey as String] = outputWidth
            readerSettings[kCVPixelBufferHeightKey as String] = outputHeight
        }
        let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: readerSettings)
        videoOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(videoOutput) else { throw CompressionFailure.encodingFailed("The reader cannot accept the video track.") }
        reader.add(videoOutput)

        var compressionProperties: [String: Any] = [
            AVVideoAverageBitRateKey: targetBitrate,
            AVVideoMaxKeyFrameIntervalKey: max(1, Int((frameRate * 2).rounded())),
            AVVideoExpectedSourceFrameRateKey: Int(frameRate.rounded()),
            AVVideoAllowFrameReorderingKey: true
        ]
        compressionProperties[AVVideoProfileLevelKey] = isTenBit
            ? kVTProfileLevel_HEVC_Main10_AutoLevel
            : kVTProfileLevel_HEVC_Main_AutoLevel

        var videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: outputWidth,
            AVVideoHeightKey: outputHeight,
            AVVideoCompressionPropertiesKey: compressionProperties
        ]
        if let colorProperties = colorProperties(from: formatDescription) {
            videoSettings[AVVideoColorPropertiesKey] = colorProperties
        }

        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = false
        videoInput.transform = videoTrack.preferredTransform
        videoInput.metadata = videoTrack.metadata
        videoInput.languageCode = videoTrack.languageCode
        videoInput.extendedLanguageTag = videoTrack.extendedLanguageTag
        guard writer.canAdd(videoInput) else { throw CompressionFailure.encodingFailed("The writer cannot accept the HEVC track.") }
        writer.add(videoInput)

        let audioPipelines = makeAudioPipelines(asset: asset, reader: reader, writer: writer)

        guard writer.startWriting() else {
            throw CompressionFailure.encodingFailed(writer.error?.localizedDescription ?? "startWriting")
        }
        writer.startSession(atSourceTime: .zero)
        guard reader.startReading() else {
            writer.cancelWriting()
            throw CompressionFailure.encodingFailed(reader.error?.localizedDescription ?? "startReading")
        }

        let duration = timeRange?.duration.seconds ?? asset.duration.seconds
        var videoFinished = false
        var videoAppended = 0
        var lastAppendedSeconds = -1.0
        var lastProgress = -1.0
        var stalledIterations = 0

        do {
            while true {
                if cancellation.isCancelled {
                    reader.cancelReading()
                    writer.cancelWriting()
                    throw CompressionFailure.cancelled
                }

                var didWork = false

                if !videoFinished, videoInput.isReadyForMoreMediaData {
                    if let sample = videoOutput.copyNextSampleBuffer() {
                        var shouldAppend = true
                        if let maxFrameRate {
                            let seconds = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                            let minimumGap = (1.0 / maxFrameRate) - 0.0005
                            if lastAppendedSeconds >= 0, seconds - lastAppendedSeconds < minimumGap {
                                shouldAppend = false
                            } else {
                                lastAppendedSeconds = seconds
                            }
                        }
                        if shouldAppend {
                            guard videoInput.append(sample) else {
                                throw CompressionFailure.encodingFailed(
                                    writer.error?.localizedDescription ?? "HEVC append failed"
                                )
                            }
                            videoAppended += 1

                            if duration > 0 {
                                let seconds = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                                let fraction = min(max(seconds / duration, 0), 1)
                                if fraction - lastProgress >= 0.01 {
                                    lastProgress = fraction
                                    progress(fraction)
                                }
                            }
                        }
                        didWork = true
                    } else {
                        videoFinished = true
                    }
                }

                for pipeline in audioPipelines where !pipeline.finished {
                    guard pipeline.input.isReadyForMoreMediaData else { continue }
                    if let sample = pipeline.output.copyNextSampleBuffer() {
                        guard pipeline.input.append(sample) else {
                            throw CompressionFailure.encodingFailed(
                                writer.error?.localizedDescription ?? "audio append failed"
                            )
                        }
                        pipeline.appendedSamples += 1
                        didWork = true
                    } else {
                        pipeline.finished = true
                    }
                }

                if videoFinished, audioPipelines.allSatisfy({ $0.finished }) {
                    break
                }
                if writer.status == .failed {
                    throw CompressionFailure.encodingFailed(writer.error?.localizedDescription ?? "writer failed")
                }
                if reader.status == .failed {
                    throw CompressionFailure.encodingFailed(reader.error?.localizedDescription ?? "reader failed")
                }

                if didWork {
                    stalledIterations = 0
                } else {
                    stalledIterations += 1
                    if stalledIterations > Self.stallLimit {
                        let videoState = videoFinished
                            ? "video finished"
                            : (videoInput.isReadyForMoreMediaData ? "video waiting" : "video input blocked")
                        let audioState = audioPipelines.isEmpty
                            ? "no audio"
                            : audioPipelines
                                .map { "\($0.input.isReadyForMoreMediaData ? "ready" : "blocked") after \($0.appendedSamples) samples" }
                                .joined(separator: ", ")
                        Self.logger.error(
                            "stalled: \(videoState, privacy: .public); audio \(audioState, privacy: .public); writer \(writer.status.rawValue, privacy: .public); reader \(reader.status.rawValue, privacy: .public)"
                        )
                        throw CompressionFailure.encodingFailed(
                            "The encoder stopped responding (\(videoState), audio \(audioState))."
                        )
                    }
                    usleep(2_000)
                }
            }

            reader.cancelReading()

            guard videoAppended > 0 else {
                writer.cancelWriting()
                throw CompressionFailure.encodingFailed("The video track produced no samples.")
            }
            if audioPipelines.contains(where: { $0.appendedSamples == 0 }) {
                writer.cancelWriting()
                throw CompressionFailure.encodingFailed("An audio track produced no samples.")
            }

            videoInput.markAsFinished()
            for pipeline in audioPipelines {
                pipeline.input.markAsFinished()
            }

            Self.logger.debug("Tracks drained, flushing the writer")
            let semaphore = DispatchSemaphore(value: 0)
            writer.finishWriting { semaphore.signal() }
            guard semaphore.wait(timeout: .now() + Self.flushTimeout) == .success else {
                writer.cancelWriting()
                Self.logger.error(
                    "finishWriting timed out: \(writer.error?.localizedDescription ?? "no writer error", privacy: .public)"
                )
                throw CompressionFailure.encodingFailed("Writing the output file did not finish in time.")
            }

            guard writer.status == .completed else {
                throw CompressionFailure.encodingFailed(writer.error?.localizedDescription ?? "finishWriting")
            }

            progress(1)
            let attributes = try fileManager.attributesOfItem(atPath: outputURL.path)
            let outputBytes = (attributes[.size] as? NSNumber)?.int64Value ?? 0
            guard outputBytes > 0 else { throw CompressionFailure.outputMissing }

            logger.debug("Video compressed to \(outputBytes, privacy: .public) bytes")
            return VideoCompressionResult(outputByteCount: outputBytes, duration: duration)
        } catch {
            if writer.status == .writing {
                writer.cancelWriting()
            }
            reader.cancelReading()
            try? fileManager.removeItem(at: outputURL)
            throw error
        }
    }

    private static func makeAudioPipelines(
        asset: AVAsset,
        reader: AVAssetReader,
        writer: AVAssetWriter
    ) -> [TrackPipeline] {
        var pipelines: [TrackPipeline] = []

        for track in asset.tracks(withMediaType: .audio) {
            guard let hint = track.formatDescriptions.first.map({ $0 as! CMFormatDescription }) else { continue }
            let passthroughInput = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: nil,
                sourceFormatHint: hint
            )
            passthroughInput.expectsMediaDataInRealTime = false
            passthroughInput.metadata = track.metadata
            passthroughInput.languageCode = track.languageCode
            passthroughInput.extendedLanguageTag = track.extendedLanguageTag

            if writer.canAdd(passthroughInput) {
                let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
                if reader.canAdd(output) {
                    reader.add(output)
                    writer.add(passthroughInput)
                    pipelines.append(TrackPipeline(output: output, input: passthroughInput))
                    continue
                }
            }

            let aacSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 160_000
            ]
            let aacInput = AVAssetWriterInput(mediaType: .audio, outputSettings: aacSettings)
            aacInput.expectsMediaDataInRealTime = false
            aacInput.metadata = track.metadata
            aacInput.languageCode = track.languageCode
            aacInput.extendedLanguageTag = track.extendedLanguageTag

            let pcmSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
            let pcmOutput = AVAssetReaderTrackOutput(track: track, outputSettings: pcmSettings)

            if writer.canAdd(aacInput), reader.canAdd(pcmOutput) {
                reader.add(pcmOutput)
                writer.add(aacInput)
                pipelines.append(TrackPipeline(output: pcmOutput, input: aacInput))
            }
        }

        return pipelines
    }

    private static func collectContainerMetadata(
        from asset: AVAsset,
        creationDate: Date?,
        coordinate: GeoCoordinate?
    ) -> [AVMetadataItem] {
        var collected: [AVMetadataItem] = []
        var seen = Set<String>()

        func appendIfNew(_ item: AVMetadataItem) {
            let keyID = "\(item.identifier?.rawValue ?? "")|\(item.keySpace?.rawValue ?? "")|\(String(describing: item.key))"
            guard seen.insert(keyID).inserted else { return }
            collected.append(item)
        }

        for item in asset.metadata {
            appendIfNew(item)
        }
        for format in asset.availableMetadataFormats {
            for item in asset.metadata(forFormat: format) {
                appendIfNew(item)
            }
        }

        let hasCreationDate = collected.contains {
            $0.identifier == .quickTimeMetadataCreationDate || $0.commonKey == .commonKeyCreationDate
        }
        if !hasCreationDate, let creationDate {
            let item = AVMutableMetadataItem()
            item.identifier = .quickTimeMetadataCreationDate
            item.dataType = kCMMetadataBaseDataType_UTF8 as String
            item.value = ISO8601DateFormatter().string(from: creationDate) as NSString
            collected.append(item)
        }

        let hasLocation = collected.contains {
            $0.identifier == .quickTimeMetadataLocationISO6709 || $0.commonKey == .commonKeyLocation
        }
        if !hasLocation, let coordinate {
            let iso6709 = String(format: "%+08.4f%+09.4f/", coordinate.latitude, coordinate.longitude)
            let item = AVMutableMetadataItem()
            item.identifier = .quickTimeMetadataLocationISO6709
            item.dataType = kCMMetadataDataType_QuickTimeMetadataLocation_ISO6709 as String
            item.value = iso6709 as NSString
            collected.append(item)
        }

        return collected
    }

    private static func colorProperties(from description: CMFormatDescription) -> [String: Any]? {
        guard let extensions = CMFormatDescriptionGetExtensions(description) as? [String: Any] else {
            return nil
        }

        var properties: [String: Any] = [:]

        if let primaries = extensions[kCMFormatDescriptionExtension_ColorPrimaries as String] as? String {
            switch primaries {
            case "ITU_R_709_2": properties[AVVideoColorPrimariesKey] = AVVideoColorPrimaries_ITU_R_709_2
            case "ITU_R_2020": properties[AVVideoColorPrimariesKey] = AVVideoColorPrimaries_ITU_R_2020
            case "P3_D65": properties[AVVideoColorPrimariesKey] = AVVideoColorPrimaries_P3_D65
            default: break
            }
        }

        if let transfer = extensions[kCMFormatDescriptionExtension_TransferFunction as String] as? String {
            switch transfer {
            case "ITU_R_709_2": properties[AVVideoTransferFunctionKey] = AVVideoTransferFunction_ITU_R_709_2
            case "ITU_R_2100_HLG": properties[AVVideoTransferFunctionKey] = AVVideoTransferFunction_ITU_R_2100_HLG
            case "SMPTE_ST_2084_PQ": properties[AVVideoTransferFunctionKey] = AVVideoTransferFunction_SMPTE_ST_2084_PQ
            default: break
            }
        }

        if let matrix = extensions[kCMFormatDescriptionExtension_YCbCrMatrix as String] as? String {
            switch matrix {
            case "ITU_R_709_2": properties[AVVideoYCbCrMatrixKey] = AVVideoYCbCrMatrix_ITU_R_709_2
            case "ITU_R_2020": properties[AVVideoYCbCrMatrixKey] = AVVideoYCbCrMatrix_ITU_R_2020
            default: break
            }
        }

        return properties.isEmpty ? nil : properties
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

private final class TrackPipeline {
    let output: AVAssetReaderTrackOutput
    let input: AVAssetWriterInput
    var finished = false
    var appendedSamples = 0

    init(output: AVAssetReaderTrackOutput, input: AVAssetWriterInput) {
        self.output = output
        self.input = input
    }
}
