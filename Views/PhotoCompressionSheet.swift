import SwiftUI

struct PhotoCompressionSheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var settings: PhotoCompressionSettings { store.photoSettings }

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
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    CircleIconButton(systemName: "xmark", size: 34) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("Compression photo")
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    CircleIconButton(systemName: "arrow.counterclockwise", size: 34) {
                        store.photoSettings = PhotoCompressionSettings()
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
                        store.selectPhotoLevel(level)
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
            StatRow(title: "Qualité", value: settings.level.photoQualityLabel)
            divider
            StatRow(title: "Résolution", value: settings.resolutionLabel)
            divider

            HStack {
                Text("Format")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                Spacer(minLength: 12)
                Menu {
                    Picker("Format", selection: formatBinding) {
                        ForEach(ImageFormat.allCases.filter(\.isAvailable)) { format in
                            Text(format.displayName).tag(format)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    HStack(spacing: 6) {
                        Text(settings.format.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
            }
            .padding(.vertical, 10)

            divider

            HStack {
                Text("Conserver le Live Photo")
                    .font(.subheadline)
                    .foregroundStyle(.white)
                Spacer(minLength: 12)
                Toggle("", isOn: keepLivePhotoBinding)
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
        Text("S'applique à toutes les photos.")
            .font(.caption)
            .foregroundStyle(Theme.tertiaryText)
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.stroke)
            .frame(height: 1)
    }

    private var formatBinding: Binding<ImageFormat> {
        Binding(
            get: { store.photoSettings.format },
            set: {
                store.photoSettings.format = $0
                store.imageFormat = $0
            }
        )
    }

    private var keepLivePhotoBinding: Binding<Bool> {
        Binding(
            get: { store.photoSettings.keepLivePhoto },
            set: { store.photoSettings.keepLivePhoto = $0 }
        )
    }
}