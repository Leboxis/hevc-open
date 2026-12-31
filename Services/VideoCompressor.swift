import AudioToolbox
import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import os
import VideoToolbox

struct VideoCompressionResult: Sendable {
    let outputByteCount: Int64
    let duration: TimeInterval
}

struct VideoCompressor: Sendable {
    fileprivate static let logger = Logger(subsystem: "com.leboxis.hevcutopen", category: "VideoCompressor")
    fileprivate static let flushTimeout: DispatchTimeInterval = .seconds(120)
    fileprivate static let stallTimeoutSeconds: TimeInterval = 45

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
            let session = TranscodeSession(
                sourceURL: sourceURL,
                outputURL: outputURL,
                quality: quality,
                creationDate: creationDate,
                coordinate: coordinate,
                maxLongEdge: maxLongEdge,
                maxFrameRate: maxFrameRate,
                timeRange: timeRange,
                cancellation: cancellation,
                progress: progress,
                continuation: continuation
            )
            session.start()
        }
    }

    fileprivate static func makeAudioPipelines(
        asset: AVAsset,
        reader: AVAssetReader,
        writer: AVAssetWriter
    ) -> [TrackPipeline] {
        var pipelines: [TrackPipeline] = []
        let allAudioTracks = asset.tracks(withMediaType: .audio)
        let enabledTracks = allAudioTracks.filter(\.isEnabled)
        let audioTracks = enabledTracks.isEmpty ? allAudioTracks : enabledTracks

        for track in audioTracks {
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
                output.alwaysCopiesSampleData = false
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
            pcmOutput.alwaysCopiesSampleData = false

            if writer.canAdd(aacInput), reader.canAdd(pcmOutput) {
                reader.add(pcmOutput)
                writer.add(aacInput)
                pipelines.append(TrackPipeline(output: pcmOutput, input: aacInput))
            }
        }

        return pipelines
    }

    fileprivate static func collectContainerMetadata(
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

    fileprivate static func colorProperties(from description: CMFormatDescription) -> [String: Any]? {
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

    fileprivate static func fourCCString(_ value: FourCharCode) -> String {
        let bytes: [UInt8] = [
            UInt8((value >> 24) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8(value & 0xFF)
        ]
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }
}

// All mutable state and AVFoundation objects are accessed exclusively on `queue`.
private final class TranscodeSession: @unchecked Sendable {
    private let sourceURL: URL
    private let outputURL: URL
    private let quality: Double
    private let creationDate: Date?
    private let coordinate: GeoCoordinate?
    private let maxLongEdge: Int?
    private let maxFrameRate: Double?
    private let timeRange: CMTimeRange?
    private let cancellation: CancellationBox
    private let progress: @Sendable (Double) -> Void
    private let continuation: CheckedContinuation<VideoCompressionResult, Error>

    private let queue = DispatchQueue(label: "com.leboxis.hevcutopen.videoCompressor", qos: .userInitiated)
    private let group = DispatchGroup()
    private let completionGate = ResumeGate()

    private var reader: AVAssetReader?
    private var writer: AVAssetWriter?
    private var videoOutput: AVAssetReaderTrackOutput?
    private var videoInput: AVAssetWriterInput?
    private var audioPipelines: [TrackPipeline] = []

    private var duration: TimeInterval = 0
    private var sessionStartSeconds: TimeInterval = 0
    private var videoFinished = false
    private var videoAppended = 0
    private var lastAppendedSeconds: Double?
    private var lastProgress = -1.0
    private var lastActivity = ProcessInfo.processInfo.systemUptime
    private var aborted = false
    private var isFinishing = false
    private var failure: Error?
    private var watchdog: DispatchSourceTimer?
    private var finishTimer: DispatchSourceTimer?

    init(
        sourceURL: URL,
        outputURL: URL,
        quality: Double,
        creationDate: Date?,
        coordinate: GeoCoordinate?,
        maxLongEdge: Int?,
        maxFrameRate: Double?,
        timeRange: CMTimeRange?,
        cancellation: CancellationBox,
        progress: @escaping @Sendable (Double) -> Void,
        continuation: CheckedContinuation<VideoCompressionResult, Error>
    ) {
        self.sourceURL = sourceURL
        self.outputURL = outputURL
        self.quality = quality
        self.creationDate = creationDate
        self.coordinate = coordinate
        self.maxLongEdge = maxLongEdge
        self.maxFrameRate = maxFrameRate
        self.timeRange = timeRange
        self.cancellation = cancellation
        self.progress = progress
        self.continuation = continuation
    }

    func start() {
        queue.async {
            self.setupAndStart()
        }
    }

    private func setupAndStart() {
        do {
            if cancellation.isCancelled {
                throw CompressionFailure.cancelled
            }

            let fileManager = FileManager.default
            try? fileManager.removeItem(at: outputURL)

            let asset = AVURLAsset(url: sourceURL)
            guard let videoTrack = asset.tracks(withMediaType: .video).first,
                  let rawFormat = videoTrack.formatDescriptions.first else {
                throw CompressionFailure.sourceUnreadable
            }
            let formatDescription = rawFormat as! CMFormatDescription

            let subtype = CMFormatDescriptionGetMediaSubType(formatDescription)
            let codec = VideoCompressor.fourCCString(subtype)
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
            writer.metadata = VideoCompressor.collectContainerMetadata(
                from: asset,
                creationDate: creationDate,
                coordinate: coordinate
            )

            // Scale inside AVAssetWriterInput instead of AVAssetReaderTrackOutput so frames
            // dropped by maxFrameRate are never scaled.
            let readerSettings: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: pixelFormat
            ]
            let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: readerSettings)
            videoOutput.alwaysCopiesSampleData = false
            guard reader.canAdd(videoOutput) else {
                throw CompressionFailure.encodingFailed("The reader cannot accept the video track.")
            }
            reader.add(videoOutput)

            let compressionProperties: [String: Any] = [
                AVVideoAverageBitRateKey: targetBitrate,
                AVVideoMaxKeyFrameIntervalKey: max(1, Int((frameRate * 2).rounded())),
                AVVideoExpectedSourceFrameRateKey: Int(frameRate.rounded()),
                AVVideoAllowFrameReorderingKey: true,
                AVVideoProfileLevelKey: isTenBit
                    ? kVTProfileLevel_HEVC_Main10_AutoLevel
                    : kVTProfileLevel_HEVC_Main_AutoLevel
            ]

            var videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.hevc,
                AVVideoWidthKey: outputWidth,
                AVVideoHeightKey: outputHeight,
                AVVideoCompressionPropertiesKey: compressionProperties
            ]
            if outputWidth != width || outputHeight != height {
                videoSettings[AVVideoScalingModeKey] = AVVideoScalingModeResizeAspectFill
            }
            if let colorProperties = VideoCompressor.colorProperties(from: formatDescription) {
                videoSettings[AVVideoColorPropertiesKey] = colorProperties
            }

            let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            videoInput.expectsMediaDataInRealTime = false
            videoInput.transform = videoTrack.preferredTransform
            videoInput.metadata = videoTrack.metadata
            videoInput.languageCode = videoTrack.languageCode
            videoInput.extendedLanguageTag = videoTrack.extendedLanguageTag
            guard writer.canAdd(videoInput) else {
                throw CompressionFailure.encodingFailed("The writer cannot accept the HEVC track.")
            }
            writer.add(videoInput)

            let audioPipelines = VideoCompressor.makeAudioPipelines(asset: asset, reader: reader, writer: writer)

            guard writer.startWriting() else {
                throw CompressionFailure.encodingFailed(writer.error?.localizedDescription ?? "startWriting")
            }
            let sessionStart = timeRange?.start ?? .zero
            writer.startSession(atSourceTime: sessionStart)
            guard reader.startReading() else {
                writer.cancelWriting()
                throw CompressionFailure.encodingFailed(reader.error?.localizedDescription ?? "startReading")
            }

            self.reader = reader
            self.writer = writer
            self.videoOutput = videoOutput
            self.videoInput = videoInput
            self.audioPipelines = audioPipelines
            let rawDuration = timeRange?.duration.seconds ?? asset.duration.seconds
            self.duration = rawDuration.isFinite ? max(rawDuration, 0) : 0
            self.sessionStartSeconds = sessionStart.seconds.isFinite ? sessionStart.seconds : 0
            self.lastActivity = ProcessInfo.processInfo.systemUptime

            group.enter()
            for _ in audioPipelines {
                group.enter()
            }

            // Retain self until all track groups have finished and finalizeWriting runs.
            group.notify(queue: queue) {
                self.finalizeWriting()
            }

            startWatchdog()
            cancellation.onCancel { [weak self] in
                guard let session = self else { return }
                session.queue.async {
                    session.abort(with: CompressionFailure.cancelled)
                }
            }

            if cancellation.isCancelled {
                abort(with: CompressionFailure.cancelled)
                return
            }

            videoInput.requestMediaDataWhenReady(on: queue) { [weak self] in
                self?.pumpVideo()
            }
            for index in audioPipelines.indices {
                audioPipelines[index].input.requestMediaDataWhenReady(on: queue) { [weak self] in
                    self?.pumpAudio(at: index)
                }
            }
        } catch {
            complete(with: .failure(error))
        }
    }

    private func pumpVideo() {
        guard let reader, let writer, let videoOutput, let videoInput else { return }

        while !videoFinished && !aborted && videoInput.isReadyForMoreMediaData {
            let shouldContinue: Bool = autoreleasepool {
                if cancellation.isCancelled {
                    abort(with: CompressionFailure.cancelled)
                    return false
                }

                guard let sample = videoOutput.copyNextSampleBuffer() else {
                    if reader.status == .failed {
                        abort(with: CompressionFailure.encodingFailed(
                            reader.error?.localizedDescription ?? "reader failed"
                        ))
                    } else {
                        finishVideoTrack()
                    }
                    return false
                }

                lastActivity = ProcessInfo.processInfo.systemUptime

                var shouldAppend = true
                let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                if let maxFrameRate, pts.isFinite {
                    let minimumGap = (1.0 / maxFrameRate) - 0.0005
                    if let lastAppendedSeconds, pts - lastAppendedSeconds < minimumGap {
                        shouldAppend = false
                    } else {
                        lastAppendedSeconds = pts
                    }
                }

                if shouldAppend {
                    guard videoInput.append(sample) else {
                        abort(with: CompressionFailure.encodingFailed(
                            writer.error?.localizedDescription ?? "HEVC append failed"
                        ))
                        return false
                    }
                    videoAppended += 1

                    if duration > 0, pts.isFinite {
                        let fraction = min(max((pts - sessionStartSeconds) / duration, 0), 0.99)
                        if fraction - lastProgress >= 0.01 {
                            lastProgress = fraction
                            progress(fraction)
                        }
                    }
                }

                return true
            }

            if !shouldContinue {
                break
            }
        }
    }

    private func pumpAudio(at index: Int) {
        guard let reader, let writer, index < audioPipelines.count else { return }
        let pipeline = audioPipelines[index]

        while !pipeline.finished && !aborted && pipeline.input.isReadyForMoreMediaData {
            let shouldContinue: Bool = autoreleasepool {
                if cancellation.isCancelled {
                    abort(with: CompressionFailure.cancelled)
                    return false
                }

                guard let sample = pipeline.output.copyNextSampleBuffer() else {
                    if reader.status == .failed {
                        abort(with: CompressionFailure.encodingFailed(
                            reader.error?.localizedDescription ?? "reader failed"
                        ))
                    } else {
                        finishAudioTrack(at: index)
                    }
                    return false
                }

                lastActivity = ProcessInfo.processInfo.systemUptime

                guard pipeline.input.append(sample) else {
                    abort(with: CompressionFailure.encodingFailed(
                        writer.error?.localizedDescription ?? "audio append failed"
                    ))
                    return false
                }
                pipeline.appendedSamples += 1
                return true
            }

            if !shouldContinue {
                break
            }
        }
    }

    private func finishVideoTrack() {
        guard !videoFinished else { return }
        videoFinished = true
        if writer?.status == .writing {
            videoInput?.markAsFinished()
        }
        group.leave()
    }

    private func finishAudioTrack(at index: Int) {
        guard index < audioPipelines.count else { return }
        let pipeline = audioPipelines[index]
        guard !pipeline.finished else { return }
        pipeline.finished = true
        if writer?.status == .writing {
            pipeline.input.markAsFinished()
        }
        group.leave()
    }

    private func startWatchdog() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .seconds(1), repeating: .seconds(1))
        timer.setEventHandler { [weak self] in
            self?.checkHealth()
        }
        watchdog = timer
        timer.resume()
    }

    private func stopWatchdog() {
        watchdog?.cancel()
        watchdog = nil
    }

    private func checkHealth() {
        guard !aborted, let reader, let writer, let videoInput else { return }

        if cancellation.isCancelled {
            abort(with: CompressionFailure.cancelled)
            return
        }
        if writer.status == .failed {
            abort(with: CompressionFailure.encodingFailed(writer.error?.localizedDescription ?? "writer failed"))
            return
        }
        if reader.status == .failed {
            abort(with: CompressionFailure.encodingFailed(reader.error?.localizedDescription ?? "reader failed"))
            return
        }

        let idleSeconds = ProcessInfo.processInfo.systemUptime - lastActivity
        guard idleSeconds >= VideoCompressor.stallTimeoutSeconds else { return }

        let videoState = videoFinished
            ? "video finished"
            : (videoInput.isReadyForMoreMediaData ? "video waiting" : "video input blocked")
        let audioState = audioPipelines.isEmpty
            ? "no audio"
            : audioPipelines
                .map { pipeline in
                    let state = pipeline.finished ? "finished" : (pipeline.input.isReadyForMoreMediaData ? "ready" : "blocked")
                    return "\(state) after \(pipeline.appendedSamples) samples"
                }
                .joined(separator: ", ")
        VideoCompressor.logger.error(
            "stalled: \(videoState, privacy: .public); audio \(audioState, privacy: .public); writer \(writer.status.rawValue, privacy: .public); reader \(reader.status.rawValue, privacy: .public)"
        )
        abort(with: CompressionFailure.encodingFailed(
            "The encoder stopped responding (\(videoState), audio \(audioState))."
        ))
    }

    private func abort(with error: Error) {
        if failure == nil {
            failure = error
        }
        guard !aborted else { return }
        aborted = true
        stopWatchdog()

        finishVideoTrack()
        for index in audioPipelines.indices {
            finishAudioTrack(at: index)
        }
        if reader?.status == .reading {
            reader?.cancelReading()
        }
        if writer?.status == .writing {
            writer?.cancelWriting()
        }
        if isFinishing {
            complete(with: .failure(failure ?? error))
        }
    }

    private func finalizeWriting() {
        stopWatchdog()

        if aborted {
            complete(with: .failure(failure ?? CompressionFailure.cancelled))
            return
        }
        if cancellation.isCancelled {
            abort(with: CompressionFailure.cancelled)
            complete(with: .failure(CompressionFailure.cancelled))
            return
        }
        guard let writer else {
            complete(with: .failure(CompressionFailure.encodingFailed("The writer is unavailable.")))
            return
        }
        guard videoAppended > 0 else {
            writer.cancelWriting()
            complete(with: .failure(CompressionFailure.encodingFailed("The video track produced no samples.")))
            return
        }
        if timeRange == nil, !audioPipelines.isEmpty, audioPipelines.allSatisfy({ $0.appendedSamples == 0 }) {
            writer.cancelWriting()
            complete(with: .failure(CompressionFailure.encodingFailed("An audio track produced no samples.")))
            return
        }
        guard writer.status == .writing else {
            complete(with: .failure(CompressionFailure.encodingFailed(
                writer.error?.localizedDescription ?? "writer not writing"
            )))
            return
        }

        isFinishing = true
        VideoCompressor.logger.debug("Tracks drained, flushing the writer")

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + VideoCompressor.flushTimeout)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            VideoCompressor.logger.error(
                "finishWriting timed out: \(self.writer?.error?.localizedDescription ?? "no writer error", privacy: .public)"
            )
            if self.writer?.status == .writing {
                self.writer?.cancelWriting()
            }
            self.complete(with: .failure(CompressionFailure.encodingFailed("Writing the output file did not finish in time.")))
        }
        finishTimer = timer
        timer.resume()

        writer.finishWriting {
            self.queue.async {
                self.didFinishWriting()
            }
        }
    }

    private func didFinishWriting() {
        guard let writer else { return }
        if aborted {
            complete(with: .failure(failure ?? CompressionFailure.cancelled))
            return
        }
        guard writer.status == .completed else {
            complete(with: .failure(CompressionFailure.encodingFailed(
                writer.error?.localizedDescription ?? "finishWriting"
            )))
            return
        }

        do {
            progress(1)
            let attributes = try FileManager.default.attributesOfItem(atPath: outputURL.path)
            let outputBytes = (attributes[.size] as? NSNumber)?.int64Value ?? 0
            guard outputBytes > 0 else { throw CompressionFailure.outputMissing }

            VideoCompressor.logger.debug("Video compressed to \(outputBytes, privacy: .public) bytes")
            complete(with: .success(VideoCompressionResult(outputByteCount: outputBytes, duration: duration)))
        } catch {
            complete(with: .failure(error))
        }
    }

    private func complete(with result: Result<VideoCompressionResult, Error>) {
        guard completionGate.claim() else { return }
        stopWatchdog()
        finishTimer?.cancel()
        finishTimer = nil
        cancellation.clearHandlers()

        if reader?.status == .reading {
            reader?.cancelReading()
        }

        switch result {
        case .success(let value):
            continuation.resume(returning: value)
        case .failure(let error):
            if writer?.status == .writing {
                writer?.cancelWriting()
            }
            try? FileManager.default.removeItem(at: outputURL)
            continuation.resume(throwing: error)
        }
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
