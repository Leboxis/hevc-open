import Foundation
import os

actor CompressionQueueActor {
    private static let logger = Logger(
        subsystem: "com.leboxis.hevcutopen",
        category: "CompressionQueue"
    )

    nonisolated let events: AsyncStream<CompressionEvent>

    private struct JobOutcome {
        let outputBytes: Int64
        let createdIdentifier: String?
    }

    private let library: PhotoLibraryService
    private let continuation: AsyncStream<CompressionEvent>.Continuation
    private var pending: [CompressionJob] = []
    private var current: CompressionJob?
    private var itemCache: [String: MediaItem] = [:]
    private var stats = CompressionStats()
    private var isRunning = false
    private var stopRequested = false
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
        isRunning = true
        continuation.yield(.queueStarted(total: pending.count))
        Task { await self.processQueue(options: options) }
        return true
    }

    func stop() {
        stopRequested = true
        pending.removeAll()
        thermalWaitTask?.cancel()
        thermalWaitTask = nil
        currentCancellation?.cancel()
    }

    func resume() {
        guard !isRunning, !pending.isEmpty, let options = lastOptions else { return }
        isRunning = true
        stopRequested = false
        Task { await self.processQueue(options: options) }
    }

    private func processQueue(options: CompressionOptions) async {
        defer {
            isRunning = false
            current = nil
            currentCancellation = nil
            stats.finish()
            continuation.yield(.queueFinished(stats))
        }

        while !pending.isEmpty, !stopRequested {
            await waitForThermalRecovery()
            if stopRequested { break }

            var job = pending.removeFirst()
            current = job
            let cancellation = CancellationBox()
            currentCancellation = cancellation
            job.phase = .preparing
            job.updatedAt = .now
            continuation.yield(.jobStarted(job))

            do {
                let outcome = try await run(job: job, options: options, cancellation: cancellation)
                job.outputByteCount = outcome.outputBytes
                job.outputIdentifier = outcome.createdIdentifier
                job.phase = .completed(savedBytes: max(0, job.sourceBytes - outcome.outputBytes))
                job.updatedAt = .now
                stats.record(job)
                continuation.yield(.jobCompleted(job))
            } catch let failure as CompressionFailure where failure.keepsOriginal {
                job.phase = .keptOriginal
                job.updatedAt = .now
                stats.record(job)
                continuation.yield(.jobCompleted(job))
            } catch let failure as CompressionFailure {
                job.phase = .failed(failure)
                job.updatedAt = .now
                stats.record(job)
                continuation.yield(.jobFailed(job))
            } catch is CancellationError {
                job.phase = .cancelled
                job.updatedAt = .now
                stats.record(job)
                continuation.yield(.jobFailed(job))
            } catch {
                job.phase = .failed(.encodingFailed(error.localizedDescription))
                job.updatedAt = .now
                stats.record(job)
                continuation.yield(.jobFailed(job))
            }

            current = nil
            currentCancellation = nil
        }
    }

    private func run(
        job: CompressionJob,
        options: CompressionOptions,
        cancellation: CancellationBox
    ) async throws -> JobOutcome {
        guard let item = itemCache[job.assetIdentifier] else {
            if let fetched = await library.fetchItem(identifier: job.assetIdentifier) {
                itemCache[job.assetIdentifier] = fetched
                return try await run(
                    job: job,
                    item: fetched,
                    options: options,
                    cancellation: cancellation
                )
            }
            throw CompressionFailure.assetUnavailable
        }

        return try await run(
            job: job,
            item: item,
            options: options,
            cancellation: cancellation
        )
    }

    private func run(
        job: CompressionJob,
        item: MediaItem,
        options: CompressionOptions,
        cancellation: CancellationBox
    ) async throws -> JobOutcome {
        let fileExtension = item.kind == .video ? "mov" : options.effectiveImageFormat.fileExtension
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("hevc-output-\(UUID().uuidString)")
            .appendingPathExtension(fileExtension)

        defer {
            try? FileManager.default.removeItem(at: outputURL)
        }

        switch item.kind {
        case .video:
            guard let source = await library.videoSource(for: item.id) else {
                throw CompressionFailure.assetUnavailable
            }
            defer {
                if source.isTemporary {
                    try? FileManager.default.removeItem(at: source.url)
                }
            }

            let result = try await VideoCompressor().compress(
                sourceURL: source.url,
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
            await deleteOriginalIfRequested(item: item, options: options)
            return JobOutcome(
                outputBytes: result.outputByteCount,
                createdIdentifier: createdIdentifier
            )

        case .photo:
            guard let image = await library.imageData(for: item.id) else {
                throw CompressionFailure.assetUnavailable
            }

            let motion = item.isLivePhoto && options.keepLivePhoto
                ? await library.livePhotoMotionSource(for: item.id)
                : nil
            defer {
                if let motion, motion.isTemporary {
                    try? FileManager.default.removeItem(at: motion.url)
                }
            }

            let data = image.data
            let format = options.effectiveImageFormat
            let quality = options.imageQuality
            let targetURL = outputURL

            let result = try await Task.detached(priority: .userInitiated) {
                try ImageCompressor().compress(
                    data: data,
                    format: format,
                    quality: quality,
                    maxPixelSize: options.maxImagePixel,
                    outputURL: targetURL
                )
            }.value

            if cancellation.isCancelled { throw CompressionFailure.cancelled }

            continuation.yield(.jobVerifying(assetIdentifier: item.id))
            _ = try CompressionVerifier.verifyPhoto(at: outputURL, sourceBytes: job.sourceBytes)

            if cancellation.isCancelled { throw CompressionFailure.cancelled }

            let createdIdentifier = try await library.savePhoto(
                at: outputURL,
                creationDate: item.creationDate,
                coordinate: item.coordinate,
                isFavorite: item.isFavorite,
                sourceAssetIdentifier: item.id,
                originalFilename: item.originalFilename,
                pairedVideoURL: motion?.url
            )
            await deleteOriginalIfRequested(item: item, options: options)
            return JobOutcome(
                outputBytes: result.outputByteCount,
                createdIdentifier: createdIdentifier
            )
        }
    }

    private func deleteOriginalIfRequested(item: MediaItem, options: CompressionOptions) async {
        guard options.replaceOriginals, options.originalsDeletionApproved else { return }
        do {
            try await library.deleteAssets(identifiers: [item.id])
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
