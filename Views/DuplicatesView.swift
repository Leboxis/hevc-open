import SwiftUI

enum DuplicateCategory: Hashable {
    case nearDuplicates
    case bursts

    var label: String {
        switch self {
        case .nearDuplicates: "Quasi identique"
        case .bursts: "Rafale"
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
        case .newest: "arrow.down"
        case .oldest: "arrow.up"
        case .mostItems: "square.stack"
        case .highestConfidence: "checkmark.seal"
        }
    }
}

struct DuplicatesView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var category: DuplicateCategory = .nearDuplicates
    @State private var sortOrder: DuplicateSortOrder = .biggestSavings
    @State private var showSort = false
    @State private var compareGroup: DuplicateGroup?
    @State private var showDeleteConfirmation = false

    private var burstGroups: [DuplicateGroup] {
        store.duplicates.filter(Self.isBurst)
    }

    private var nearGroups: [DuplicateGroup] {
        store.duplicates.filter { !Self.isBurst($0) }
    }

    private var visibleGroups: [DuplicateGroup] {
        let groups = category == .bursts ? burstGroups : nearGroups
        return Self.sorted(groups, by: sortOrder)
    }

    private var visibleSavings: Int64 {
        visibleGroups.reduce(Int64(0)) { $0 + $1.potentialSavingsBytes }
    }

    private var savingsLabel: String {
        store.duplicateSavings.formatted(.byteCount(style: .file))
    }

    private var allVisibleSelected: Bool {
        !visibleGroups.isEmpty
            && visibleGroups.allSatisfy { group in
                !group.defaultSelection.isDisjoint(with: store.selectedDuplicateIDs)
            }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    header

                    categoryPills
                        .padding(.horizontal, 16)

                    if store.isScanningDuplicates {
                        scanningCard
                            .padding(.horizontal, 16)
                    }

                    if store.duplicates.isEmpty, !store.isScanningDuplicates {
                        emptyCard
                            .padding(.horizontal, 16)
                    }

                    ForEach(visibleGroups) { group in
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
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !store.duplicates.isEmpty {
                selectionBar
            }
        }
        .sheet(isPresented: $showSort) {
            DuplicateSortSheet(selection: sortOrder) { order in
                sortOrder = order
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
                await store.scanDuplicates()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            CircleIconButton(systemName: "chevron.left", size: 40) {
                dismiss()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Doublons")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(savingsLabel) libérables · \(store.duplicates.count) groupes")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
            }

            Spacer(minLength: 6)

            CircleIconButton(systemName: "arrow.up.arrow.down", size: 40) {
                showSort = true
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var categoryPills: some View {
        HStack(spacing: 8) {
            categoryPill(.nearDuplicates, savings: nearSavings)
            categoryPill(.bursts, savings: burstSavings)
            Spacer(minLength: 0)
        }
    }

    private var nearSavings: Int64 {
        nearGroups.reduce(Int64(0)) { $0 + $1.potentialSavingsBytes }
    }

    private var burstSavings: Int64 {
        burstGroups.reduce(Int64(0)) { $0 + $1.potentialSavingsBytes }
    }

    private func categoryPill(_ pillCategory: DuplicateCategory, savings: Int64) -> some View {
        let isSelected = category == pillCategory

        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                category = pillCategory
            }
        } label: {
            HStack(spacing: 6) {
                Text(pillCategory.label)
                    .font(.subheadline.weight(.semibold))
                Text(savings.formatted(.byteCount(style: .file)))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Theme.green : Theme.secondaryText)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(
                isSelected ? Theme.green.opacity(0.22) : Theme.surfaceElevated,
                in: Capsule()
            )
            .overlay(Capsule().stroke(isSelected ? Theme.green : Theme.stroke, lineWidth: 1))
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
                .tint(Theme.blue)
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
            Text("Aucun doublon trouvé")
                .font(.headline)
                .foregroundStyle(.white)
            Text("Relancez un scan après avoir ajouté des médias.")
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

    private var selectionBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(visibleGroups.count) groupes")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text("Libère \(visibleSavings.formatted(.byteCount(style: .file)))")
                    .font(.caption)
                    .foregroundStyle(Theme.green)
            }

            Spacer(minLength: 8)

            if !store.selectedDuplicateIDs.isEmpty {
                Button {
                    showDeleteConfirmation = true
                } label: {
                    Text("Supprimer")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Theme.red, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            Button {
                toggleAllVisible()
            } label: {
                Text(allVisibleSelected ? "Tout désélectionner" : "Tout sélectionner")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.green, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private func toggleGroup(_ group: DuplicateGroup) {
        let defaults = group.defaultSelection
        if defaults.isDisjoint(with: store.selectedDuplicateIDs) {
            store.selectedDuplicateIDs.formUnion(defaults)
        } else {
            store.selectedDuplicateIDs.subtract(defaults)
        }
    }

    private func toggleAllVisible() {
        if allVisibleSelected {
            visibleGroups.forEach { group in
                store.selectedDuplicateIDs.subtract(group.defaultSelection)
            }
        } else {
            visibleGroups.forEach { group in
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
        VStack(alignment: .leading, spacing: 14) {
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
                        Image(systemName: groupSelected ? "checkmark" : "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text(groupSelected ? "Sélectionné" : "Sélectionner")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(
                        groupSelected ? Theme.green : Color.white.opacity(0.08),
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
                    Text("+\(group.items.count - 3)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 52, height: 86)
                }

                Spacer(minLength: 0)
            }

            HStack {
                if let first = group.items.first {
                    Text("\(first.byteCountLabel) chacun")
                        .font(.caption2)
                        .foregroundStyle(Theme.tertiaryText)
                }
                Spacer()
                Button(action: onCompare) {
                    HStack(spacing: 5) {
                        Text("Comparer")
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.blue)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .surfaceCard(cornerRadius: 22)
    }

    private func thumb(_ item: MediaItem) -> some View {
        Button {
            onToggleItem(item.id)
        } label: {
            ZStack(alignment: .topLeading) {
                MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 220, height: 220))
                    .frame(width: 86, height: 86)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .bottom) {
                        Text(item.byteCountLabel)
                            .font(.system(size: 9, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.55), in: Capsule())
                            .padding(5)
                    }

                Image(systemName: selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(selected.contains(item.id) ? Theme.green : .white.opacity(0.85))
                    .shadow(color: .black.opacity(0.4), radius: 3)
                    .padding(5)
            }
        }
        .buttonStyle(.plain)
    }
}

private struct DuplicateSortSheet: View {
    let selection: DuplicateSortOrder
    let onSelect: (DuplicateSortOrder) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Trier")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)

            VStack(spacing: 0) {
                ForEach(Array(DuplicateSortOrder.allCases.enumerated()), id: \.element.id) { index, option in
                    Button {
                        onSelect(option)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: option.icon)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.blue)
                                .frame(width: 24)

                            Text(option.label)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)

                            Spacer(minLength: 8)

                            if option == selection {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.blue)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 15)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < DuplicateSortOrder.allCases.count - 1 {
                        Divider()
                            .overlay(Theme.stroke)
                            .padding(.leading, 52)
                    }
                }
            }
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
            .padding(.horizontal, 16)

            Spacer(minLength: 0)
        }
        .padding(.top, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        .presentationDetents([.height(CGFloat(DuplicateSortOrder.allCases.count) * 58 + 132)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(32)
    }
}