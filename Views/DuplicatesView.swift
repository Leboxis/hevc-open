import SwiftUI

struct DuplicatesView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var compareGroup: DuplicateGroup?
    @State private var showDeleteConfirmation = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    GlassNavHeader(
                        title: L10n.text("Duplicates"),
                        showsBack: true,
                        showsTools: false,
                        onBack: { dismiss() }
                    )

                    headerCard
                        .padding(.horizontal, 16)

                    if store.isScanningDuplicates {
                        scanningCard
                            .padding(.horizontal, 16)
                    }

                    if store.duplicates.isEmpty, !store.isScanningDuplicates {
                        emptyCard
                            .padding(.horizontal, 16)
                    }

                    ForEach(store.duplicates) { group in
                        DuplicateGroupCard(
                            group: group,
                            selected: store.selectedDuplicateIDs,
                            onToggle: { store.toggleDuplicateSelection($0) },
                            onCompare: { compareGroup = group }
                        )
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 110)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !store.selectedDuplicateIDs.isEmpty {
                selectionBar
            }
        }
        .fullScreenCover(item: $compareGroup) { group in
            CompareView(group: group)
        }
        .confirmationDialog(
            "Delete selected items?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button(L10n.format("Delete %lld items", store.selectedDuplicateIDs.count), role: .destructive) {
                Task { await store.deleteSelectedDuplicates() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They move to Recently Deleted for 30 days.")
        }
        .task {
            if !store.hasScannedDuplicates, !store.isScanningDuplicates, store.items.count > 1 {
                await store.scanDuplicates()
            }
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(title: "Duplicate finder")
            Text(
                L10n.format(
                    store.duplicates.count == 1 ? "%lld duplicate group" : "%lld duplicate groups",
                    store.duplicates.count
                )
            )
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
            Text(L10n.format("Save up to %@", store.duplicateSavings.formatted(.byteCount(style: .file))))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.green)
            Text("Exact copies are matched with SHA-256; similar shots with on-device Vision feature prints.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .surfaceCard()
    }

    private var scanningCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Scanning your library")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(Int(store.duplicateProgress * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            ProgressView(value: store.duplicateProgress)
                .tint(Theme.blue)
            Text("Hashing exact copies, then comparing feature prints locally.")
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
            Text("No duplicates found")
                .font(.headline)
                .foregroundStyle(.white)
            Text("Rescan after adding media, or lower the similarity threshold in a future update.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
            Button("Scan again") {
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
            Text(L10n.format("%lld selected", store.selectedDuplicateIDs.count))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)

            Spacer()

            Button("Clear") {
                store.clearDuplicateSelection()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.secondaryText)

            Button {
                showDeleteConfirmation = true
            } label: {
                Text("Delete")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Theme.red, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}

private struct DuplicateGroupCard: View {
    let group: DuplicateGroup
    let selected: Set<String>
    let onToggle: (String) -> Void
    let onCompare: () -> Void

    private var dateLabel: String {
        guard let date = group.items.compactMap(\.creationDate).min() else { return L10n.text("No date") }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.kind.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(L10n.format("%lld items · %@", group.items.count, dateLabel))
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                Text(group.savingsLabel)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.green)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Theme.green.opacity(0.12), in: Capsule())
            }

            HStack(spacing: 8) {
                ForEach(Array(group.items.prefix(3))) { item in
                    Button {
                        onToggle(item.id)
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 220, height: 220))
                                .frame(width: 86, height: 86)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                            Image(systemName: selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(selected.contains(item.id) ? Theme.blue : .white)
                                .padding(4)
                                .background(.black.opacity(0.35), in: Circle())
                                .padding(5)
                        }
                    }
                    .buttonStyle(.plain)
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
                    Text(L10n.format("%@ each", first.byteCountLabel))
                        .font(.caption2)
                        .foregroundStyle(Theme.tertiaryText)
                }
                Spacer()
                Button(action: onCompare) {
                    HStack(spacing: 5) {
                        Text("Compare")
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .surfaceCard(cornerRadius: 22)
    }
}
