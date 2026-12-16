import AVFoundation
import Combine
import SwiftUI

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

    private let ticker = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    init(item: MediaItem) {
        self.item = item
        _isFavorite = State(initialValue: item.isFavorite)
    }

    private var estimate: CompressionEstimate {
        store.estimate(for: item)
    }

    private var title: String {
        item.isVideo ? L10n.text("Video details") : L10n.text("Photo details")
    }

    var body: some View {
        ZStack(alignment: .top) {
            backdrop

            ScrollView {
                VStack(spacing: 16) {
                    previewCard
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
        .onReceive(ticker) { _ in
            refreshPlayback()
        }
        .onDisappear {
            player?.pause()
            if let playbackURL {
                try? FileManager.default.removeItem(at: playbackURL)
            }
        }
        .confirmationDialog(
            "Delete original?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete original", role: .destructive) {
                Task {
                    await store.deleteOriginal(item)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The original moves to Recently Deleted for 30 days. Compressed copies are kept.")
        }
    }

    private var backdrop: some View {
        ZStack {
            Theme.background

            MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 700, height: 1400))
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

    private var previewCard: some View {
        ZStack(alignment: .topLeading) {
            previewSurface

            if item.isVideo {
                Image(systemName: "video.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(.black.opacity(0.35), in: Circle())
                    .padding(12)
            }

            if item.isVideo {
                VStack {
                    Spacer()
                    playbackControls
                }
                .padding(10)
            }
        }
        .frame(height: 260)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var previewSurface: some View {
        if item.isVideo, let player {
            PlayerSurface(player: player)
                .background(Color.black)
        } else {
            MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 900, height: 900))
        }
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
                    .fill(Color.white)
                    .frame(width: max(4, width * fraction), height: 4)

                Capsule()
                    .fill(Color.white)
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

                Text(L10n.format("Save %lld%%", estimate.savingsPercent))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.green)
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
                value: item.originalFilename ?? (item.isVideo ? L10n.text("Video") : L10n.text("Photo")),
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
                    infoRow(icon: "sun.max", value: L10n.format("ISO %lld", iso))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .glassCard()
    }

    private func locationCard(_ coordinate: GeoCoordinate) -> some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x1B2A36), Color(hex: 0x0D151B)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Capsule()
                .fill(Color.white.opacity(0.06))
                .frame(width: 280, height: 10)
                .rotationEffect(.degrees(-18))
                .offset(x: -30, y: -20)

            Capsule()
                .fill(Color.white.opacity(0.05))
                .frame(width: 240, height: 8)
                .rotationEffect(.degrees(24))
                .offset(x: 40, y: 24)

            Circle()
                .fill(Theme.blue)
                .frame(width: 14, height: 14)
                .overlay(Circle().stroke(.white, lineWidth: 3))
                .shadow(color: .black.opacity(0.45), radius: 8, y: 2)

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Text(coordinateLabel(coordinate))
                        .font(.system(size: 12, weight: .semibold))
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
                    Text("Keep")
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
                    Text("Compress")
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
        guard item.pixelWidth > 0, item.pixelHeight > 0 else { return L10n.text("Unknown") }
        return "\(item.pixelWidth) × \(item.pixelHeight)"
    }

    private var frameRateLabel: String? {
        guard item.isVideo, item.frameRate > 0 else { return nil }
        return L10n.format("%@ fps", item.frameRate.formatted(.number.precision(.fractionLength(0...2))))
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
