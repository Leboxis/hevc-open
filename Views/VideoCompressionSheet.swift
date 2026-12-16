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
                    Text("Video compression")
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
        Picker("Level", selection: levelBinding) {
            ForEach(CompressionLevel.allCases) { level in
                Text(level.title).tag(level)
            }
        }
        .pickerStyle(.segmented)
    }

    private var parametersCard: some View {
        VStack(spacing: 0) {
            StatRow(title: "Quality", value: settings.level.videoQualityLabel)
            divider
            StatRow(title: "Resolution", value: settings.resolutionLabel)
            divider
            StatRow(title: "Frame rate", value: settings.frameRateLabel)
            divider

            HStack {
                Text("Keep original resolution")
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

    private var footer: some View {
        Text("Applies to all videos.")
            .font(.caption)
            .foregroundStyle(Theme.tertiaryText)
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.stroke)
            .frame(height: 1)
    }

    private var levelBinding: Binding<CompressionLevel> {
        Binding(
            get: { store.videoSettings.level },
            set: { store.selectVideoLevel($0) }
        )
    }

    private var keepResolutionBinding: Binding<Bool> {
        Binding(
            get: { store.videoSettings.keepOriginalResolution },
            set: { store.videoSettings.keepOriginalResolution = $0 }
        )
    }
}
