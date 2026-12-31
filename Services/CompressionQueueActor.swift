import Foundation
import os

actor CompressionQueueActor {
    private static let logger = Logger(
        subsystem: "com.leboxis.hevcutopen",
        category: "CompressionQueue"
    )

    nonisolated let events: AsyncStream<CompressionEvent>

    private static let maxConcurrentPhotos = 4
    private static let photoSaveBatchSize = 8

    private struct JobOutcome {
        let outputBytes: Int64
        let createdIdentifier: String?
    }

    private struct PreparedPhoto: Sendable {
        let job: CompressionJob
        let item: MediaItem
        let outputURL: URL
        let outputBytes: Int64
        let motionURL: URL?

        func cleanupTemporaryFiles() {
            try? FileManager.default.removeItem(at: outputURL)
            if let motionURL {
                try? FileManager.default.removeItem(at: motionURL)
            }
        }
    }

    private enum PhotoPrepResult: Sendable {
        case ready(PreparedPhoto)
        case failed(CompressionJob, any Error)
    }

    private let library: PhotoLibraryService
    private let continuation: AsyncStream<CompressionEvent>.Continuation
    private var pending: [CompressionJob] = []
    private var current: CompressionJob?
    private var itemCache: [String: MediaItem] = [:]
    private var stats = CompressionStats()
    private var isRunning = false
    private var stopRequested = false
    private var pausedForBackground = false
    private var currentCancellation: CancellationBox?
    private var thermalWaitTask: Task<Void, Never>?
    private var lastOptions: CompressionOptions?

    init(library: PhotoLibraryService) {
        self.library = library
        let (stream, continuation) = AsyncStream.makeStream(of: CompressionEvent.self)
        events = stream
        self.continuation = continuation
    }

    var pendingCount: Int { pending.count + (current == nil ? 0 : 1) }
    var hasPendingJobs: Bool { isRunning || !pending.isEmpty }

    @discardableResult
    func enqueue(items: [MediaItem], options: CompressionOptions) -> Bool {
        guard !isRunning, !items.isEmpty else { return false }

        pending = items.map { item in
            CompressionJob(
                assetIdentifier: item.id,
                kind: item.kind,
                presetID: options.preset.id,
                sourceBytes: item.byteCount,
                estimatedBytes: options.estimate(for: item).estimatedBytes
            )
        }
        itemCache = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        lastOptions = options
        stats = CompressionStats()
        stats.start()
        stopRequested = false
        pausedForBackground = false
        isRunning = true
        continuation.yield(.queueStarted(total: pending.count))
        Task { await self.processQueue(options: options) }
        return true
    }

    func stop() {
        let wasPausedIdle = !isRunning && pausedForBackground
        stopRequested = true
        pausedForBackground = false
        pending.removeAll()
        thermalWaitTask?.cancel()
        thermalWaitTask = nil
        currentCancellation?.cancel()
        if wasPausedIdle {
            stats.finish()
            continuation.yield(.queueFinished(stats))
        }
    }

    func pauseForBackground() {
        stopRequested = true
        pausedForBackground = true
        thermalWaitTask?.cancel()
        thermalWaitTask = nil
        currentCancellation?.cancel()
    }

    func resume() {
        guard !isRunning, !pending.isEmpty, let options = lastOptions else { return }
        isRunning = true
        stopRequested = false
        pausedForBackground = false
        Task { await self.processQueue(options: options) }
    }

    private func processQueue(options: CompressionOptions) async {
        defer {
            isRunning = false
            current = nil
            currentCancellation = nil
            if !(pausedForBackground && !pending.isEmpty) {
                stats.finish()
                continuation.yield(.queueFinished(stats))
            }
        }

        while !pending.isEmpty, !stopRequested {
            await waitForThermalRecovery()
            if stopRequested { break }

            if pending[0].kind == .photo {
                var batch: [CompressionJob] = []
                batch.reserveCapacity(Self.photoSaveBatchSize)
                while !pending.isEmpty, pending[0].kind == .photo, batch.count < Self.photoSaveBatchSize {
                    batch.append(pending.removeFirst())
                }
                await processPhotoBatch(batch, options: options)
                continue
            }

            var job = pending.removeFirst()
            current = job
            let cancellation = CancellationBox()
            currentCancellation = cancellation
            job.phase = .preparing
            job.updatedAt = .now
            continuation.yield(.jobStarted(job))

            do {
                let outcome = try await runVideo(job: job, options: options, cancellation: cancellation)
                recordCompletion(job: job, outputBytes: outcome.outputBytes, createdIdentifier: outcome.createdIdentifier)
            } catch {
                recordFailure(job: job, error: error)
            }

            current = nil
            currentCancellation = nil
        }
    }

    private func processPhotoBatch(_ jobs: [CompressionJob], options: CompressionOptions) async {
        let cancellation = CancellationBox()
        currentCancellation = cancellation
        defer {
            current = nil
            currentCancellation = nil
        }

        var resolved: [(job: CompressionJob, item: MediaItem)] = []
        resolved.reserveCapacity(jobs.count)
        for job in jobs {
            if let cached = itemCache[job.assetIdentifier] {
                resolved.append((job, cached))
            } else if let fetched = await library.fetchItem(identifier: job.assetIdentifier) {
                itemCache[job.assetIdentifier] = fetched
                resolved.append((job, fetched))
            } else {
                recordFailure(job: job, error: CompressionFailure.assetUnavailable)
            }
        }
        guard !resolved.isEmpty else { return }

        let library = self.library
        let continuation = self.continuation
        var iterator = resolved.makeIterator()
        var ready: [PreparedPhoto] = []
        var failed: [(CompressionJob, any Error)] = []

        await withTaskGroup(of: PhotoPrepResult.self) { group in
            var active = 0
            while active < Self.maxConcurrentPhotos, let next = iterator.next() {
                if cancellation.isCancelled {
                    failed.append((next.job, CompressionFailure.cancelled))
                    continue
                }
                active += 1
                var started = next.job
                started.phase = .preparing
                started.updatedAt = .now
                let startedJob = started
                current = startedJob
                continuation.yield(.jobStarted(startedJob))
                let item = next.item
                group.addTask(priority: .userInitiated) {
                    await Self.preparePhoto(
                        job: startedJob,
                        item: item,
                        options: options,
                        library: library,
                        cancellation: cancellation,
                        continuation: continuation
                    )
                }
            }

            for await result in group {
                switch result {
                case .ready(let prepared):
                    ready.append(prepared)
                case .failed(let job, let error):
                    failed.append((job, error))
                }

                if let next = iterator.next() {
                    if cancellation.isCancelled {
                        failed.append((next.job, CompressionFailure.cancelled))
                    } else {
                        var started = next.job
                        started.phase = .preparing
                        started.updatedAt = .now
                        let startedJob = started
                        current = startedJob
                        continuation.yield(.jobStarted(startedJob))
                        let item = next.item
                        group.addTask(priority: .userInitiated) {
                            await Self.preparePhoto(
                                job: startedJob,
                                item: item,
                                options: options,
                                library: library,
                                cancellation: cancellation,
                                continuation: continuation
                            )
                        }
                    }
                }
            }
        }

        while let remaining = iterator.next() {
            failed.append((remaining.job, CompressionFailure.cancelled))
        }

        defer {
            for prepared in ready {
                prepared.cleanupTemporaryFiles()
            }
        }

        for (job, error) in failed {
            recordFailure(job: job, error: error)
        }

        guard !ready.isEmpty else { return }

        if cancellation.isCancelled || stopRequested {
            for prepared in ready {
                recordFailure(job: prepared.job, error: CompressionFailure.cancelled)
            }
            return
        }

        let saveRequests = ready.map { prepared in
            PhotoSaveRequest(
                url: prepared.outputURL,
                creationDate: prepared.item.creationDate,
                coordinate: prepared.item.coordinate,
                isFavorite: prepared.item.isFavorite,
                sourceAssetIdentifier: prepared.item.id,
                originalFilename: prepared.item.originalFilename,
                pairedVideoURL: prepared.motionURL
            )
        }

        do {
            let createdIDs = try await library.savePhotos(saveRequests)
            var savedOriginalIDs: [String] = []
            savedOriginalIDs.reserveCapacity(ready.count)

            for prepared in ready {
                if let createdIdentifier = createdIDs[prepared.item.id] {
                    savedOriginalIDs.append(prepared.item.id)
                    recordCompletion(
                        job: prepared.job,
                        outputBytes: prepared.outputBytes,
                        createdIdentifier: createdIdentifier
                    )
                } else {
                    recordFailure(job: prepared.job, error: CompressionFailure.outputMissing)
                }
            }
            await deleteOriginalsIfRequested(identifiers: savedOriginalIDs, options: options)
        } catch {
            // Fall back to saving individually so one failing asset never aborts the rest of the batch.
            var savedOriginalIDs: [String] = []
            for prepared in ready {
                if cancellation.isCancelled || stopRequested {
                    recordFailure(job: prepared.job, error: CompressionFailure.cancelled)
                    continue
                }
                do {
                    let createdIdentifier = try await library.savePhoto(
                        at: prepared.outputURL,
                        creationDate: prepared.item.creationDate,
                        coordinate: prepared.item.coordinate,
                        isFavorite: prepared.item.isFavorite,
                        sourceAssetIdentifier: prepared.item.id,
                        originalFilename: prepared.item.originalFilename,
                        pairedVideoURL: prepared.motionURL
                    )
                    savedOriginalIDs.append(prepared.item.id)
                    recordCompletion(
                        job: prepared.job,
                        outputBytes: prepared.outputBytes,
                        createdIdentifier: createdIdentifier
                    )
                } catch {
                    recordFailure(job: prepared.job, error: error)
                }
            }
            await deleteOriginalsIfRequested(identifiers: savedOriginalIDs, options: options)
        }
    }

    private nonisolated static func preparePhoto(
        job: CompressionJob,
        item: MediaItem,
        options: CompressionOptions,
        library: PhotoLibraryService,
        cancellation: CancellationBox,
        continuation: AsyncStream<CompressionEvent>.Continuation
    ) async -> PhotoPrepResult {
        if cancellation.isCancelled {
            return .failed(job, CompressionFailure.cancelled)
        }

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("hevc-output-\(UUID().uuidString)")
            .appendingPathExtension(options.effectiveImageFormat.fileExtension)

        var motionURL: URL?

        func cleanup() {
            try? FileManager.default.removeItem(at: outputURL)
            if let motionURL {
                try? FileManager.default.removeItem(at: motionURL)
            }
        }

        do {
            guard let image = await library.imageData(for: item.id) else {
                throw CompressionFailure.assetUnavailable
            }

            if cancellation.isCancelled { throw CompressionFailure.cancelled }

            if item.isLivePhoto && options.keepLivePhoto,
               let motion = await library.livePhotoMotionSource(for: item.id) {
                motionURL = motion.url
            }

            if cancellation.isCancelled { throw CompressionFailure.cancelled }

            let result = try ImageCompressor().compress(
                data: image.data,
                format: options.effectiveImageFormat,
                quality: options.imageQuality,
                maxPixelSize: options.maxImagePixel,
                outputURL: outputURL
            )

            if cancellation.isCancelled { throw CompressionFailure.cancelled }

            continuation.yield(.jobVerifying(assetIdentifier: item.id))
            _ = try CompressionVerifier.verifyPhoto(at: outputURL, sourceBytes: job.sourceBytes)

            if cancellation.isCancelled { throw CompressionFailure.cancelled }

            return .ready(
                PreparedPhoto(
                    job: job,
                    item: item,
                    outputURL: outputURL,
                    outputBytes: result.outputByteCount,
                    motionURL: motionURL
                )
            )
        } catch {
            cleanup()
            return .failed(job, error)
        }
    }

    private func recordCompletion(
        job: CompressionJob,
        outputBytes: Int64,
        createdIdentifier: String?
    ) {
        var finished = job
        finished.outputByteCount = outputBytes
        finished.outputIdentifier = createdIdentifier
        finished.phase = .completed(savedBytes: max(0, finished.sourceBytes - outputBytes))
        finished.updatedAt = .now
        stats.record(finished)
        continuation.yield(.jobCompleted(finished))
    }

    private func recordFailure(job: CompressionJob, error: any Error) {
        var finished = job
        finished.updatedAt = .now
        if let failure = error as? CompressionFailure, failure.keepsOriginal {
            finished.phase = .keptOriginal
            stats.record(finished)
            continuation.yield(.jobCompleted(finished))
        } else if let failure = error as? CompressionFailure {
            finished.phase = .failed(failure)
            stats.record(finished)
            continuation.yield(.jobFailed(finished))
        } else if error is CancellationError {
            finished.phase = .cancelled
            stats.record(finished)
            continuation.yield(.jobFailed(finished))
        } else {
            finished.phase = .failed(.encodingFailed(error.localizedDescription))
            stats.record(finished)
            continuation.yield(.jobFailed(finished))
        }
    }

    private func runVideo(
        job: CompressionJob,
        options: CompressionOptions,
        cancellation: CancellationBox
    ) async throws -> JobOutcome {
        let item: MediaItem
        if let cached = itemCache[job.assetIdentifier] {
            item = cached
        } else if let fetched = await library.fetchItem(identifier: job.assetIdentifier) {
            itemCache[job.assetIdentifier] = fetched
            item = fetched
        } else {
            throw CompressionFailure.assetUnavailable
        }

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("hevc-output-\(UUID().uuidString)")
            .appendingPathExtension("mov")

        defer {
            try? FileManager.default.removeItem(at: outputURL)
        }

        guard let source = await library.videoAsset(for: item.id) else {
            throw CompressionFailure.assetUnavailable
        }
        defer {
            source.cleanup()
        }

        let result = try await VideoCompressor().compress(
            source: source,
            outputURL: outputURL,
            quality: options.videoQuality,
            creationDate: item.creationDate,
            coordinate: item.coordinate,
            maxLongEdge: options.maxLongEdge,
            maxFrameRate: options.maxFrameRate,
            cancellation: cancellation,
            progress: { [continuation, assetIdentifier = item.id] fraction in
                continuation.yield(.progress(assetIdentifier: assetIdentifier, fraction: fraction))
            }
        )

        if cancellation.isCancelled { throw CompressionFailure.cancelled }

        continuation.yield(.jobVerifying(assetIdentifier: item.id))
        _ = try await CompressionVerifier.verifyVideo(
            at: outputURL,
            sourceBytes: job.sourceBytes,
            expectsAudio: item.hasAudio
        )

        if cancellation.isCancelled { throw CompressionFailure.cancelled }

        let createdIdentifier = try await library.saveVideo(
            at: outputURL,
            creationDate: item.creationDate,
            coordinate: item.coordinate,
            isFavorite: item.isFavorite,
            sourceAssetIdentifier: item.id,
            originalFilename: item.originalFilename
        )
        await deleteOriginalsIfRequested(identifiers: [item.id], options: options)
        return JobOutcome(
            outputBytes: result.outputByteCount,
            createdIdentifier: createdIdentifier
        )
    }

    private func deleteOriginalsIfRequested(identifiers: [String], options: CompressionOptions) async {
        guard !identifiers.isEmpty, options.replaceOriginals, options.originalsDeletionApproved else { return }
        do {
            try await library.deleteAssets(identifiers: identifiers)
        } catch {
            Self.logger.error("Original deletion failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func waitForThermalRecovery() async {
        guard ProcessInfo.processInfo.thermalState == .critical else { return }

        continuation.yield(.queuePaused(.thermal))
        let deadline = Date.now.addingTimeInterval(180)
        while !stopRequested, Date.now < deadline {
            if ProcessInfo.processInfo.thermalState != .critical { break }
            let sleepTask = Task {
                _ = try? await Task.sleep(for: .seconds(5))
            }
            thermalWaitTask = sleepTask
            await sleepTask.value
            thermalWaitTask = nil
        }
        if !stopRequested {
            continuation.yield(.queueResumed)
        }
    }
}
