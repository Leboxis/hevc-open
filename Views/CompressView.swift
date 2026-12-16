import SwiftUI
import UIKit

struct CompressView: View {
    let tab: MediaTab

    @Environment(LibraryStore.self) private var store
    @Environment(\.openURL) private var openURL

    @State private var selectedItem: MediaItem?
    @State private var showSettings = false
    @State private var showDuplicates = false
    @State private var showSort = false
    @State private var showFilter = false
    @State private var showDeleteConfirmation = false

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var tabItems: [MediaItem] {
        store.visibleItems(for: tab)
    }

    private var tabSummary: LibrarySummary {
        store.visibleSummary(for: tab)
    }

    var body: some View {
        @Bindable var store = store

        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    GlassNavHeader(
                        title: tab.title,
                        onSort: { showSort = true },
                        onFilter: { showFilter = true },
                        onSettings: { showSettings = true }
                    )

                    HeroSavingsCard(
                        summary: tabSummary,
                        isRunning: store.isCompressing,
                        isPaused: isPaused,
                        action: handlePrimary
                    )
                    .padding(.horizontal, 16)

                    duplicatesLink
                        .padding(.horizontal, 16)

                    if store.authorization == .limited {
                        limitedBanner
                            .padding(.horizontal, 16)
                    }

                    grid
                }
                .padding(.bottom, 120)
            }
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
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .fullScreenCover(isPresented: $showDuplicates) {
            DuplicatesView()
        }
        .sheet(isPresented: $store.showSummary) {
            CompressionSummarySheet(stats: store.stats)
        }
        .sheet(isPresented: $showSort) {
            OptionPickerSheet(
                title: "Sort by",
                options: MediaSortOrder.allCases.map {
                    PickerOption(id: $0.id, label: $0.label, icon: $0.icon)
                },
                selectedID: store.sortOrder.id
            ) { identifier in
                if let order = MediaSortOrder(rawValue: identifier) {
                    store.sortOrder = order
                }
            }
        }
        .sheet(isPresented: $showFilter) {
            OptionPickerSheet(
                title: "Filter",
                options: MediaFilter.filters(for: tab).map {
                    PickerOption(id: $0.id, label: $0.label, icon: $0.icon)
                },
                selectedID: store.filter.id
            ) { identifier in
                if let filter = MediaFilter(rawValue: identifier) {
                    store.filter = filter
                }
            }
        }
        .confirmationDialog(
            "Delete originals after compression?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Compress and delete originals", role: .destructive) {
                Task { await store.startCompression(deleteOriginalsApproved: true) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Each compressed copy is verified and saved first. Originals then go to Recently Deleted.")
        }
        .task {
            if store.items.isEmpty, store.authorization.canReadLibrary {
                await store.reload()
            }
        }
    }

    private var isPaused: Bool {
        if case .paused = store.queuePhase { return true }
        return false
    }

    @ViewBuilder
    private var grid: some View {
        if tabItems.isEmpty {
            emptyState
                .padding(.horizontal, 16)
        } else {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(tabItems) { item in
                    MediaGridCard(
                        item: item,
                        estimate: store.estimate(for: item),
                        job: store.activeJobs[item.id],
                        onInfo: { selectedItem = item },
                        onTap: { selectedItem = item }
                    )
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var duplicatesLink: some View {
        Button {
            showDuplicates = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "square.on.square")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.blue)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Duplicate cleaner")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("Exact and similar media, on-device")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(14)
            .surfaceCard(cornerRadius: 18)
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: tab == .videos ? "video.slash" : "photo.on.rectangle.angled")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Theme.secondaryText)

            Text(tab == .videos ? "No videos found" : "No photos found")
                .font(.headline)
                .foregroundStyle(.white)

            Text("Your library is empty, or this filter matches nothing.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)

            Button("Reload library") {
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
                Text("Limited library access")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text("Only selected photos and videos are visible.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }

            Spacer()

            Button("Manage") {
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
            return "Reading your library… \(store.loadedCount)/\(store.scanTotal)"
        }
        return "Reading your library…"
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
