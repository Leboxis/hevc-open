import Foundation
import Observation
import Photos
import SwiftUI

@MainActor
@Observable
final class LibraryStore {
    private enum Keys {
        static let preset = "hevc.presetID"
        static let quality = "hevc.quality"
        static let replaceOriginals = "hevc.replaceOriginals"
        static let imageFormat = "hevc.imageFormat"
        static let videoSettings = "hevc.videoSettings"
        static let photoSettings = "hevc.photoSettings"
        static let lifetimeSaved = "hevc.lifetimeSaved"
        static let handled = "hevc.handledIdentifiers"
    }

    var authorization: PhotoAuthorization = .notDetermined
    var items: [MediaItem] = [] {
        didSet { itemsRevision &+= 1 }
    }
    var preset: CompressionPreset {
        didSet { UserDefaults.standard.set(preset.id, forKey: Keys.preset) }
    }
    var quality: Double {
        didSet { UserDefaults.standard.set(quality, forKey: Keys.quality) }
    }
    var replaceOriginals: Bool {
        didSet { UserDefaults.standard.set(replaceOriginals, forKey: Keys.replaceOriginals) }
    }
    var imageFormat: ImageFormat {
        didSet { UserDefaults.standard.set(imageFormat.rawValue, forKey: Keys.imageFormat) }
    }
    var videoSettings: VideoCompressionSettings {
        didSet { Self.persist(videoSettings, forKey: Keys.videoSettings) }
    }
    var photoSettings: PhotoCompressionSettings {
        didSet { Self.persist(photoSettings, forKey: Keys.photoSettings) }
    }
    var lifetimeSavedBytes: Int64 {
        didSet { UserDefaults.standard.set(lifetimeSavedBytes, forKey: Keys.lifetimeSaved) }
    }
    var handledIdentifiers: Set<String> {
        didSet {
            handledRevision &+= 1
            scheduleHandledPersistence()
        }
    }

    var sortOrder: MediaSortOrder = .largest {
        didSet {
            if sortOrder == .random {
                sortSeed &+= 1
            }
        }
    }
    private var sortSeed = 0
    var filter = MediaFilter()
    var albumIdentifiers: Set<String>?
    var availableAlbums: [MediaAlbum] = []
    var isLoading = false
    var loadedCount = 0
    var scanTotal = 0
    var lastSyncDate: Date?
    var errorMessage: String?

    var activeJobs: [String: CompressionJob] = [:]
    var currentJob: CompressionJob?
    var queuePhase: QueuePhase = .idle
    var queueTotal = 0
    var stats = CompressionStats()
    var failedJobs: [CompressionJob] = []
    var showSummary = false
    var dismissedOriginalIDs: Set<String> = []

    var pendingDeleteOriginals: [MediaItem] {
        let dismissed = dismissedOriginalIDs
        return items.filter { item in
            guard !dismissed.contains(item.id) else { return false }
            guard let job = activeJobs[item.id] else { return false }
            guard case .completed = job.phase else { return false }
            return true
        }
    }

    var duplicates: [DuplicateGroup] = []
    var selectedDuplicateIDs: Set<String> = []
    var isScanningDuplicates = false
    var duplicateProgress = 0.0
    var hasScannedDuplicates = false

    private let library = AppServices.library
    private let queue = AppServices.queue
    private let duplicatesDetector = AppServices.duplicates
    @ObservationIgnored private var eventTask: Task<Void, Never>?
    @ObservationIgnored private var enrichmentTask: Task<Void, Never>?
    @ObservationIgnored private var handledPersistenceTask: Task<Void, Never>?
    @ObservationIgnored private var isReloading = false

    @ObservationIgnored private var itemsRevision = 0
    @ObservationIgnored private var handledRevision = 0
    @ObservationIgnored private var estimateCache: [String: CompressionEstimate] = [:]
    @ObservationIgnored private var estimateCacheRevision = -1
    @ObservationIgnored private var estimateCacheOptions: CompressionOptions?
    @ObservationIgnored private var summaryCache: LibrarySummary?
    @ObservationIgnored private var summaryCacheRevision = -1
    @ObservationIgnored private var summaryCacheOptions: CompressionOptions?
    @ObservationIgnored private var visibleCache: [MediaItem] = []
    @ObservationIgnored private var visibleCacheKey: VisibleKey?

    private struct VisibleKey: Equatable {
        let itemsRevision: Int
        let handledRevision: Int
        let order: MediaSortOrder
        let seed: Int
        let filter: MediaFilter
        let albums: Set<String>?
        let options: CompressionOptions
    }

    init() {
        let savedPreset = UserDefaults.standard.string(forKey: Keys.preset) ?? ""
        let initialPreset = CompressionPreset.preset(id: savedPreset) ?? .defaultPreset
        let savedQuality = UserDefaults.standard.object(forKey: Keys.quality) as? Double

        preset = initialPreset
        quality = min(max(savedQuality ?? initialPreset.defaultQuality, 0.35), 0.9)
        replaceOriginals = UserDefaults.standard.bool(forKey: Keys.replaceOriginals)
        let savedFormat = ImageFormat(rawValue: UserDefaults.standard.string(forKey: Keys.imageFormat) ?? "heic") ?? .heic
        imageFormat = savedFormat.isAvailable ? savedFormat : .heic
        videoSettings = Self.restore(VideoCompressionSettings.self, forKey: Keys.videoSettings)
            ?? VideoCompressionSettings()
        var restoredPhotoSettings = Self.restore(PhotoCompressionSettings.self, forKey: Keys.photoSettings)
            ?? PhotoCompressionSettings()
        if !restoredPhotoSettings.format.isAvailable {
            restoredPhotoSettings.format = .heic
        }
        photoSettings = restoredPhotoSettings
        lifetimeSavedBytes = UserDefaults.standard.object(forKey: Keys.lifetimeSaved) as? Int64 ?? 0
        handledIdentifiers = Set(UserDefaults.standard.stringArray(forKey: Keys.handled) ?? [])
        eventTask = nil
        eventTask = Task { [weak self] in
            await self?.observeEvents()
        }
    }

    var imageQuality: Double {
        CompressionPreset.imageCompressionQuality(for: photoSettings.level.quality)
    }

    var compressionOptions: CompressionOptions {
        CompressionOptions(
            preset: preset,
            videoQuality: videoSettings.level.quality,
            imageQuality: imageQuality,
            imageFormat: photoSettings.format,
            maxLongEdge: videoSettings.maxLongEdge,
            maxFrameRate: videoSettings.maxFrameRate,
            maxImagePixel: photoSettings.maxPixelSize,
            keepLivePhoto: photoSettings.keepLivePhoto
        )
    }

    var isCustomQuality: Bool {
        abs(quality - preset.defaultQuality) > 0.02
    }

    var summary: LibrarySummary {
        let currentItems = items
        let options = compressionOptions
        if summaryCacheRevision == itemsRevision,
           summaryCacheOptions == options,
           let summaryCache {
            return summaryCache
        }
        let built = summary(for: currentItems)
        summaryCache = built
        summaryCacheRevision = itemsRevision
        summaryCacheOptions = options
        return built
    }

    func summary(for subset: [MediaItem]) -> LibrarySummary {
        var videos = 0
        var photos = 0
        var total: Int64 = 0
        var savings: Int64 = 0

        for item in subset {
            switch item.kind {
            case .video: videos += 1
            case .photo: photos += 1
            }
            total += item.byteCount
            savings += estimate(for: item).savingsBytes
        }

        return LibrarySummary(
            itemCount: subset.count,
            videoCount: videos,
            photoCount: photos,
            totalBytes: total,
            potentialSavingsBytes: savings
        )
    }

    var visibleItems: [MediaItem] {
        let currentItems = items
        let handled = handledIdentifiers
        let key = VisibleKey(
            itemsRevision: itemsRevision,
            handledRevision: handledRevision,
            order: sortOrder,
            seed: sortSeed,
            filter: filter,
            albums: albumIdentifiers,
            options: compressionOptions
        )
        if key == visibleCacheKey {
            return visibleCache
        }

        let filtered = currentItems.filter {
            !handled.contains($0.id)
                && filter.matches($0, albumIdentifiers: albumIdentifiers)
        }
        let sorted = sortOrder.sorted(filtered, options: compressionOptions, seed: sortSeed)
        visibleCache = sorted
        visibleCacheKey = key
        return sorted
    }

    var handledCount: Int { handledIdentifiers.count }

    func markHandled(_ item: MediaItem) {
        handledIdentifiers.insert(item.id)
    }

    func restoreHandledItems() {
        handledIdentifiers.removeAll()
    }

    var visibleSummary: LibrarySummary {
        summary(for: visibleItems)
    }

    var filteredCount: Int { visibleItems.count }

    func loadAlbums() async {
        guard authorization.canReadLibrary else { return }
        availableAlbums = await library.albums()
    }

    func selectAlbum(_ identifier: String?) async {
        filter.albumID = identifier
        guard let identifier else {
            albumIdentifiers = nil
            return
        }
        albumIdentifiers = await library.identifiers(inAlbum: identifier)
    }

    func resetFilter() async {
        filter = MediaFilter()
        albumIdentifiers = nil
    }

    var hasNoMatch: Bool { !items.isEmpty && visibleItems.isEmpty }

    var previewVideo: MediaItem? {
        items.filter(\.isVideo).max { $0.byteCount < $1.byteCount }
    }

    func estimate(for item: MediaItem) -> CompressionEstimate {
        let options = compressionOptions
        if estimateCacheRevision != itemsRevision || estimateCacheOptions != options {
            estimateCache.removeAll(keepingCapacity: true)
            estimateCacheRevision = itemsRevision
            estimateCacheOptions = options
        }
        if let cached = estimateCache[item.id] {
            return cached
        }
        let value = options.estimate(for: item)
        estimateCache[item.id] = value
        return value
    }

    func selectVideoLevel(_ level: CompressionLevel) {
        videoSettings.level = level
        setQuality(level.quality)
    }

    func selectPhotoLevel(_ level: CompressionLevel) {
        photoSettings.level = level
        setQuality(level.quality)
    }

    func resetCompressionDefaults() {
        videoSettings = VideoCompressionSettings()
        photoSettings = PhotoCompressionSettings()
        imageFormat = .heic
        selectPreset(.defaultPreset)
    }

    func selectPreset(_ newPreset: CompressionPreset) {
        preset = newPreset
        quality = newPreset.defaultQuality
    }

    func setQuality(_ newValue: Double) {
        let stepped = (newValue / 0.05).rounded() * 0.05
        let clamped = min(max(stepped, 0.35), 0.9)
        quality = clamped
        preset = CompressionPreset.closest(to: clamped)
    }

    var isCompressing: Bool {
        switch queuePhase {
        case .running, .paused: true
        case .idle, .finished: false
        }
    }

    var currentProgress: Double {
        guard queueTotal > 1 else {
            return currentJob?.phase.progress ?? 0
        }
        let sum = activeJobs.values.reduce(0.0) { partial, job in
            partial + job.phase.progress
        }
        return min(max(sum / Double(queueTotal), 0), 1)
    }

    var currentItem: MediaItem? {
        guard let currentJob else { return nil }
        return items.first { $0.id == currentJob.assetIdentifier }
    }

    var duplicateSavings: Int64 {
        duplicates.reduce(Int64(0)) { $0 + $1.potentialSavingsBytes }
    }

    func bootstrap() async {
        guard !isReloading else { return }
        authorization = library.authorizationStatus()
        guard authorization.canReadLibrary else { return }

        if items.isEmpty {
            let service = library
            let cached = await Task.detached(priority: .userInitiated) {
                service.loadCachedItems()
            }.value
            if !cached.isEmpty {
                items = cached
                refreshDerivedStats()
            }
            await reload(showLoadingOverlay: items.isEmpty)
        } else {
            await reload(showLoadingOverlay: false)
        }
    }

    func requestAccess() async {
        authorization = await library.requestAuthorization()
        if authorization.canReadLibrary {
            await reload(showLoadingOverlay: items.isEmpty)
        }
    }

    func reload(showLoadingOverlay: Bool = true) async {
        guard authorization.canReadLibrary, !isReloading else { return }
        isReloading = true
        if showLoadingOverlay {
            isLoading = true
        }
        loadedCount = 0
        scanTotal = 0

        let cachedByID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let fetched = await library.fetchItems(cachedByID: cachedByID) { [weak self] loaded, total in
            Task { @MainActor in
                self?.loadedCount = loaded
                self?.scanTotal = total
            }
        }

        items = fetched
        isLoading = false
        isReloading = false
        lastSyncDate = .now
        refreshDerivedStats()
        library.saveCachedItems(fetched)
        startBackgroundVideoEnrichment(for: fetched)
    }

    private(set) var photoCount: Int = 0
    private(set) var videoCount: Int = 0
    private(set) var availableDeviceStorageBytes: Int64 = 0

    func refreshDerivedStats() {
        var photos = 0
        var videos = 0
        for item in items {
            if item.isVideo { videos += 1 } else { photos += 1 }
        }
        photoCount = photos
        videoCount = videos

        let homeURL = URL(fileURLWithPath: NSHomeDirectory())
        if let values = try? homeURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let capacity = values.volumeAvailableCapacityForImportantUsage {
            availableDeviceStorageBytes = capacity
        }
    }

    func reshuffleRandomOrder() {
        sortSeed &+= 1
        if sortOrder == .random {
            sortOrder = .random
        }
    }

    func clearAllLocalData() {
        handledIdentifiers.removeAll()
        dismissedOriginalIDs.removeAll()
        duplicates.removeAll()
        selectedDuplicateIDs.removeAll()
        hasScannedDuplicates = false
        filter = MediaFilter()
        albumIdentifiers = nil
        resetCompressionDefaults()
    }

    func deleteItems(identifiers: [String]) async {
        guard !identifiers.isEmpty else { return }
        let idSet = Set(identifiers)
        do {
            try await library.deleteAssets(identifiers: identifiers)
            items.removeAll { idSet.contains($0.id) }
            dismissedOriginalIDs.subtract(idSet)
            handledIdentifiers.subtract(idSet)
            await reload(showLoadingOverlay: false)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startBackgroundVideoEnrichment(for snapshot: [MediaItem]) {
        enrichmentTask?.cancel()
        let library = self.library
        let onBatch: @Sendable ([MediaItem]) -> Void = { [weak self] batch in
            Task { @MainActor in
                self?.applyEnrichedBatch(batch)
            }
        }
        enrichmentTask = Task { [weak self] in
            await library.enrichVideoMetadata(for: snapshot, onBatch: onBatch)
            guard !Task.isCancelled, let self else { return }
            self.library.saveCachedItems(self.items)
        }
    }

    private func applyEnrichedBatch(_ batch: [MediaItem]) {
        guard !batch.isEmpty else { return }
        let updates = Dictionary(batch.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        var didChange = false
        for index in items.indices {
            if let updated = updates[items[index].id] {
                items[index] = updated
                didChange = true
            }
        }
        if didChange {
            library.saveCachedItems(items)
        }
    }

    func startCompression(
        deleteOriginalsApproved: Bool,
        items selectedItems: [MediaItem]? = nil,
        allowZeroSavings: Bool = false
    ) async {
        let base = selectedItems ?? visibleItems
        let candidates = base.filter { item in
            guard item.byteCount > 0, !item.isInCloud else { return false }
            if allowZeroSavings { return true }
            return estimate(for: item).hasSavings
        }

        guard !candidates.isEmpty else {
            errorMessage = allowZeroSavings
                ? "Cet élément est stocké dans iCloud ou n'a rien à gagner : il n'y a rien à compresser."
                : "Il ne reste rien à compresser avec ces réglages."
            return
        }

        let autoDeletesOriginals = replaceOriginals && deleteOriginalsApproved
        var options = compressionOptions
        options.replaceOriginals = replaceOriginals
        options.originalsDeletionApproved = autoDeletesOriginals

        let started = await queue.enqueue(items: candidates, options: options)
        if !started {
            errorMessage = "Une compression est déjà en cours."
        }
    }

    func stopCompression() async {
        await queue.stop()
    }

    func job(for identifier: String) -> CompressionJob? {
        activeJobs[identifier]
    }

    func scanDuplicates() async {
        guard !isScanningDuplicates else { return }
        guard items.count > 1 else {
            duplicates = []
            return
        }

        isScanningDuplicates = true
        duplicateProgress = 0

        let found = await duplicatesDetector.findDuplicates(in: items) { [weak self] fraction in
            Task { @MainActor [weak self] in
                self?.duplicateProgress = fraction
            }
        }

        duplicates = found
        selectedDuplicateIDs = Set(found.flatMap { $0.defaultSelection })
        isScanningDuplicates = false
        duplicateProgress = 1
        hasScannedDuplicates = true
    }

    func toggleDuplicateSelection(_ identifier: String) {
        if selectedDuplicateIDs.contains(identifier) {
            selectedDuplicateIDs.remove(identifier)
        } else {
            selectedDuplicateIDs.insert(identifier)
        }
    }

    func clearDuplicateSelection() {
        selectedDuplicateIDs.removeAll()
    }

    func deleteSelectedDuplicates() async {
        let identifiers = Array(selectedDuplicateIDs)
        guard !identifiers.isEmpty else { return }

        do {
            try await library.deleteAssets(identifiers: identifiers)
            duplicates = duplicates.compactMap { group in
                let remaining = group.items.filter { !selectedDuplicateIDs.contains($0.id) }
                guard remaining.count > 1 else { return nil }
                let savings = remaining.dropFirst().reduce(Int64(0)) { $0 + $1.byteCount }
                return DuplicateGroup(
                    id: group.id,
                    kind: group.kind,
                    items: remaining,
                    potentialSavingsBytes: savings
                )
            }
            selectedDuplicateIDs.removeAll()
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteItem(_ item: MediaItem) async {
        do {
            try await library.deleteAssets(identifiers: [item.id])
            items.removeAll { $0.id == item.id }
            dismissedOriginalIDs.remove(item.id)
            handledIdentifiers.remove(item.id)
            await reload(showLoadingOverlay: false)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func addToAlbum(_ albumID: String, item: MediaItem) async -> Bool {
        do {
            try await library.addAssets([item.id], toAlbum: albumID)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func createAlbum(named title: String, item: MediaItem) async {
        do {
            _ = try await library.createAlbum(named: title, assets: [item.id])
            await loadAlbums()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteOriginal(_ item: MediaItem) async {
        do {
            try await library.deleteAssets(identifiers: [item.id])
            dismissedOriginalIDs.insert(item.id)
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deletePendingOriginals() async {
        let identifiers = pendingDeleteOriginals.map(\.id)
        guard !identifiers.isEmpty else { return }

        do {
            try await library.deleteAssets(identifiers: identifiers)
            dismissedOriginalIDs.formUnion(identifiers)
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func dismissPendingDeleteOriginals() {
        dismissedOriginalIDs.formUnion(pendingDeleteOriginals.map(\.id))
    }

    func toggleFavorite(_ item: MediaItem) async {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        let newValue = !items[index].isFavorite

        do {
            try await library.setFavorite(identifiers: [item.id], isFavorite: newValue)
            items[index] = items[index].settingFavorite(newValue)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func scheduleHandledPersistence() {
        handledPersistenceTask?.cancel()
        handledPersistenceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard let self, !Task.isCancelled else { return }
            let capped = Array(self.handledIdentifiers.prefix(4_000))
            UserDefaults.standard.set(capped, forKey: Keys.handled)
        }
    }

    private static func restore<Value: Decodable>(_ type: Value.Type, forKey key: String) -> Value? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func persist<Value: Encodable>(_ value: Value, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func observeEvents() async {
        for await event in queue.events {
            switch event {
            case .queueStarted(let total):
                queueTotal = total
                queuePhase = .running(total: total)
                activeJobs = [:]
                currentJob = nil
                stats = CompressionStats()
                failedJobs = []
                dismissedOriginalIDs = []

            case .jobStarted(let job):
                activeJobs[job.assetIdentifier] = job
                currentJob = job

            case .progress(let identifier, let fraction):
                guard var job = activeJobs[identifier] else { continue }
                job.phase = .compressing(progress: fraction)
                job.updatedAt = .now
                activeJobs[identifier] = job
                if currentJob?.id == job.id {
                    currentJob = job
                }

            case .jobVerifying(let identifier):
                guard var job = activeJobs[identifier] else { continue }
                job.phase = .verifying
                job.updatedAt = .now
                activeJobs[identifier] = job
                if currentJob?.id == job.id {
                    currentJob = job
                }

            case .jobCompleted(let job):
                activeJobs[job.assetIdentifier] = job
                if currentJob?.id == job.id {
                    currentJob = activeJobs.values.first { !$0.phase.isTerminal }
                }
                if case .completed = job.phase {
                    handledIdentifiers.insert(job.assetIdentifier)
                    if let output = job.outputIdentifier {
                        handledIdentifiers.insert(output)
                    }
                }

            case .jobFailed(let job):
                activeJobs[job.assetIdentifier] = job
                if currentJob?.id == job.id {
                    currentJob = activeJobs.values.first { !$0.phase.isTerminal }
                }
                if !failedJobs.contains(where: { $0.assetIdentifier == job.assetIdentifier }) {
                    failedJobs.append(job)
                }

            case .queuePaused(let reason):
                queuePhase = .paused(reason)

            case .queueResumed:
                queuePhase = .running(total: queueTotal)

            case .queueFinished(let finalStats):
                stats = finalStats
                lifetimeSavedBytes += finalStats.savedBytes
                queuePhase = .finished
                currentJob = nil
                showSummary = finalStats.completedCount + finalStats.keptCount + finalStats.failedCount > 0
                Task { [weak self] in
                    await self?.reload(showLoadingOverlay: false)
                }
            }
        }
    }
}