import Foundation

enum DuplicateKind: String, Sendable, Codable {
    case exact
    case similar

    var displayName: String {
        switch self {
        case .exact: "Copies identiques"
        case .similar: "Éléments similaires"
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
        switch kind {
        case .exact: "\(items.count) copies identiques"
        case .similar: "\(items.count) éléments similaires"
        }
    }
}