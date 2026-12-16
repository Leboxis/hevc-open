import SwiftUI

struct VideoCompressionSheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var settings: VideoCompressionSettings { store.videoSettings }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    levelPicker
                    parametersCard
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Color.clear)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    CircleIconButton(systemName: "xmark", size: 34) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("Compression vidéo")
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    CircleIconButton(systemName: "arrow.counterclockwise", size: 34) {
                        store.videoSettings = VideoCompressionSettings()
                    }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationBackground(.ultraThinMaterial)
        .presentationDragIndicator(.visible)
    }

    private var levelPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CompressionLevel.allCases) { level in
                    let isSelected = settings.level == level
                    Button {
                        store.selectVideoLevel(level)
                    } label: {
                        Text(level.title)
                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? Theme.background : Theme.secondaryText)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background {
                                if isSelected {
                                    Capsule().fill(.white)
                                } else {
                                    Capsule().fill(Theme.surfaceElevated)
                                }
                            }
                            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var parametersCard: some View {
        VStack(spacing: 0) {
            StatRow(title: "Qualité", value: settings.level.videoQualityLabel)
            divider
            StatRow(title: "Résolution", value: settings.resolutionLabel)
            divider

            HStack {
                Text("Cadence")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                Spacer(minLength: 12)
                Picker("Cadence", selection: frameRateBinding) {
                    ForEach(FrameRatePreference.allCases) { preference in
                        Text(preference.title).tag(preference)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
            }
            .padding(.vertical, 10)
            divider
            Text(settings.frameRateLabel)
                .font(.caption)
                .foregroundStyle(Theme.tertiaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 10)

            HStack {
                Text("Conserver la résolution d'origine")
                    .font(.subheadline)
                    .foregroundStyle(.white)
                Spacer(minLength: 12)
                Toggle("", isOn: keepResolutionBinding)
                    .labelsHidden()
                    .tint(Theme.green)
            }
            .padding(.vertical, 10)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .surfaceCard(cornerRadius: 22)
    }

    private var frameRateBinding: Binding<FrameRatePreference> {
        Binding(
            get: { store.videoSettings.frameRatePreference },
            set: { store.videoSettings.frameRatePreference = $0 }
        )
    }

    private var footer: some View {
        Text("S'applique à toutes les vidéos.")
            .font(.caption)
            .foregroundStyle(Theme.tertiaryText)
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.stroke)
            .frame(height: 1)
    }

    private var keepResolutionBinding: Binding<Bool> {
        Binding(
            get: { store.videoSettings.keepOriginalResolution },
            set: { store.videoSettings.keepOriginalResolution = $0 }
        )
    }
}