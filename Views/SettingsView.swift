import SwiftUI

struct SettingsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var showDuplicates = false

    var body: some View {
        @Bindable var store = store

        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header

                    settingsSection("Compression preset") {
                        ForEach(CompressionPreset.all) { preset in
                            Button {
                                store.preset = preset
                            } label: {
                                presetRow(preset)
                            }
                            .buttonStyle(.plain)

                            if preset.id != CompressionPreset.all.last?.id {
                                Divider().overlay(Theme.stroke)
                            }
                        }
                    }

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
                        infoRow(icon: "lock.shield", title: "100% on-device", subtitle: "No account, no analytics, no upload.")
                        Divider().overlay(Theme.stroke)
                        infoRow(icon: "photo", title: "Photo library", subtitle: "Read-write access is used to save verified copies.")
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
                        StatRow(title: "Version", value: "0.2.0")
                        Divider().overlay(Theme.stroke)
                        StatRow(title: "Build", value: "Step 2–4")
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
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                CircleIconButton(systemName: "xmark") {
                    dismiss()
                }
                Spacer()
            }
            Text("Settings")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)
        }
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

    private func presetRow(_ preset: CompressionPreset) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(preset.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(preset.summary)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            if store.preset.id == preset.id {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.blue)
            }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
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
