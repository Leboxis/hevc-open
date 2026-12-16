import SwiftUI

enum ClutterCategory: String, CaseIterable, Identifiable {
    case all
    case screenshots
    case recordings
    case social
    case messaging
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "Tout"
        case .screenshots: "Captures d'écran"
        case .recordings: "Enregistrements"
        case .social: "Social"
        case .messaging: "Messagerie"
        case .other: "Autres"
        }
    }

    var icon: String {
        switch self {
        case .all: ""
        case .screenshots: "rectangle.dashed"
        case .recordings: "record.circle"
        case .social: "person.2.fill"
        case .messaging: "message.fill"
        case .other: "square.grid.2x2"
        }
    }
}

struct ClutterView: View {
    let onClose: () -> Void

    @Environment(LibraryStore.self) private var store

    @State private var category: ClutterCategory = .all
    @State private var selectedIDs: Set<String> = []
    @State private var sortOrder: MediaSortOrder = .newest
    @State private var inspectedItem: MediaItem?
    @State private var showDeleteConfirmation = false

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    private var allClutterItems: [MediaItem] {
        let shots = store.items.filter(\.isScreenshot)
        return shots.isEmpty ? store.items : shots
    }

    private func items(for cat: ClutterCategory) -> [MediaItem] {
        switch cat {
        case .all:
            return allClutterItems
        case .screenshots:
            return store.items.filter(\.isScreenshot)
        case .recordings:
            return store.items.filter { $0.isVideo && ($0.originalFilename?.localizedCaseInsensitiveContains("RPReplay") == true || $0.originalFilename?.localizedCaseInsensitiveContains("Screen") == true) }
        case .social:
            return allClutterItems.filter { !$0.isVideo && $0.pixelWidth == $0.pixelHeight }
        case .messaging:
            return allClutterItems.filter { !$0.isVideo && $0.byteCount < 800_000 }
        case .other:
            return allClutterItems.filter { $0.byteCount >= 800_000 }
        }
    }

    private var visibleItems: [MediaItem] {
        sortOrder.sorted(items(for: category), options: store.compressionOptions)
    }

    private var totalBytes: Int64 {
        allClutterItems.reduce(Int64(0)) { $0 + $1.byteCount }
    }

    private var visibleBytes: Int64 {
        visibleItems.reduce(Int64(0)) { $0 + $1.byteCount }
    }

    private var selectedBytes: Int64 {
        store.items
            .filter { selectedIDs.contains($0.id) }
            .reduce(Int64(0)) { $0 + $1.byteCount }
    }

    private var allVisibleSelected: Bool {
        !visibleItems.isEmpty && visibleItems.allSatisfy { selectedIDs.contains($0.id) }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Encombrement")
                            .font(.system(size: 34, weight: .bold))
                            .tracking(-0.6)
                            .foregroundStyle(.white)
                        Text("\(bytes(totalBytes)) libérables · \(allClutterItems.count.formatted()) éléments")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .padding(.horizontal, 16)

                    categoryPills

                    if visibleItems.isEmpty {
                        emptyState
                            .padding(.horizontal, 16)
                    } else {
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(visibleItems) { item in
                                clutterTile(item)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 110)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !visibleItems.isEmpty {
                selectionBar
            }
        }
        .sheet(item: $inspectedItem) { item in
            MediaDetailsSheet(item: item)
        }
        .confirmationDialog(
            "Supprimer les éléments sélectionnés ?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Supprimer \(selectedIDs.count) éléments", role: .destructive) {
                let ids = Array(selectedIDs)
                selectedIDs.removeAll()
                Task { await store.deleteItems(identifiers: ids) }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Ils rejoignent Supprimés récemment pendant 30 jours.")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            CircleIconButton(systemName: "chevron.left", size: 40, action: onClose)

            if !selectedIDs.isEmpty {
                CircleIconButton(systemName: "xmark", size: 40) {
                    selectedIDs.removeAll()
                }
            }

            Spacer(minLength: 6)

            Menu {
                Section("Trier") {
                    Picker("Trier", selection: $sortOrder) {
                        ForEach(MediaSortOrder.allCases) { order in
                            Label(order.label, systemImage: order.icon).tag(order)
                        }
                    }
                    .pickerStyle(.inline)
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Theme.surfaceElevated, in: Circle())
                    .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var categoryPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ClutterCategory.allCases) { cat in
                    let isSelected = category == cat
                    let catBytes = items(for: cat).reduce(Int64(0)) { $0 + $1.byteCount }
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            category = cat
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if !cat.icon.isEmpty {
                                Image(systemName: cat.icon)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(isSelected ? Theme.green : Theme.purple)
                            }
                            Text(cat.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            if cat != .all {
                                Text(bytes(catBytes))
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.secondaryText)
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(
                            isSelected ? Color(hex: 0x3D5E46) : Theme.surfaceElevated,
                            in: Capsule()
                        )
                        .overlay(Capsule().stroke(isSelected ? Theme.green.opacity(0.6) : Theme.stroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func clutterTile(_ item: MediaItem) -> some View {
        let isSelected = selectedIDs.contains(item.id)
        return ClutterGridTile(
            itemID: item.id,
            isSelected: isSelected,
            onInspect: { inspectedItem = item },
            onToggle: {
                if isSelected {
                    selectedIDs.remove(item.id)
                } else {
                    selectedIDs.insert(item.id)
                }
            }
        )
        .equatable()
    }

    private var selectionBar: some View {
        let hasSelection = !selectedIDs.isEmpty

        return HStack(spacing: 12) {
            if hasSelection, let thumbID = selectedIDs.first {
                MediaThumbnail(identifier: thumbID, targetSize: CGSize(width: 90, height: 90))
                    .frame(width: 38, height: 38)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.06), in: Circle())
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(hasSelection ? "\(selectedIDs.count) sélectionnés" : "\(visibleItems.count.formatted()) éléments")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text("Libère \(bytes(hasSelection ? selectedBytes : visibleBytes))")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondaryText)
            }

            Spacer(minLength: 8)

            if hasSelection {
                Button {
                    showDeleteConfirmation = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Supprimer")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Theme.coral, in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    if allVisibleSelected {
                        selectedIDs.removeAll()
                    } else {
                        selectedIDs = Set(visibleItems.map(\.id))
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                        Text("Tout sél...")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Color(hex: 0x3D5E46), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.surfaceElevated, in: Capsule())
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Theme.secondaryText)
            Text("Aucun encombrement détecté")
                .font(.headline)
                .foregroundStyle(.white)
            Text("Cette catégorie est vide pour le moment.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .surfaceCard()
    }

    private func bytes(_ value: Int64) -> String {
        value.formatted(.byteCount(style: .file))
    }
}

private struct ClutterGridTile: View, Equatable {
    let itemID: String
    let isSelected: Bool
    let onInspect: () -> Void
    let onToggle: () -> Void

    nonisolated static func == (lhs: ClutterGridTile, rhs: ClutterGridTile) -> Bool {
        lhs.itemID == rhs.itemID && lhs.isSelected == rhs.isSelected
    }

    var body: some View {
        ZStack {
            MediaThumbnail(identifier: itemID, targetSize: CGSize(width: 260, height: 260))
                .frame(maxWidth: .infinity)
                .frame(height: 116)
                .clipped()

            if isSelected {
                Color.black.opacity(0.35)
            }

            VStack {
                HStack {
                    Spacer()
                    Button(action: onInspect) {
                        Image(systemName: "info")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(.black.opacity(0.5), in: Circle())
                            .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                HStack {
                    if isSelected {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(Theme.red, in: Circle())
                    }
                    Spacer()
                }
            }
            .padding(6)
        }
        .frame(height: 116)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? Theme.red : Theme.stroke, lineWidth: isSelected ? 2 : 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
    }
}
