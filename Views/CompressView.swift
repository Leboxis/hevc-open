import SwiftUI
import UIKit

struct CompressView: View {
    var onClose: () -> Void = {}

    @Environment(LibraryStore.self) private var store
    @Environment(\.openURL) private var openURL

    @State private var selectedItem: MediaItem?
    @State private var showVideoSettings = false
    @State private var showPhotoSettings = false
    @State private var showDeleteConfirmation = false
    @State private var hideOptimized = false

    private let gridColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var displayedItems: [MediaItem] {
        if hideOptimized {
            return store.visibleItems.filter { store.estimate(for: $0).hasSavings }
        }
        return store.visibleItems
    }

    var body: some View {
        let items = displayedItems
        let prefetchIDs = items.prefix(40).map(\.id)

        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    navigationBar

                    Text("Compresser")
                        .font(.system(size: 34, weight: .bold))
                        .tracking(-0.6)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)

                    HeroSavingsCard(
                        summary: store.summary(for: items),
                        isRunning: store.isCompressing,
                        isPaused: isPaused,
                        action: handlePrimary
                    )
                    .padding(.horizontal, 16)

                    if store.filter.isActive || hideOptimized {
                        activeFilterRow(count: items.count)
                            .padding(.horizontal, 16)
                    }

                    if store.authorization == .limited {
                        limitedBanner
                            .padding(.horizontal, 16)
                    }

                    if items.isEmpty {
                        emptyState
                            .padding(.horizontal, 16)
                    } else {
                        LazyVGrid(columns: gridColumns, spacing: 10) {
                            ForEach(items) { item in
                                CompressGridTile(
                                    item: item,
                                    estimate: store.estimate(for: item),
                                    onCompress: { compress(item) },
                                    onShowDetails: { selectedItem = item }
                                )
                                .equatable()
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await store.reload()
            }
            .task(id: prefetchIDs) {
                await ThumbnailLoader.shared.startCaching(
                    identifiers: prefetchIDs,
                    targetSize: CGSize(width: 220, height: 220)
                )
            }

            if store.isLoading {
                loadingOverlay
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if store.isCompressing, let job = store.currentJob {
                FloatingProgressBar(
                    item: store.currentItem,
                    progress: job.phase.progress,
                    isPaused: isPaused,
                    onStop: {
                        Task { await store.stopCompression() }
                    }
                )
            }
        }
        .sheet(item: $selectedItem) { item in
            MediaDetailsSheet(item: item)
        }
        .sheet(isPresented: $showVideoSettings) {
            VideoCompressionSheet()
        }
        .sheet(isPresented: $showPhotoSettings) {
            PhotoCompressionSheet()
        }
        .sheet(isPresented: Binding(
            get: { store.showSummary },
            set: { store.showSummary = $0 }
        )) {
            CompressionSummarySheet(stats: store.stats)
        }
        .confirmationDialog(
            "Supprimer les originaux après compression ?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Compresser et supprimer les originaux", role: .destructive) {
                Task { await store.startCompression(deleteOriginalsApproved: true) }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Chaque copie compressée est d'abord vérifiée et enregistrée. Les originaux rejoignent ensuite Supprimés récemment.")
        }
        .task {
            if store.items.isEmpty, store.authorization.canReadLibrary {
                await store.reload()
            }
            await store.loadAlbums()
        }
    }

    private var navigationBar: some View {
        HStack(spacing: 10) {
            CircleIconButton(systemName: "chevron.left", size: 40) {
                onClose()
            }

            Spacer(minLength: 6)

            HStack(spacing: 0) {
                Menu {
                    sortMenu
                } label: {
                    menuIcon("arrow.up.arrow.down")
                }

                Menu {
                    filterMenu
                } label: {
                    menuIcon("line.3.horizontal.decrease")
                        .overlay(alignment: .topTrailing) {
                            if store.filter.isActive || hideOptimized {
                                Circle()
                                    .fill(Theme.blue)
                                    .frame(width: 7, height: 7)
                                    .offset(x: -7, y: 8)
                            }
                        }
                }
            }
            .padding(3)
            .background(Theme.surfaceElevated, in: Capsule())
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))

            Menu {
                compressionMenu
            } label: {
                Image(systemName: "slider.horizontal.3")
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

    private func menuIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 34)
            .contentShape(Circle())
    }

    @ViewBuilder
    private var sortMenu: some View {
        Section("Trier") {
            Picker("Trier", selection: sortBinding) {
                ForEach(MediaSortOrder.allCases) { order in
                    Label(order.label, systemImage: order.icon).tag(order)
                }
            }
            .pickerStyle(.inline)
        }
    }

    @ViewBuilder
    private var filterMenu: some View {
        Section("Type") {
            Picker("Type", selection: typeBinding) {
                ForEach(MediaTypeFilter.allCases) { type in
                    Label(type.label, systemImage: type.icon).tag(type)
                }
            }
            .pickerStyle(.inline)
        }

        Section("Filtres") {
            Button {
                hideOptimized.toggle()
            } label: {
                Label("Masquer optimisé", systemImage: hideOptimized ? "checkmark.circle.fill" : "checkmark.circle")
            }

            Menu {
                Picker("Date", selection: dateBinding) {
                    ForEach(MediaDateWindow.allCases) { window in
                        Text(window.label).tag(window)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Label("Date", systemImage: "calendar")
            }

            Menu {
                Picker("Catégorie", selection: categoryBinding) {
                    ForEach(MediaCategory.allCases) { category in
                        Label(category.label, systemImage: category.icon).tag(category)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Label("Catégorie", systemImage: "square.grid.2x2")
            }

            Menu {
                Button {
                    Task { await store.selectAlbum(nil) }
                } label: {
                    Label("Tous les albums", systemImage: store.filter.albumID == nil ? "checkmark" : "rectangle.stack")
                }

                ForEach(store.availableAlbums) { album in
                    Button {
                        Task { await store.selectAlbum(album.id) }
                    } label: {
                        Label(
                            "\(album.title) (\(album.count))",
                            systemImage: store.filter.albumID == album.id ? "checkmark" : "rectangle.stack"
                        )
                    }
                }
            } label: {
                Label("Album", systemImage: "rectangle.stack")
            }

            Menu {
                Picker("Exclure", selection: exclusionBinding) {
                    ForEach(MediaExclusion.allCases) { exclusion in
                        Text(exclusion.label).tag(exclusion)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Label("Exclure", systemImage: "minus.circle")
            }

            if store.filter.isActive || hideOptimized {
                Button(role: .destructive) {
                    hideOptimized = false
                    Task { await store.resetFilter() }
                } label: {
                    Label("Effacer les filtres", systemImage: "xmark.circle")
                }
            }
        }
    }

    @ViewBuilder
    private var compressionMenu: some View {
        Button {
            showVideoSettings = true
        } label: {
            Label("Compression vidéo · \(store.videoSettings.level.title)", systemImage: "video")
        }

        Button {
            showPhotoSettings = true
        } label: {
            Label("Compression de photos · \(store.photoSettings.level.title)", systemImage: "photo")
        }

        Divider()

        Button(role: .destructive) {
            store.resetCompressionDefaults()
        } label: {
            Label("Rétablir les valeurs par défaut", systemImage: "arrow.counterclockwise")
        }
    }

    private var sortBinding: Binding<MediaSortOrder> {
        Binding(get: { store.sortOrder }, set: { store.sortOrder = $0 })
    }

    private var typeBinding: Binding<MediaTypeFilter> {
        Binding(get: { store.filter.type }, set: { store.filter.type = $0 })
    }

    private var dateBinding: Binding<MediaDateWindow> {
        Binding(get: { store.filter.dateWindow }, set: { store.filter.dateWindow = $0 })
    }

    private var categoryBinding: Binding<MediaCategory> {
        Binding(get: { store.filter.category }, set: { store.filter.category = $0 })
    }

    private var exclusionBinding: Binding<MediaExclusion> {
        Binding(get: { store.filter.exclusion }, set: { store.filter.exclusion = $0 })
    }

    private func activeFilterRow(count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.blue)

            Text(filterSummary)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)

            Spacer(minLength: 6)

            Text("\(count)")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white)

            Button {
                hideOptimized = false
                Task { await store.resetFilter() }
            } label: {
                Text("Effacer")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.blue)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .surfaceCard(cornerRadius: 18)
    }

    private var filterSummary: String {
        var parts: [String] = []
        if store.filter.type != .all { parts.append(store.filter.type.label) }
        if hideOptimized { parts.append("Optimisables") }
        if store.filter.dateWindow != .any { parts.append(store.filter.dateWindow.label) }
        if store.filter.category != .any { parts.append(store.filter.category.label) }
        if store.filter.exclusion != .none { parts.append("Sans \(store.filter.exclusion.label)") }
        if let albumID = store.filter.albumID,
           let album = store.availableAlbums.first(where: { $0.id == albumID }) {
            parts.append(album.title)
        }
        return parts.isEmpty ? "Tous les médias" : parts.joined(separator: " · ")
    }

    private var isPaused: Bool {
        if case .paused = store.queuePhase { return true }
        return false
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Theme.secondaryText)

            Text(store.items.isEmpty ? "Aucun média trouvé" : "Aucun média ne correspond à ce filtre")
                .font(.headline)
                .foregroundStyle(.white)

            Text(
                store.items.isEmpty
                    ? "Votre bibliothèque est vide, ou encore en cours de lecture."
                    : "Ajustez ou effacez les filtres pour retrouver vos médias."
            )
            .font(.subheadline)
            .foregroundStyle(Theme.secondaryText)
            .multilineTextAlignment(.center)

            if store.filter.isActive || hideOptimized {
                Button("Effacer les filtres") {
                    hideOptimized = false
                    Task { await store.resetFilter() }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.blue)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .surfaceCard()
    }

    private var limitedBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "photo.badge.plus")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.amber)

            VStack(alignment: .leading, spacing: 2) {
                Text("Accès limité à la photothèque")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text("Seules les photos et vidéos sélectionnées sont visibles.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }

            Spacer()

            Button("Gérer") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.blue)
        }
        .padding(14)
        .surfaceCard(cornerRadius: 18)
    }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView().tint(.white)
                Text(loadingLabel)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(20)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private var loadingLabel: String {
        if store.scanTotal > 0 {
            return "Lecture de votre bibliothèque… \(store.loadedCount)/\(store.scanTotal)"
        }
        return "Lecture de votre bibliothèque…"
    }

    private func compress(_ item: MediaItem) {
        guard !store.isCompressing else { return }
        Task {
            await store.startCompression(deleteOriginalsApproved: false, items: [item])
        }
    }

    private func handlePrimary() {
        if store.isCompressing {
            Task { await store.stopCompression() }
        } else if store.replaceOriginals {
            showDeleteConfirmation = true
        } else {
            Task { await store.startCompression(deleteOriginalsApproved: false, items: displayedItems) }
        }
    }
}

private struct CompressGridTile: View, Equatable {
    let item: MediaItem
    let estimate: CompressionEstimate
    let onCompress: () -> Void
    let onShowDetails: () -> Void

    @Environment(LibraryStore.self) private var store

    nonisolated static func == (lhs: CompressGridTile, rhs: CompressGridTile) -> Bool {
        lhs.item.id == rhs.item.id
            && lhs.item.byteCount == rhs.item.byteCount
            && lhs.estimate == rhs.estimate
    }

    private var compressionProgress: Double? {
        guard let job = store.activeJobs[item.id] else { return nil }
        if case .compressing(let progress) = job.phase {
            return progress
        }
        return nil
    }

    var body: some View {
        Button(action: onCompress) {
            ZStack {
                MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 220, height: 220))
                    .frame(height: 174)
                    .clipped()

                LinearGradient(
                    colors: [.black.opacity(0.15), .clear, .black.opacity(0.62)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack {
                    HStack {
                        if item.isVideo {
                            Image(systemName: "video.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                                .shadow(color: .black.opacity(0.5), radius: 3)
                        }
                        Spacer()
                        Color.clear
                            .frame(width: 26, height: 26)
                    }
                    .padding(10)

                    Spacer()

                    VStack(spacing: 5) {
                        Text("\(item.byteCountLabel) → \(estimate.estimatedSizeLabel)")
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.55), in: Capsule())

                        if estimate.hasSavings {
                            Text(estimate.savingsLabel)
                                .font(.system(size: 11, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color(hex: 0x355C53).opacity(0.92), in: Capsule())
                                .overlay(Capsule().stroke(Theme.green.opacity(0.35), lineWidth: 1))
                        }
                    }
                    .padding(.bottom, 10)
                }

                if let compressionProgress {
                    ZStack {
                        Color.black.opacity(0.55)
                        ProgressView(value: compressionProgress)
                            .progressViewStyle(.circular)
                            .tint(Theme.green)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 174)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Button(action: onShowDetails) {
                Image(systemName: "info")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(.black.opacity(0.45), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(10)
            .accessibilityLabel("Détails du média")
        }
    }
}
