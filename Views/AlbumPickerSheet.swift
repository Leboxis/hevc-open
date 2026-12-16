import SwiftUI

struct AlbumPickerSheet: View {
    let item: MediaItem

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var newAlbumName = ""
    @State private var isCreating = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header

                    if store.availableAlbums.isEmpty {
                        Text("Aucun album pour l'instant. Créez-en un ci-dessous.")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(store.availableAlbums) { album in
                                Button {
                                    Task {
                                        await store.addToAlbum(album.id, item: item)
                                        dismiss()
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "rectangle.stack")
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(Theme.blue)
                                            .frame(width: 24)

                                        Text(album.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)

                                        Spacer(minLength: 8)

                                        Text("\(album.count)")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(Theme.secondaryText)

                                        Image(systemName: "plus.circle.fill")
                                            .font(.system(size: 16, weight: .semibold))
                                            .foregroundStyle(Theme.green)
                                    }
                                    .padding(.vertical, 13)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if album.id != store.availableAlbums.last?.id {
                                    Divider().overlay(Theme.stroke)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                        .surfaceCard(cornerRadius: 20)
                        .padding(.horizontal, 16)
                    }

                    createSection
                }
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    CircleIconButton(systemName: "xmark", size: 34) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text("Ajouter à un album")
                        .font(.headline)
                        .foregroundStyle(.white)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.background)
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.originalFilename ?? (item.isVideo ? "Vidéo" : "Photo"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)

            Text("Choisissez un album existant ou créez-en un nouveau.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private var createSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(title: "Nouvel album")

            HStack(spacing: 10) {
                TextField("Nom de l'album", text: $newAlbumName)
                    .textInputAutocapitalization(.sentences)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.06), in: Capsule())

                Button {
                    let name = newAlbumName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty, !isCreating else { return }
                    isCreating = true
                    Task {
                        await store.createAlbum(named: name, item: item)
                        isCreating = false
                        dismiss()
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(
                            newAlbumName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? Theme.gray
                                : Theme.blue,
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .disabled(newAlbumName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isCreating)
            }
        }
        .padding(.horizontal, 16)
    }
}
