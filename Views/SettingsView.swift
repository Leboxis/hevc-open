import SwiftUI

struct SettingsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var showDuplicates = false

    private var previewVideoEstimate: CompressionEstimate? {
        guard let video = store.previewVideo else { return nil }
        return store.estimate(for: video)
    }

    var body: some View {
        @Bindable var store = store

        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    compressionPreview
                    settingsSection("Output") {
                        formatRow(.heic)
                        Divider().overlay(Theme.stroke)
                        formatRow(.avif)
                        Divider().overlay(Theme.stroke)

                        Toggle(isOn: $store.replaceOriginals) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Delete originals after compression")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text("You always confirm first. Originals go to Recently Deleted.")
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryText)
                            }
                        }
                        .tint(Theme.blue)
                        .padding(.vertical, 10)

                        Divider().overlay(Theme.stroke)

                        HStack {
                            Text("Image quality")
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryText)
                            Spacer()
                            Text("\(Int(CompressionPreset.imageCompressionQuality(for: store.quality) * 100))%")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(.vertical, 10)
                    }
                    settingsSection("Tools") {
                        Button {
                            showDuplicates = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "square.on.square")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.blue)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Find duplicates")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                    Text("SHA-256 exact matches and Vision similarity.")
                                        .font(.caption)
                                        .foregroundStyle(Theme.secondaryText)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.secondaryText)
                            }
                            .padding(.vertical, 13)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    settingsSection("Privacy") {
                        infoRow(
                            icon: "lock.shield",
                            title: "100% on-device",
                            subtitle: "No account, no analytics, no upload."
                        )
                        Divider().overlay(Theme.stroke)
                        infoRow(
                            icon: "photo",
                            title: "Photo library",
                            subtitle: "Read-write access saves verified copies only."
                        )
                        Divider().overlay(Theme.stroke)
                        Link(destination: URL(string: "https://github.com/Leboxis/hevc-open")!) {
                            HStack(spacing: 12) {
                                Image(systemName: "chevron.left.forwardslash.chevron.right")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.blue)
                                    .frame(width: 24)
                                Text("Source code")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.secondaryText)
                            }
                            .padding(.vertical, 13)
                        }
                    }
                    settingsSection("About") {
                        StatRow(title: "Version", value: AppVersion.short)
                        Divider().overlay(Theme.stroke)
                        StatRow(title: "Engine", value: "HEVC · HEIC · Vision")
                    }

                    Text("HEVCut Open is an independent open-source project, not affiliated with HEVCut.")
                        .font(.caption2)
                        .foregroundStyle(Theme.tertiaryText)
                        .padding(.horizontal, 4)
                }
                .padding(20)
                .padding(.bottom, 30)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .fullScreenCover(isPresented: $showDuplicates) {
            DuplicatesView()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CircleIconButton(systemName: "xmark") {
                    dismiss()
                }
                Spacer()
            }

            Text("Settings")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)

            Text("Compression, output and privacy.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private var compressionPreview: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SectionLabel(title: "Compression")
                Spacer()
                Text("\(Int(store.quality * 100))%")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
            }

            if let video = store.previewVideo, let estimate = previewVideoEstimate {
                HStack(spacing: 12) {
                    MediaThumbnail(identifier: video.id, targetSize: CGSize(width: 220, height: 220))
                        .frame(width: 76, height: 76)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(video.originalFilename ?? L10n.text("Video"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(video.detailSubtitle)
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)

                        Text("\(video.byteCountLabel) → \(estimate.estimatedSizeLabel)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.white)
                            .contentTransition(.numericText())
                    }

                    Spacer(minLength: 6)

                    Text(estimate.savingsLabel)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Theme.blue, in: Capsule())
                }
                .animation(.snappy, value: store.quality)

                Text("Largest video in your library · the estimate follows the quality slider.")
                    .font(.caption2)
                    .foregroundStyle(Theme.tertiaryText)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No video in your library yet.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("The live size estimate appears here as soon as a video is available.")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            }

            VStack(spacing: 8) {
                QualitySlider(
                    value: Binding(
                        get: { store.quality },
                        set: { store.setQuality($0) }
                    )
                )
                .disabled(store.isCompressing)

                HStack {
                    Text("Smaller")
                    Spacer()
                    Text("Sharper")
                }
                .font(.caption2)
                .foregroundStyle(Theme.tertiaryText)
            }

            presetChips
                .disabled(store.isCompressing)

            HStack(spacing: 6) {
                featurePill("HEVC")
                featurePill("10-bit HDR")
                featurePill("Audio passthrough")
            }
        }
        .padding(18)
        .surfaceCard()
    }

    private var presetChips: some View {
        HStack(spacing: 6) {
            ForEach(CompressionPreset.all) { preset in
                Button {
                    store.selectPreset(preset)
                } label: {
                    Text(preset.shortName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(store.preset.id == preset.id ? .white : Theme.secondaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            store.preset.id == preset.id ? Theme.blue : Color.white.opacity(0.07),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(preset.name)
            }

            if store.isCustomQuality {
                Text("Custom")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.amber)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Theme.amber.opacity(0.12), in: Capsule())
            }

            Spacer(minLength: 0)
        }
    }

    private func featurePill(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.05), in: Capsule())
    }

    @ViewBuilder
    private func settingsSection<Content: View>(
        _ title: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(title: title)
            VStack(spacing: 0) {
                content()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .surfaceCard(cornerRadius: 20)
        }
    }

    private func formatRow(_ format: ImageFormat) -> some View {
        Button {
            guard format.isAvailable else { return }
            store.imageFormat = format
        } label: {
            HStack(spacing: 12) {
                Image(systemName: format == .heic ? "photo" : "sparkles")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(format.isAvailable ? Theme.blue : Theme.tertiaryText)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(format.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(format.isAvailable ? .white : Theme.tertiaryText)
                    if !format.isAvailable {
                        Text("libavif integration pending")
                            .font(.caption2)
                            .foregroundStyle(Theme.tertiaryText)
                    }
                }
                Spacer()
                if store.imageFormat == format, format.isAvailable {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.blue)
                }
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!format.isAvailable)
    }

    private func infoRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.blue)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
    }
}
