import SwiftUI
import UIKit

struct CompressView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.openURL) private var openURL

    @State private var selectedItem: MediaItem?
    @State private var albumTarget: MediaItem?
    @State private var showVideoSettings = false
    @State private var showPhotoSettings = false
    @State private var showDeleteConfirmation = false
    @State private var showDuplicates = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            List {
                navigationBar
                    .listRowChrome()

                HeroSavingsCard(
                    summary: store.visibleSummary,
                    isRunning: store.isCompressing,
                    isPaused: isPaused,
                    action: handlePrimary
                )
                .listRowChrome(EdgeInsets(top: 2, leading: 16, bottom: 8, trailing: 16))

                typeToggle
                    .listRowChrome(EdgeInsets(top: 0, leading: 16, bottom: 6, trailing: 16))

                if store.filter.isActive {
                    activeFilterRow
                        .listRowChrome()
                }

                if store.authorization == .limited {
                    limitedBanner
                        .listRowChrome()
                }

                if store.handledCount > 0 {
                    handledBanner
                        .listRowChrome()
                }

                mediaSection
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .refreshable {
                await store.reload()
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
        .sheet(item: $albumTarget) { item in
            AlbumPickerSheet(item: item)
        }
        .fullScreenCover(isPresented: $showDuplicates) {
            DuplicatesView()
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

    private var typeToggle: some View {
        HStack(spacing: 4) {
            ForEach(MediaTypeFilter.allCases) { type in
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        store.filter.type = type
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: type.icon)
                            .font(.system(size: 12, weight: .semibold))
                        Text(type.shortLabel)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(store.filter.type == type ? Theme.background : Theme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if store.filter.type == type {
                            Capsule().fill(.white)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Compresser : \(type.label)")
                .accessibilityAddTraits(store.filter.type == type ? [.isSelected] : [])
            }
        }
        .padding(4)
        .background(Color.white.opacity(0.05), in: Capsule())
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
    }

    private var navigationBar: some View {
        HStack(spacing: 10) {
            CircleIconButton(systemName: "trash.fill", size: 40, fill: Theme.red) {
                showDuplicates = true
            }

            Text("Compression")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)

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
                            if store.filter.isActive {
                                Circle()
                                    .fill(Theme.blue)
                                    .frame(width: 7, height: 7)
                                    .offset(x: -7, y: 8)
                            }
                        }
                }
            }
            .padding(3)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))

            Menu {
                compressionMenu
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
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
            .frame(width: 40, height: 40)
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
                Label("Catégorie", systemImage: "square.stack")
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
                Label("Exclure", systemImage: "eye.slash")
            }

            if store.filter.isActive {
                Button(role: .destructive) {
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
            Label("Compression photo · \(store.photoSettings.level.title)", systemImage: "photo")
        }

        Divider()

        Button(role: .destructive) {
            store.resetCompressionDefaults()
        } label: {
            Label("Réinitialiser les réglages", systemImage: "arrow.counterclockwise")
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

    private var activeFilterRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.blue)

            Text(filterSummary)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)

            Spacer(minLength: 6)

            Text("\(store.filteredCount)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)

            Button {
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
        if store.filter.type != .all {
            parts.append(store.filter.type.label)
        }
        if store.filter.dateWindow != .any {
            parts.append(store.filter.dateWindow.label)
        }
        if store.filter.category != .any {
            parts.append(store.filter.category.label)
        }
        if store.filter.exclusion != .none {
            parts.append("Sans \(store.filter.exclusion.label)")
        }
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

    @ViewBuilder
    private var mediaSection: some View {
        if store.visibleItems.isEmpty {
            emptyState
                .listRowChrome()
        } else {
            ForEach(store.visibleItems) { item in
                MediaSwipeRow(
                    item: item,
                    estimate: store.estimate(for: item),
                    job: store.activeJobs[item.id]
                )
                .listRowChrome(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .onTapGesture { selectedItem = item }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        Task { await store.deleteItem(item) }
                    } label: {
                        Label("Jeter", systemImage: "trash")
                    }

                    Button {
                        Task { await store.toggleFavorite(item) }
                    } label: {
                        Label(item.isFavorite ? "Retirer" : "Favori", systemImage: item.isFavorite ? "heart.slash" : "heart")
                    }
                    .tint(Theme.orange)
                }
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button {
                        store.markHandled(item)
                    } label: {
                        Label("Garder", systemImage: "checkmark")
                    }
                    .tint(Theme.green)

                    Button {
                        albumTarget = item
                    } label: {
                        Label("Album", systemImage: "rectangle.stack.badge.plus")
                    }
                    .tint(Theme.blue)
                }
            }
        }
    }

    private var handledBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.green)

            Text(
                store.handledCount == 1
                    ? "1 média déjà traité, masqué de la liste."
                    : "\(store.handledCount) médias déjà traités, masqués de la liste."
            )
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(2)

            Spacer(minLength: 6)

            Button("Afficher") {
                store.restoreHandledItems()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.blue)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .surfaceCard(cornerRadius: 18)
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

            if store.filter.isActive {
                Button("Effacer les filtres") {
                    Task { await store.resetFilter() }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.blue)
            }

            Button("Recharger la bibliothèque") {
                Task { await store.reload() }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.blue)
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

    private func handlePrimary() {
        if store.isCompressing {
            Task { await store.stopCompression() }
        } else if store.replaceOriginals {
            showDeleteConfirmation = true
        } else {
            Task { await store.startCompression(deleteOriginalsApproved: false) }
        }
    }
}

private extension View {
    func listRowChrome(_ insets: EdgeInsets = EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16)) -> some View {
        listRowInsets(insets)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
