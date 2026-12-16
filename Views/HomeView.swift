import SwiftUI

struct HomeView: View {
    let zoomNamespace: Namespace.ID
    let onOpenCompress: () -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.openURL) private var openURL

    @State private var showDuplicates = false
    @State private var showSettings = false

    private var librarySummary: LibrarySummary {
        LibrarySummary(
            items: store.items,
            preset: store.preset,
            videoQuality: store.quality,
            imageQuality: store.imageQuality
        )
    }

    private var screenshots: [MediaItem] {
        store.items.filter(\.isScreenshot)
    }

    private var screenshotBytes: Int64 {
        screenshots.reduce(Int64(0)) { $0 + $1.byteCount }
    }

    private var reviewItems: [MediaItem] {
        store.items.filter { store.estimate(for: $0).savingsBytes > 0 }
    }

    private var topSavers: [MediaItem] {
        Array(
            reviewItems
                .sorted { store.estimate(for: $0).savingsBytes > store.estimate(for: $1).savingsBytes }
                .prefix(3)
        )
    }

    var body: some View {
        @Bindable var store = store

        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    header
                    compressCard
                    duplicatesCard
                    clutterCard
                    reviewCard
                    contactCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 40)
            }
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
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .fullScreenCover(isPresented: $showDuplicates) {
            DuplicatesView()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("HEVCut")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)

            Spacer(minLength: 6)

            CircleIconButton(systemName: "trash.fill", size: 34, fill: Theme.red) {
                showDuplicates = true
            }
            CircleIconButton(systemName: "car.fill", size: 34, fill: Theme.orange) {
                store.filter = MediaFilter()
                store.filter.category = .screenshot
                store.albumIdentifiers = nil
                onOpenCompress()
            }
            CircleIconButton(systemName: "checkmark", size: 34, fill: Theme.green) {
                onOpenCompress()
            }
            CircleIconButton(systemName: "gearshape.fill", size: 34, fill: Theme.gray) {
                showSettings = true
            }
        }
        .padding(.vertical, 8)
    }

    private var compressCard: some View {
        Button(action: onOpenCompress) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    Image(systemName: "arrow.down.doc.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.blue)

                    Text("Compresser")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)

                    Spacer(minLength: 6)

                    if store.lifetimeSavedBytes > 0 {
                        Text("Économisé \(bytes(store.lifetimeSavedBytes))")
                            .font(.caption)
                            .foregroundStyle(Theme.green)
                    }
                }

                Text(bytes(librarySummary.potentialSavingsBytes))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .contentTransition(.numericText())

                Text("Bibliothèque plus petite, mêmes photos et vidéos")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)

                savingsBar

                HStack {
                    Text("Après \(bytes(afterBytes))")
                    Spacer()
                    Text("Aujourd'hui \(bytes(librarySummary.totalBytes))")
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(Theme.tertiaryText)

                if !topSavers.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(topSavers) { item in
                            previewThumb(
                                item,
                                badge: "-" + bytes(store.estimate(for: item).savingsBytes)
                            )
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard()
        }
        .buttonStyle(.plain)
        .matchedTransitionSource(id: HomeRoute.compress, in: zoomNamespace)
    }

    private var savingsBar: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let fraction = remainingFraction
            HStack(spacing: 3) {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Theme.blue, Theme.green],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(8, width * fraction))
                Capsule()
                    .fill(Color.white.opacity(0.14))
            }
        }
        .frame(height: 10)
    }

    private var remainingFraction: Double {
        let total = librarySummary.totalBytes
        guard total > 0 else { return 0 }
        let saved = min(librarySummary.potentialSavingsBytes, total)
        return Double(total - saved) / Double(total)
    }

    private var afterBytes: Int64 {
        max(0, librarySummary.totalBytes - librarySummary.potentialSavingsBytes)
    }

    private var duplicatesCard: some View {
        Button {
            showDuplicates = true
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.on.square")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.blue)
                        Text("Doublons")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    }

                    Text(store.hasScannedDuplicates ? bytes(store.duplicateSavings) : "—")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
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
                    ZStack {
                        HStack(spacing: -14) {
                            previewThumb(group.items[0], badge: nil)
                            previewThumb(group.items[1], badge: nil)
                        }
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(Theme.green))
                            .overlay(Circle().stroke(.black.opacity(0.35), lineWidth: 2))
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard()
        }
        .buttonStyle(.plain)
    }

    private var clutterCard: some View {
        Button {
            store.filter = MediaFilter()
            store.filter.category = .screenshot
            store.albumIdentifiers = nil
            onOpenCompress()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.amber)
                    Text("Encombrement")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer(minLength: 6)
                    Text("\(screenshots.count) éléments")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }

                if screenshots.isEmpty {
                    Text("Aucune capture d'écran dans votre bibliothèque.")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                } else {
                    HStack(spacing: 8) {
                        ForEach(Array(screenshots.prefix(4))) { item in
                            previewThumb(item, badge: nil)
                        }
                        Spacer(minLength: 0)
                    }
                }

                Text(bytes(screenshotBytes))
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard()
        }
        .buttonStyle(.plain)
    }

    private var reviewCard: some View {
        Button {
            store.filter = MediaFilter()
            store.filter.excludeOptimized = true
            store.albumIdentifiers = nil
            onOpenCompress()
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.draw.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.blue)
                        Text("À revoir")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    }

                    Text("\(reviewItems.count)")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)

                    Text("Encore rentables à compresser")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }

                Spacer(minLength: 0)

                ZStack {
                    ForEach(Array(topSavers.prefix(3).enumerated()), id: \.element.id) { index, item in
                        previewThumb(item, badge: nil)
                            .rotationEffect(.degrees(Double(index) * 7 - 7))
                            .offset(x: CGFloat(index) * 10, y: CGFloat(abs(index - 1)) * 4)
                    }
                }
                .frame(width: 92, height: 68)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard()
        }
        .buttonStyle(.plain)
    }

    private var contactCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.green)
                Text("Nous contacter")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
            }

            HStack(alignment: .bottom, spacing: 10) {
                Text("Un bug ? Il manque quelque chose ?")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        Theme.surfaceElevated,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )

                Spacer(minLength: 0)

                Button {
                    if let url = URL(string: "https://github.com/Leboxis/hevc-open/issues") {
                        openURL(url)
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "bubble.left.fill")
                        Text("Écrire")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Theme.green, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
    }

    private func previewThumb(_ item: MediaItem, badge: String?) -> some View {
        MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 180, height: 180))
            .frame(width: 62, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .bottom) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.62), in: Capsule())
                        .padding(4)
                }
            }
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

    private func bytes(_ value: Int64) -> String {
        value.formatted(.byteCount(style: .file))
    }
}