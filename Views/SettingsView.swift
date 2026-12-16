import SwiftUI

struct SettingsView: View {
    var onClose: (() -> Void)? = nil

    @Environment(LibraryStore.self) private var store

    @State private var showDuplicates = false

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    private var handledSummary: String {
        switch store.handledCount {
        case 0: "Aucun média masqué pour l'instant."
        case 1: "1 média masqué après compression ou swipe."
        default: "\(store.handledCount) médias masqués après compression ou swipe."
        }
    }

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
                    settingsSection("Sortie") {
                        formatRow(.heic)
                        Divider().overlay(Theme.stroke)
                        formatRow(.avif)
                        Divider().overlay(Theme.stroke)

                        Toggle(isOn: $store.replaceOriginals) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Supprimer les originaux après compression")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text("Vous confirmez toujours d'abord. Les originaux rejoignent Supprimés récemment.")
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryText)
                            }
                        }
                        .tint(Theme.blue)
                        .padding(.vertical, 10)

                        Divider().overlay(Theme.stroke)

                        HStack {
                            Text("Qualité d'image")
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryText)
                            Spacer()
                            Text("\(Int(CompressionPreset.imageCompressionQuality(for: store.quality) * 100))%")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(.vertical, 10)
                    }
                    settingsSection("Outils") {
                        Button {
                            showDuplicates = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "square.on.square")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.blue)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Trouver les doublons")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                    Text("Correspondances exactes SHA-256 et similarité Vision.")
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
                    settingsSection("Médias traités") {
                        Button {
                            store.restoreHandledItems()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.blue)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Réafficher les médias traités")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                    Text(handledSummary)
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryText)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 13)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(store.handledCount == 0)
                    }
                    settingsSection("Confidentialité") {
                        infoRow(
                            icon: "lock.shield",
                            title: "100% sur l'appareil",
                            subtitle: "Sans compte, sans analytics, sans envoi."
                        )
                        Divider().overlay(Theme.stroke)
                        infoRow(
                            icon: "photo",
                            title: "Photothèque",
                            subtitle: "L'accès en lecture-écriture n'enregistre que des copies vérifiées.",
                        )
                        Divider().overlay(Theme.stroke)
                        Link(destination: URL(string: "https://github.com/Leboxis/hevc-open")!) {
                            HStack(spacing: 12) {
                                Image(systemName: "chevron.left.forwardslash.chevron.right")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.blue)
                                    .frame(width: 24)
                                Text("Code source")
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
                    settingsSection("À propos") {
                        StatRow(title: "Version", value: appVersion)
                        Divider().overlay(Theme.stroke)
                        StatRow(title: "Moteur", value: "HEVC · HEIC · Vision")
                    }

                    Text("HEVCut Open est un projet open-source indépendant, sans lien avec HEVCut.")
                        .font(.caption2)
                        .foregroundStyle(Theme.tertiaryText)
                        .padding(.horizontal, 4)
                }
                .padding(20)
                .padding(.bottom, 30)
            }
        }
        .fullScreenCover(isPresented: $showDuplicates) {
            DuplicatesView()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if let onClose {
                    CircleIconButton(systemName: "chevron.left", size: 40, action: onClose)
                }
                Spacer()
            }

            Text("Réglages")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)

            Text("Compression, sortie et confidentialité.")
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
                        Text(video.originalFilename ?? "Vidéo")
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

                Text("Plus grande vidéo de votre bibliothèque · l'estimation suit le curseur de qualité.")
                    .font(.caption2)
                    .foregroundStyle(Theme.tertiaryText)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pas encore de vidéo dans votre bibliothèque.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("L'estimation de taille apparaîtra dès qu'une vidéo sera disponible.")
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
                    Text("Plus petit")
                    Spacer()
                    Text("Plus net")
                }
                .font(.caption2)
                .foregroundStyle(Theme.tertiaryText)
            }

            presetChips
                .disabled(store.isCompressing)

            HStack(spacing: 6) {
                featurePill("HEVC")
                featurePill("10-bit HDR")
                featurePill("Audio direct")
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
                Text("Personnalisé")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.amber)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Theme.amber.opacity(0.12), in: Capsule())
            }

            Spacer(minLength: 0)
        }
    }

    private func featurePill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.05), in: Capsule())
    }

    @ViewBuilder
    private func settingsSection<Content: View>(
        _ title: String,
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
                        Text("intégration libavif à venir")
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