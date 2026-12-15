import Foundation

enum DuplicateKind: String, Sendable, Codable {
    case exact
    case similar

    var displayName: String {
        switch self {
        case .exact: "Exact duplicates"
        case .similar: "Similar media"
        }
    }
}

struct DuplicateGroup: Identifiable, Hashable, Sendable {
    let id: UUID
    let kind: DuplicateKind
    let items: [MediaItem]
    let potentialSavingsBytes: Int64

    init(
        id: UUID = UUID(),
        kind: DuplicateKind,
        items: [MediaItem],
        potentialSavingsBytes: Int64
    ) {
        self.id = id
        self.kind = kind
        self.items = items
        self.potentialSavingsBytes = potentialSavingsBytes
    }

    var savingsLabel: String {
        potentialSavingsBytes.formatted(.byteCount(style: .file))
    }

    var defaultSelection: Set<String> {
        Set(items.dropFirst().map(\.id))
    }

    var title: String {
        "\(items.count) \(kind == .exact ? "identical files" : "similar items")"
    }
}
