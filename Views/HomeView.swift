import SwiftUI
import UserNotifications

struct HomeView: View {
    let onOpenCompress: () -> Void
    let onOpenDuplicates: () -> Void
    let onOpenClutter: () -> Void
    let onOpenSwipe: () -> Void
    let onOpenSettings: () -> Void

    @Environment(LibraryStore.self) private var store

    @State private var showSyncPopover = false
    @State private var showStoragePopover = false
    @State private var showNotificationBell = false

    private var librarySummary: LibrarySummary {
        store.summary
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()

    private var screenshotItems: [MediaItem] {
        let shots = store.items.filter(\.isScreenshot)
        return shots.isEmpty ? Array(store.items.prefix(8)) : shots
    }

    private var reviewItems: [MediaItem] {
        store.items.filter { !store.handledIdentifiers.contains($0.id) }
    }

    private var topSavers: [MediaItem] {
        var best: [(savings: Int64, item: MediaItem)] = []
        for item in store.items {
            let savings = store.estimate(for: item).savingsBytes
            guard savings > 0 else { continue }
            let position = best.firstIndex { $0.savings < savings } ?? best.endIndex
            best.insert((savings, item), at: position)
            if best.count > 3 {
                best.removeLast()
            }
        }
        return best.map { $0.item }
    }

    private var isLowStorage: Bool {
        let free = store.availableDeviceStorageBytes
        return free > 0 && free < 15_000_000_000
    }

    var body: some View {
        @Bindable var store = store

        let summary = librarySummary
        let savers = topSavers
        let screenshots = screenshotItems
        let review = reviewItems

        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    header
                    compressCard(summary: summary, savers: savers)
                    duplicatesCard
                    clutterCard(screenshots: screenshots)
                    swipeCard(review: review)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await store.reload()
            }

            if store.isLoading {
                loadingOverlay
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $store.showSummary) {
            CompressionSummarySheet(stats: store.stats)
        }
        .task {
            await refreshNotificationStatus()
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("HEVCut")
                .font(.system(size: 34, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(.white)

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                if showNotificationBell {
                    Button {
                        Task { await requestNotifications() }
                    } label: {
                        Image(systemName: "bell.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xE57373))
                            .frame(width: 38, height: 38)
                            .background(Color(hex: 0x4A2A2A), in: Circle())
                            .overlay(Circle().stroke(Color(hex: 0xE57373).opacity(0.25), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Notifications")
                }

                if isLowStorage || store.availableDeviceStorageBytes > 0 {
                    Button {
                        showStoragePopover = true
                    } label: {
                        Image(systemName: "externaldrive.badge.exclamationmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.amber)
                            .frame(width: 38, height: 38)
                            .background(Color(hex: 0x3D3426), in: Circle())
                            .overlay(Circle().stroke(Theme.amber.opacity(0.25), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showStoragePopover, arrowEdge: .top) {
                        storagePopoverContent
                            .presentationCompactAdaptation(.popover)
                    }
                    .accessibilityLabel("Stockage de l'appareil")
                }

                Button {
                    showSyncPopover = true
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.green)
                        .frame(width: 38, height: 38)
                        .background(Color(hex: 0x263D2D), in: Circle())
                        .overlay(Circle().stroke(Theme.green.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showSyncPopover, arrowEdge: .top) {
                    syncPopoverContent
                        .presentationCompactAdaptation(.popover)
                }
                .accessibilityLabel("État de la bibliothèque")

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 38, height: 38)
                        .background(Theme.surfaceElevated, in: Circle())
                        .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("À propos de HEVCut")
            }
        }
        .padding(.vertical, 6)
    }

    private var storagePopoverContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isLowStorage ? "Stockage faible" : "Stockage disponible")
                .font(.headline)
                .foregroundStyle(.white)

            Text(
                "\(bytes(store.availableDeviceStorageBytes)) restants sur cet appareil. La compression a besoin d'espace libre pendant son fonctionnement."
            )
            .font(.subheadline)
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(width: 270)
        .background(Theme.surfaceElevated)
    }

    private var syncPopoverContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.green)
                Text("Bibliothèque à jour")
                    .font(.headline)
                    .foregroundStyle(.white)
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: "photo")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                    Text(store.photoCount.formatted())
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("Photos")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: "video")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                    Text(store.videoCount.formatted())
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("Vidéos")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            VStack(spacing: 8) {
                popoverStatRow("Taille de la bibliothèque", bytes(librarySummary.totalBytes))
                popoverStatRow("Taille de l'index", bytes(Int64(max(store.items.count * 640, 1024))))
                popoverStatRow("Dernière synchro", lastSyncLabel)
            }
        }
        .padding(18)
        .frame(width: 280)
        .background(Theme.surfaceElevated)
    }

    private func popoverStatRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
            Spacer(minLength: 8)
            Text(value)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
        }
    }

    private var lastSyncLabel: String {
        guard let date = store.lastSyncDate else { return "À l'instant" }
        return Self.relativeFormatter.localizedString(for: date, relativeTo: .now)
    }

    private func compressCard(summary: LibrarySummary, savers: [MediaItem]) -> some View {
        Button(action: onOpenCompress) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.amber)

                    Text("Compresser")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))

                    Spacer(minLength: 6)

                    if store.lifetimeSavedBytes > 0 {
                        Text("Économisé \(bytes(store.lifetimeSavedBytes))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.green.opacity(0.85))
                    }
                }

                Text(bytes(summary.potentialSavingsBytes))
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .contentTransition(.numericText())

                Text("Bibliothèque plus petite, mêmes photos et vidéos")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)

                HatchedSavingsBar(remainingFraction: remainingFraction(for: summary))
                    .frame(height: 11)

                HStack {
                    Text("Après \(bytes(afterBytes(for: summary)))")
                    Spacer()
                    Text("Aujourd'hui \(bytes(summary.totalBytes))")
                }
                .font(.caption2.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Theme.tertiaryText)

                if !savers.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(savers) { item in
                            MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 200, height: 200))
                                .frame(maxWidth: .infinity)
                                .frame(height: 98)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(alignment: .bottomTrailing) {
                                    Text("-" + bytes(store.estimate(for: item).savingsBytes))
                                        .font(.system(size: 10, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 4)
                                        .background(.black.opacity(0.65), in: Capsule())
                                        .padding(6)
                                }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard()
        }
        .buttonStyle(.plain)
    }

    private func remainingFraction(for summary: LibrarySummary) -> Double {
        let total = summary.totalBytes
        guard total > 0 else { return 0.15 }
        let saved = min(summary.potentialSavingsBytes, total)
        return max(0.06, Double(total - saved) / Double(total))
    }

    private func afterBytes(for summary: LibrarySummary) -> Int64 {
        max(0, summary.totalBytes - summary.potentialSavingsBytes)
    }

    private var duplicatesCard: some View {
        Button(action: onOpenDuplicates) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 7) {
                        Image(systemName: "square.on.square")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.secondaryText)
                        Text("Doublons")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    }

                    Spacer(minLength: 10)

                    Text(store.hasScannedDuplicates ? bytes(store.duplicateSavings) : "—")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)

                    Text(
                        store.hasScannedDuplicates
                            ? "\(store.duplicates.count) groupes"
                            : "Lancez un scan"
                    )
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                }

                Spacer(minLength: 0)

                if let group = store.duplicates.first, group.items.count >= 2 {
                    duplicatePreviewStack(first: group.items[0], second: group.items[1])
                } else if store.items.count >= 2 {
                    duplicatePreviewStack(first: store.items[0], second: store.items[1])
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .leading)
            .surfaceCard()
        }
        .buttonStyle(.plain)
    }

    private func duplicatePreviewStack(first: MediaItem, second: MediaItem) -> some View {
        ZStack {
            HStack(spacing: 6) {
                MediaThumbnail(identifier: first.id, targetSize: CGSize(width: 200, height: 240))
                    .frame(width: 68, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                MediaThumbnail(identifier: second.id, targetSize: CGSize(width: 200, height: 240))
                    .frame(width: 68, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.purple))
                .overlay(Circle().stroke(Theme.surface, lineWidth: 2))
        }
    }

    private func clutterCard(screenshots: [MediaItem]) -> some View {
        Button(action: onOpenClutter) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    Image(systemName: "tray.full")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                    Text("Encombrement")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }

                if !screenshots.isEmpty {
                    let topRow = Array(screenshots.prefix(4))
                    let bottomRow = Array(screenshots.dropFirst(4).prefix(4))
                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            ForEach(topRow) { item in
                                MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 160, height: 120))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                        if !bottomRow.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(bottomRow) { item in
                                    MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 160, height: 120))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                        }
                    }
                }

                Text(bytes(screenshots.reduce(Int64(0)) { $0 + $1.byteCount }))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard()
        }
        .buttonStyle(.plain)
    }

    private func swipeCard(review: [MediaItem]) -> some View {
        Button(action: onOpenSwipe) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 7) {
                        Image(systemName: "rectangle.stack")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.secondaryText)
                        Text("Balayer")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    }

                    Spacer(minLength: 10)

                    Text(review.count.formatted())
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)

                    Text("à vérifier")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }

                Spacer(minLength: 0)

                ZStack {
                    ForEach(Array(review.prefix(3).enumerated()), id: \.element.id) { index, item in
                        MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 160, height: 200))
                            .frame(width: 68, height: 88)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
                            )
                            .rotationEffect(.degrees(Double(index) * 8 - 8))
                            .offset(x: CGFloat(index) * 8 - 8, y: CGFloat(abs(index - 1)) * 3)
                    }
                }
                .frame(width: 104, height: 96)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .leading)
            .surfaceCard()
        }
        .buttonStyle(.plain)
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

    private func refreshNotificationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        showNotificationBell = settings.authorizationStatus == .notDetermined
    }

    private func requestNotifications() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
        await refreshNotificationStatus()
    }

    private func bytes(_ value: Int64) -> String {
        value.formatted(.byteCount(style: .file))
    }
}

private struct HatchedSavingsBar: View {
    let remainingFraction: Double

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }

            let corner = size.height / 2
            let track = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: corner)
            let remaining = max(10, size.width * min(max(remainingFraction, 0.05), 0.92))

            context.fill(track, with: .color(Color.white.opacity(0.08)))

            var hatch = Path()
            let spacing: CGFloat = 9
            let stripeWidth: CGFloat = 4
            var x = -size.height
            while x < size.width + size.height {
                hatch.move(to: CGPoint(x: x, y: size.height))
                hatch.addLine(to: CGPoint(x: x + size.height, y: 0))
                hatch.addLine(to: CGPoint(x: x + size.height + stripeWidth, y: 0))
                hatch.addLine(to: CGPoint(x: x + stripeWidth, y: size.height))
                hatch.closeSubpath()
                x += spacing
            }

            context.drawLayer { layer in
                layer.clip(to: track)
                layer.fill(hatch, with: .color(Theme.green.opacity(0.55)))
            }

            let filled = Path(
                roundedRect: CGRect(x: 0, y: 0, width: remaining, height: size.height),
                cornerRadius: corner
            )
            context.fill(filled, with: .color(Theme.blue))
        }
    }
}