import SwiftUI

enum DuplicateCategory: String, CaseIterable, Identifiable, Hashable {
    case exact
    case similar
    case nearDuplicates
    case bursts

    var id: String { rawValue }

    var label: String {
        switch self {
        case .exact: "Exact"
        case .similar: "Similaire"
        case .nearDuplicates: "Quasi identique"
        case .bursts: "Rafale"
        }
    }

    var icon: String {
        switch self {
        case .exact: "checkmark.circle.fill"
        case .similar: "square.on.square"
        case .nearDuplicates: "circle.dotted.circle"
        case .bursts: "square.stack.3d.down.right"
        }
    }
}

enum DuplicateSortOrder: String, CaseIterable, Identifiable, Sendable {
    case biggestSavings
    case newest
    case oldest
    case mostItems
    case highestConfidence

    var id: String { rawValue }

    var label: String {
        switch self {
        case .biggestSavings: "Plus d'économies"
        case .newest: "Plus récent"
        case .oldest: "Plus ancien"
        case .mostItems: "Plus d'éléments"
        case .highestConfidence: "Confiance la plus élevée"
        }
    }

    var icon: String {
        switch self {
        case .biggestSavings: "arrow.down.circle"
        case .newest: "clock"
        case .oldest: "clock.arrow.circlepath"
        case .mostItems: "square.stack"
        case .highestConfidence: "checkmark.seal"
        }
    }
}

struct DuplicatesView: View {
    var onClose: (() -> Void)? = nil

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var category: DuplicateCategory = .exact
    @State private var sortOrder: DuplicateSortOrder = .newest
    @State private var compareGroup: DuplicateGroup?
    @State private var showDeleteConfirmation = false

    private struct DuplicateBuckets {
        let exact: [DuplicateGroup]
        let similar: [DuplicateGroup]
        let near: [DuplicateGroup]
        let bursts: [DuplicateGroup]

        func groups(for category: DuplicateCategory) -> [DuplicateGroup] {
            switch category {
            case .exact: exact
            case .similar: similar
            case .nearDuplicates: near
            case .bursts: bursts
            }
        }

        func savings(for category: DuplicateCategory) -> Int64 {
            groups(for: category).reduce(Int64(0)) { $0 + $1.potentialSavingsBytes }
        }
    }

    private func makeBuckets() -> DuplicateBuckets {
        var exact: [DuplicateGroup] = []
        var similar: [DuplicateGroup] = []
        var near: [DuplicateGroup] = []
        var bursts: [DuplicateGroup] = []

        for group in store.duplicates {
            if Self.isBurst(group) {
                bursts.append(group)
            } else if group.kind == .exact {
                exact.append(group)
            } else if Self.hasUniformDimensions(group) {
                near.append(group)
            } else {
                similar.append(group)
            }
        }

        return DuplicateBuckets(exact: exact, similar: similar, near: near, bursts: bursts)
    }

    private func selectedBytes() -> Int64 {
        let idSet = store.selectedDuplicateIDs
        return store.items
            .filter { idSet.contains($0.id) }
            .reduce(Int64(0)) { $0 + $1.byteCount }
    }

    private var savingsLabel: String {
        store.duplicateSavings.formatted(.byteCount(style: .file))
    }

    var body: some View {
        let buckets = makeBuckets()
        let visible = Self.sorted(buckets.groups(for: category), by: sortOrder)

        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Doublons")
                            .font(.system(size: 34, weight: .bold))
                            .tracking(-0.6)
                            .foregroundStyle(.white)
                        Text("\(savingsLabel) libérables · \(store.duplicates.count) groupes")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .padding(.horizontal, 16)

                    categoryPills(buckets: buckets)

                    if store.isScanningDuplicates {
                        scanningCard
                            .padding(.horizontal, 16)
                    }

                    if visible.isEmpty, !store.isScanningDuplicates {
                        emptyCard
                            .padding(.horizontal, 16)
                    }

                    ForEach(visible) { group in
                        DuplicateGroupCard(
                            group: group,
                            selected: store.selectedDuplicateIDs,
                            onToggleItem: { store.toggleDuplicateSelection($0) },
                            onToggleGroup: { toggleGroup($0) },
                            onCompare: { compareGroup = group }
                        )
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !store.duplicates.isEmpty {
                selectionBar(visible: visible)
            }
        }
        .fullScreenCover(item: $compareGroup) { group in
            CompareView(group: group)
        }
        .confirmationDialog(
            "Supprimer les éléments sélectionnés ?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Supprimer \(store.selectedDuplicateIDs.count) éléments", role: .destructive) {
                Task { await store.deleteSelectedDuplicates() }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Ils rejoignent Supprimés récemment pendant 30 jours.")
        }
        .task {
            if !store.hasScannedDuplicates, !store.isScanningDuplicates, store.items.count > 1 {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                await store.scanDuplicates()
            }
            let updatedBuckets = makeBuckets()
            if updatedBuckets.exact.isEmpty {
                if !updatedBuckets.near.isEmpty {
                    category = .nearDuplicates
                } else if !updatedBuckets.similar.isEmpty {
                    category = .similar
                } else if !updatedBuckets.bursts.isEmpty {
                    category = .bursts
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            CircleIconButton(systemName: "chevron.left", size: 40) {
                if let onClose {
                    onClose()
                } else {
                    dismiss()
                }
            }

            if !store.selectedDuplicateIDs.isEmpty {
                CircleIconButton(systemName: "xmark", size: 40) {
                    store.clearDuplicateSelection()
                }
            }

            Spacer(minLength: 6)

            Menu {
                Section("Trier") {
                    Picker("Trier", selection: $sortOrder) {
                        ForEach(DuplicateSortOrder.allCases) { order in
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

    private func categoryPills(buckets: DuplicateBuckets) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DuplicateCategory.allCases) { cat in
                    categoryPill(cat, savings: buckets.savings(for: cat))
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func categoryPill(_ pillCategory: DuplicateCategory, savings: Int64) -> some View {
        let isSelected = category == pillCategory

        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                category = pillCategory
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: pillCategory.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSelected ? Theme.green : Theme.amber)
                Text(pillCategory.label)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(savings.formatted(.byteCount(style: .file)))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Theme.green : Theme.secondaryText)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(
                isSelected ? Color(hex: 0x263E2E) : Theme.surfaceElevated,
                in: Capsule()
            )
            .overlay(Capsule().stroke(isSelected ? Theme.green.opacity(0.6) : Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var scanningCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Analyse de votre bibliothèque")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(Int(store.duplicateProgress * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            ProgressView(value: store.duplicateProgress)
                .tint(Theme.green)
            Text("Hachage des copies exactes, puis comparaison locale des empreintes Vision.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .padding(18)
        .surfaceCard(cornerRadius: 20)
    }

    private var emptyCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.on.square")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Theme.secondaryText)
            Text("Aucun doublon dans cette catégorie")
                .font(.headline)
                .foregroundStyle(.white)
            Text("Relancez un scan ou changez de catégorie.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
            Button("Relancer le scan") {
                Task { await store.scanDuplicates() }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.blue)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .surfaceCard(cornerRadius: 20)
    }

    private func selectionBar(visible: [DuplicateGroup]) -> some View {
        let hasSelection = !store.selectedDuplicateIDs.isEmpty
        let visibleSavings = visible.reduce(Int64(0)) { $0 + $1.potentialSavingsBytes }
        let allVisibleSelected = !visible.isEmpty
            && visible.allSatisfy { group in
                !group.defaultSelection.isDisjoint(with: store.selectedDuplicateIDs)
            }
        let firstSelectedID = store.selectedDuplicateIDs.first

        return HStack(spacing: 12) {
            if hasSelection, let thumbID = firstSelectedID {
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
                Text(hasSelection ? "\(store.selectedDuplicateIDs.count) sélectionnés" : "\(visible.count) groupes")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text("Libère \((hasSelection ? selectedBytes() : visibleSavings).formatted(.byteCount(style: .file)))")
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
                    toggleAllVisible(visible)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                        Text(allVisibleSelected ? "Tout désél..." : "Tout sél...")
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

    private func toggleGroup(_ group: DuplicateGroup) {
        let defaults = group.defaultSelection
        if defaults.isDisjoint(with: store.selectedDuplicateIDs) {
            store.selectedDuplicateIDs.formUnion(defaults)
        } else {
            store.selectedDuplicateIDs.subtract(defaults)
        }
    }

    private func toggleAllVisible(_ visible: [DuplicateGroup]) {
        let allSelected = !visible.isEmpty
            && visible.allSatisfy { !$0.defaultSelection.isDisjoint(with: store.selectedDuplicateIDs) }

        if allSelected {
            visible.forEach { group in
                store.selectedDuplicateIDs.subtract(group.defaultSelection)
            }
        } else {
            visible.forEach { group in
                store.selectedDuplicateIDs.formUnion(group.defaultSelection)
            }
        }
    }

    static func isBurst(_ group: DuplicateGroup) -> Bool {
        let dates = group.items.compactMap(\.creationDate)
        guard dates.count >= 2, dates.count == group.items.count else { return false }
        guard let earliest = dates.min(), let latest = dates.max() else { return false }
        return latest.timeIntervalSince(earliest) <= 5
    }

    static func hasUniformDimensions(_ group: DuplicateGroup) -> Bool {
        guard let first = group.items.first else { return false }
        return group.items.allSatisfy {
            $0.pixelWidth == first.pixelWidth && $0.pixelHeight == first.pixelHeight
        }
    }

    static func sorted(_ groups: [DuplicateGroup], by order: DuplicateSortOrder) -> [DuplicateGroup] {
        switch order {
        case .biggestSavings:
            groups.sorted { $0.potentialSavingsBytes > $1.potentialSavingsBytes }
        case .newest:
            groups.sorted {
                ($0.items.compactMap(\.creationDate).max() ?? .distantPast)
                    > ($1.items.compactMap(\.creationDate).max() ?? .distantPast)
            }
        case .oldest:
            groups.sorted {
                ($0.items.compactMap(\.creationDate).min() ?? .distantFuture)
                    < ($1.items.compactMap(\.creationDate).min() ?? .distantFuture)
            }
        case .mostItems:
            groups.sorted { $0.items.count > $1.items.count }
        case .highestConfidence:
            groups.sorted {
                if $0.kind != $1.kind {
                    return $0.kind == .exact
                }
                return $0.potentialSavingsBytes > $1.potentialSavingsBytes
            }
        }
    }
}

private struct DuplicateGroupCard: View {
    let group: DuplicateGroup
    let selected: Set<String>
    let onToggleItem: (String) -> Void
    let onToggleGroup: (DuplicateGroup) -> Void
    let onCompare: () -> Void

    private var dateLabel: String {
        guard let date = group.items.compactMap(\.creationDate).min() else { return "" }
        return date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    private var groupSelected: Bool {
        !group.defaultSelection.isDisjoint(with: selected)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("\(dateLabel) · libère \(group.savingsLabel)")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }

                Spacer(minLength: 8)

                Button {
                    onToggleGroup(group)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: groupSelected ? "checkmark" : "sparkles")
                            .font(.system(size: 11, weight: .bold))
                        Text(groupSelected ? "Sélectionné" : "Sélectionner")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        groupSelected ? Color(hex: 0x3D5E46) : Color.white.opacity(0.08),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                ForEach(Array(group.items.prefix(3))) { item in
                    thumb(item)
                }

                if group.items.count > 3 {
                    Button(action: onCompare) {
                        Text("+\(group.items.count - 3)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.secondaryText)
                            .frame(width: 52, height: 92)
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .surfaceCard(cornerRadius: 22)
    }

    private func thumb(_ item: MediaItem) -> some View {
        let isMarkedForDelete = selected.contains(item.id)
        let isKeptInSelectedGroup = groupSelected && !isMarkedForDelete

        return Button {
            onToggleItem(item.id)
        } label: {
            ZStack(alignment: .topTrailing) {
                MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 150, height: 150))
                    .frame(width: 92, height: 92)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        if isMarkedForDelete {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.black.opacity(0.35))
                        }
                    }
                    .overlay(alignment: .bottom) {
                        Text(item.byteCountLabel)
                            .font(.system(size: 9, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.6), in: Capsule())
                            .padding(5)
                    }

                if isMarkedForDelete {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Theme.red, in: Circle())
                        .padding(6)
                } else if isKeptInSelectedGroup {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Theme.green, in: Circle())
                        .padding(6)
                }
            }
        }
        .buttonStyle(.plain)
    }
}