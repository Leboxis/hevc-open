import Foundation

struct CompressionStats: Sendable, Equatable {
    private(set) var completedCount = 0
    private(set) var keptCount = 0
    private(set) var failedCount = 0
    private(set) var cancelledCount = 0
    private(set) var sourceBytes: Int64 = 0
    private(set) var outputBytes: Int64 = 0
    private(set) var startedAt: Date?
    private(set) var finishedAt: Date?

    var savedBytes: Int64 { max(0, sourceBytes - outputBytes) }

    var savingsFraction: Double {
        guard sourceBytes > 0 else { return 0 }
        return Double(savedBytes) / Double(sourceBytes)
    }

    var isRunning: Bool { startedAt != nil && finishedAt == nil }

    mutating func start(at date: Date = .now) {
        startedAt = date
        finishedAt = nil
    }

    mutating func record(_ job: CompressionJob) {
        switch job.phase {
        case .completed(let savedBytes):
            completedCount += 1
            sourceBytes += job.sourceBytes
            outputBytes += max(0, job.sourceBytes - savedBytes)
        case .keptOriginal:
            keptCount += 1
        case .failed:
            failedCount += 1
        case .cancelled:
            cancelledCount += 1
        case .queued, .preparing, .compressing, .verifying:
            break
        }
    }

    mutating func finish(at date: Date = .now) {
        finishedAt = date
    }
}

struct LibrarySummary: Sendable, Equatable {
    let itemCount: Int
    let videoCount: Int
    let photoCount: Int
    let totalBytes: Int64
    let potentialSavingsBytes: Int64

    init(
        itemCount: Int,
        videoCount: Int,
        photoCount: Int,
        totalBytes: Int64,
        potentialSavingsBytes: Int64
    ) {
        self.itemCount = itemCount
        self.videoCount = videoCount
        self.photoCount = photoCount
        self.totalBytes = totalBytes
        self.potentialSavingsBytes = potentialSavingsBytes
    }

    init(items: [MediaItem], options: CompressionOptions) {
        var videos = 0
        var photos = 0
        var total: Int64 = 0
        var savings: Int64 = 0

        for item in items {
            switch item.kind {
            case .video: videos += 1
            case .photo: photos += 1
            }
            total += item.byteCount
            savings += options.estimate(for: item).savingsBytes
        }

        itemCount = items.count
        videoCount = videos
        photoCount = photos
        totalBytes = total
        potentialSavingsBytes = savings
    }

    var potentialSavingsLabel: String {
        potentialSavingsBytes.formatted(.byteCount(style: .file))
    }
}
