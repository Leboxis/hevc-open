import AVFoundation
import Combine
import MapKit
import SwiftUI
import UIKit

struct MediaDetailsSheet: View {
    let item: MediaItem

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var isFavorite: Bool
    @State private var showDeleteConfirmation = false
    @State private var player: AVPlayer?
    @State private var playbackURL: URL?
    @State private var isPlaying = false
    @State private var isMuted = false
    @State private var position: Double = 0
    @State private var isScrubbing = false
    @State private var capture: CaptureMetadata?
    @State private var preview: CompressionPreview?
    @State private var isLoadingPreview = false
    @State private var comparisonOriginal: AVPlayer?
    @State private var comparisonCompressed: AVPlayer?
    @State private var comparisonDuration: TimeInterval = 0
    @State private var isComparisonPlaying = true
    @State private var dividerFraction = 0.5
    @State private var showComparison = true

    @State private var ticker = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    init(item: MediaItem) {
        self.item = item
        _isFavorite = State(initialValue: item.isFavorite)
    }

    private var predictedEstimate: CompressionEstimate {
        store.estimate(for: item)
    }

    private var estimate: CompressionEstimate {
        guard let measured = preview?.measuredBytes else { return predictedEstimate }
        return CompressionEstimate(
            sourceBytes: item.byteCount,
            estimatedBytes: min(measured, item.byteCount)
        )
    }

    private var previewKey: String {
        let options = store.compressionOptions
        return [
            item.id,
            String(format: "%.3f", options.videoQuality),
            String(format: "%.3f", options.imageQuality),
            options.effectiveImageFormat.rawValue,
            options.maxLongEdge.map(String.init) ?? "-",
            options.maxFrameRate.map { String(format: "%.0f", $0) } ?? "-",
            String(options.maxImagePixel)
        ].joined(separator: "|")
    }

    private var title: String {
        item.isVideo ? "Détails vidéo" : "Détails photo"
    }

    var body: some View {
        ZStack(alignment: .top) {
            backdrop

            ScrollView {
                VStack(spacing: 16) {
                    previewCard
                    if let preview {
                        previewCaption(preview)
                    }
                    estimateCard
                    metadataCard
                    if let coordinate = item.coordinate {
                        locationCard(coordinate)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 84)
                .padding(.bottom, 132)
            }
            .scrollIndicators(.hidden)

            header
        }
        .overlay(alignment: .bottom) {
            actionBar
        }
        .presentationDetents([.large])
        .presentationBackground(Theme.background)
        .task {
            await loadCaptureMetadata()
        }
        .task {
            await loadPlayer()
        }
        .task(id: previewKey) {
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            await loadPreview()
        }
        .onReceive(ticker) { _ in
            refreshPlayback()
        }
        .onDisappear {
            player?.pause()
            comparisonOriginal?.pause()
            comparisonCompressed?.pause()
            if let playbackURL {
                try? FileManager.default.removeItem(at: playbackURL)
            }
        }
        .confirmationDialog(
            "Supprimer l'original ?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Supprimer l'original", role: .destructive) {
                Task {
                    await store.deleteOriginal(item)
                    dismiss()
                }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("L'original rejoint Supprimés récemment pendant 30 jours. Les copies compressées sont conservées.")
        }
    }

    private var backdrop: some View {
        ZStack {
            Theme.background

            MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 300, height: 600))
                .scaleEffect(1.5)
                .blur(radius: 60)
                .opacity(0.55)

            LinearGradient(
                colors: [.black.opacity(0.45), .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        ZStack {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)

            HStack(spacing: 12) {
                CircleIconButton(systemName: "chevron.left") {
                    dismiss()
                }

                Spacer(minLength: 0)

                HStack(spacing: 2) {
                    Button {
                        toggleFavorite()
                    } label: {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(isFavorite ? Theme.red : .white)
                            .frame(width: 40, height: 40)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        showDeleteConfirmation = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var usesComparison: Bool {
        preview != nil && (showComparison || !item.isVideo)
    }

    private var previewAspect: CGFloat {
        guard item.pixelWidth > 0, item.pixelHeight > 0 else { return 3.0 / 4.0 }
        return CGFloat(item.pixelWidth) / CGFloat(item.pixelHeight)
    }

    private var previewHeight: CGFloat {
        let width = max(UIScreen.main.bounds.width - 32, 1)
        let ideal = width / max(previewAspect, 0.4)
        return min(max(ideal, 240), 460)
    }

    private var previewCard: some View {
        ZStack(alignment: .topTrailing) {
            previewSurface

            if item.isVideo {
                HStack {
                    previewModeToggle
                }
                .padding(10)
            }

            if item.isVideo, !usesComparison {
                VStack {
                    Spacer(minLength: 0)
                    playbackControls
                }
                .padding(10)
            }
        }
        .frame(height: previewHeight)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var previewSurface: some View {
        if usesComparison, let preview {
            comparisonSurface(preview)
        } else if item.isVideo, let player {
            PlayerSurface(player: player)
                .background(Color.black)
                .overlay {
                    if isLoadingPreview {
                        ProgressView().tint(.white)
                    }
                }
        } else {
            MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 420, height: 420))
                .overlay {
                    if isLoadingPreview {
                        ProgressView().tint(.white)
                    }
                }
        }
    }

    @ViewBuilder
    private func comparisonSurface(_ preview: CompressionPreview) -> some View {
        switch preview.content {
        case .photo(let original, let compressed):
            ComparisonSlider(
                fraction: $dividerFraction,
                before: {
                    Image(uiImage: original)
                        .resizable()
                        .scaledToFill()
                },
                after: {
                    Image(uiImage: compressed)
                        .resizable()
                        .scaledToFill()
                }
            )
        case .video:
            if let comparisonOriginal, let comparisonCompressed {
                ComparisonSlider(
                    fraction: $dividerFraction,
                    before: {
                        PlayerSurface(player: comparisonOriginal)
                    },
                    after: {
                        PlayerSurface(player: comparisonCompressed)
                    }
                )
            } else {
                ZStack {
                    MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 420, height: 420))
                    ProgressView().tint(.white)
                }
            }
        }
    }

    private var previewModeToggle: some View {
        HStack(spacing: 2) {
            previewModeButton("Comparer", isOn: showComparison) {
                setComparison(true)
            }
            previewModeButton("Lecture", isOn: !showComparison) {
                setComparison(false)
            }
        }
        .padding(3)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func previewModeButton(_ label: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isOn ? Theme.background : .white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isOn ? Color.white : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func previewCaption(_ preview: CompressionPreview) -> some View {
        HStack(spacing: 7) {
            Image(systemName: preview.isMeasured ? "checkmark.seal.fill" : "wand.and.stars")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(preview.isMeasured ? Theme.green : Theme.amber)

            Text(
                preview.isMeasured
                    ? "Encodé sur l'appareil avec vos réglages · \(preview.targetLabel)"
                    : "Cible d'encodage · \(preview.targetLabel)"
            )
            .font(.system(size: 11))
            .foregroundStyle(Theme.secondaryText)
            .lineLimit(2)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    private var playbackControls: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    togglePlayback()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)

                scrubber
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1))

            Button {
                toggleMute()
            } label: {
                Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.10), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var scrubber: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let fraction = item.duration > 0 ? min(max(position / item.duration, 0), 1) : 0

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(height: 4)

                Capsule()
                    .fill(Theme.green)
                    .frame(width: max(4, width * fraction), height: 4)

                Circle()
                    .fill(.white)
                    .frame(width: 14, height: 14)
                    .offset(x: min(max(width * fraction - 7, 0), max(width - 14, 0)))
            }
            .frame(height: 14)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isScrubbing = true
                        seek(to: min(max(value.location.x / width, 0), 1))
                    }
                    .onEnded { _ in
                        isScrubbing = false
                    }
            )
        }
        .frame(height: 14)
    }

    private var estimateCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(item.byteCountLabel)
                    .font(.system(size: 17, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)

                Image(systemName: "arrow.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)

                Text(estimate.estimatedSizeLabel)
                    .font(.system(size: 17, weight: .bold).monospacedDigit())
                    .foregroundStyle(Theme.green)
            }

            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.green)

                Text(estimate.savingsLabel)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(estimate.hasSavings ? Theme.green : Theme.secondaryText)
            }

            if let note = preview?.measurementNote {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .glassCard()
    }

    private var metadataCard: some View {
        VStack(spacing: 0) {
            if let date = item.creationDate {
                infoRow(
                    icon: "calendar",
                    value: "\(date.formatted(.dateTime.day().month(.abbreviated).year())) · \(date.formatted(.dateTime.hour().minute()))"
                )
                separator
            }

            infoRow(
                icon: "doc",
                value: item.originalFilename ?? (item.isVideo ? "Vidéo" : "Photo"),
                trailing: item.byteCountLabel
            )
            separator

            HStack(spacing: 10) {
                infoIcon("rectangle.split.2x1")

                Text(dimensionsLabel)
                    .font(.system(size: 15))
                    .foregroundStyle(.white)

                Spacer(minLength: 8)

                if !item.durationLabel.isEmpty {
                    infoIcon("clock")
                    Text(item.durationLabel)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .padding(.vertical, 13)

            if let fpsLabel = frameRateLabel {
                separator
                infoRow(icon: "film", value: fpsLabel)
            }

            if let capture, capture.hasDevice || capture.hasExposure {
                separator

                if let model = capture.cameraModel ?? capture.lensModel {
                    infoRow(icon: "camera", value: model)
                }

                if let iso = capture.iso {
                    if capture.cameraModel != nil || capture.lensModel != nil {
                        separator
                    }
                    infoRow(icon: "sun.max", value: "ISO \(iso)")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .glassCard()
    }

    private func locationCard(_ coordinate: GeoCoordinate) -> some View {
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude),
            span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)
        )

        return ZStack {
            Map(initialPosition: MapCameraPosition.region(region)) {
                Marker(
                    "Lieu de la capture",
                    coordinate: CLLocationCoordinate2D(
                        latitude: coordinate.latitude,
                        longitude: coordinate.longitude
                    )
                )
                .annotationTitles(.hidden)
            }
            .mapStyle(.standard)
            .allowsHitTesting(false)

            LinearGradient(
                colors: [.black.opacity(0.25), .black.opacity(0.55)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Text(coordinateLabel(coordinate))
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.45), in: Capsule())
                }
            }
            .padding(12)
        }
        .frame(height: 164)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Garder")
                        .font(.system(size: 17, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Theme.blue, in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                compress()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.to.line")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Compresser")
                        .font(.system(size: 17, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Theme.green, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(store.isCompressing)
            .opacity(store.isCompressing ? 0.55 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var separator: some View {
        Divider()
            .overlay(Color.white.opacity(0.06))
    }

    private var dimensionsLabel: String {
        guard item.pixelWidth > 0, item.pixelHeight > 0 else { return "Inconnue" }
        return "\(item.pixelWidth) × \(item.pixelHeight)"
    }

    private var frameRateLabel: String? {
        guard item.isVideo, item.frameRate > 0 else { return nil }
        return "\(item.frameRate.formatted(.number.precision(.fractionLength(0...2)))) fps"
    }

    private func coordinateLabel(_ coordinate: GeoCoordinate) -> String {
        String(format: "%.4f, %.4f", coordinate.latitude, coordinate.longitude)
    }

    private func infoIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
            .frame(width: 20)
    }

    private func infoRow(icon: String, value: String, trailing: String? = nil) -> some View {
        HStack(spacing: 10) {
            infoIcon(icon)

            Text(value)
                .font(.system(size: 15))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 8)

            if let trailing {
                Text(trailing)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 13)
    }

    @MainActor
    private func loadCaptureMetadata() async {
        guard capture == nil else { return }
        capture = await AppServices.library.captureMetadata(for: item.id)
    }

    @MainActor
    private func loadPreview() async {
        isLoadingPreview = true
        let options = store.compressionOptions
        let built = await CompressionPreviewService.shared.preview(for: item, options: options)
        preview = built
        prepareComparisonPlayers(for: built)
        isLoadingPreview = false
    }

    @MainActor
    private func prepareComparisonPlayers(for preview: CompressionPreview?) {
        comparisonOriginal?.pause()
        comparisonCompressed?.pause()
        comparisonOriginal = nil
        comparisonCompressed = nil
        comparisonDuration = 0

        guard case .video(let originalURL, let compressedURL, let clip)? = preview?.content else {
            return
        }

        let original = AVPlayer(url: originalURL)
        let compressed = AVPlayer(url: compressedURL)
        original.actionAtItemEnd = .none
        compressed.actionAtItemEnd = .none
        original.isMuted = true
        compressed.isMuted = true

        comparisonDuration = clip
        comparisonOriginal = original
        comparisonCompressed = compressed

        if usesComparison {
            startComparison()
        }
    }

    @MainActor
    private func setComparison(_ enabled: Bool) {
        showComparison = enabled
        guard item.isVideo else { return }
        if enabled {
            startComparison()
        } else {
            pauseComparison()
        }
    }

    @MainActor
    private func startComparison() {
        guard usesComparison else { return }
        isComparisonPlaying = true
        comparisonOriginal?.seek(to: .zero)
        comparisonCompressed?.seek(to: .zero)
        comparisonOriginal?.play()
        comparisonCompressed?.play()
    }

    @MainActor
    private func pauseComparison() {
        isComparisonPlaying = false
        comparisonOriginal?.pause()
        comparisonCompressed?.pause()
    }

    @MainActor
    private func syncComparison() {
        guard usesComparison, isComparisonPlaying,
              let original = comparisonOriginal,
              let compressed = comparisonCompressed else {
            return
        }

        let seconds = original.currentTime().seconds
        guard seconds.isFinite else { return }

        if comparisonDuration > 0, seconds >= comparisonDuration - 0.08 {
            original.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            compressed.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            original.play()
            compressed.play()
            return
        }

        let target = max(0, min(seconds, max(0, comparisonDuration - 0.05)))
        let other = compressed.currentTime().seconds
        if !other.isFinite || abs(other - target) > 0.12 {
            compressed.seek(
                to: CMTime(seconds: target, preferredTimescale: 600),
                toleranceBefore: .zero,
                toleranceAfter: .zero
            )
        }
    }

    @MainActor
    private func loadPlayer() async {
        guard item.isVideo, player == nil else { return }
        guard let source = await AppServices.library.videoSource(for: item.id) else { return }
        if source.isTemporary {
            playbackURL = source.url
        }
        player = AVPlayer(url: source.url)
    }

    @MainActor
    private func refreshPlayback() {
        guard item.isVideo else { return }
        syncComparison()
        guard let player else { return }
        isPlaying = player.rate > 0
        guard !isScrubbing else { return }
        let seconds = player.currentTime().seconds
        position = seconds.isFinite ? max(seconds, 0) : 0
    }

    @MainActor
    private func togglePlayback() {
        guard let player else { return }
        if player.rate > 0 {
            player.pause()
        } else {
            if item.duration > 0, position >= item.duration - 0.2 {
                seek(to: 0)
            }
            player.play()
        }
        isPlaying = player.rate > 0
    }

    @MainActor
    private func toggleMute() {
        guard let player else { return }
        isMuted.toggle()
        player.isMuted = isMuted
    }

    @MainActor
    private func seek(to fraction: Double) {
        guard let player, item.duration > 0 else { return }
        let target = CMTime(seconds: fraction * item.duration, preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        position = fraction * item.duration
    }

    @MainActor
    private func toggleFavorite() {
        isFavorite.toggle()
        Task {
            await store.toggleFavorite(item)
        }
    }

    @MainActor
    private func compress() {
        Task {
            await store.startCompression(deleteOriginalsApproved: false, items: [item])
            dismiss()
        }
    }
}

private struct GlassCardModifier: ViewModifier {
    var radius: CGFloat = 24

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }
}

private extension View {
    func glassCard(radius: CGFloat = 24) -> some View {
        modifier(GlassCardModifier(radius: radius))
    }
}