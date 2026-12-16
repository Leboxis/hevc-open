import SwiftUI

struct CompareView: View {
    let group: DuplicateGroup

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var index = 0
    @State private var dragOffset: CGSize = .zero
    @State private var favoriteOverrides: [String: Bool] = [:]
    @State private var showTrashConfirmation = false
    @State private var isDeciding = false

    private var items: [MediaItem] { group.items }
    private var currentItem: MediaItem? { items.indices.contains(index) ? items[index] : nil }
    private var nextItem: MediaItem? { items.indices.contains(index + 1) ? items[index + 1] : nil }
    private var isFinished: Bool { index >= items.count }

    var body: some View {
        ZStack {
            background

            if isFinished {
                completion
            } else {
                content
            }
        }
        .confirmationDialog(
            "Mark every item for deletion?",
            isPresented: $showTrashConfirmation,
            titleVisibility: .visible
        ) {
            Button(L10n.format("Mark all %lld items", items.count), role: .destructive) {
                store.selectedDuplicateIDs.formUnion(items.map(\.id))
                withAnimation(.easeInOut(duration: 0.25)) {
                    index = items.count
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var background: some View {
        ZStack {
            Theme.background
            if let currentItem {
                MediaThumbnail(identifier: currentItem.id, targetSize: CGSize(width: 700, height: 1400))
                    .scaleEffect(1.3)
                    .blur(radius: 55)
            }
            Color.black.opacity(0.55)
        }
        .ignoresSafeArea()
    }

    private var content: some View {
        VStack(spacing: 0) {
            HStack {
                CircleIconButton(systemName: "chevron.left") {
                    dismiss()
                }
                Spacer()
                Text("\(min(index + 1, items.count)) / \(items.count)")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)

            Spacer(minLength: 8)

            cardStack
                .frame(height: 440)

            Spacer(minLength: 6)

            Text("Swipe left to delete · right to keep")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .padding(.bottom, 14)

            controls
                .disabled(isDeciding)
                .padding(.bottom, 18)
        }
    }

    private var cardStack: some View {
        ZStack {
            if let nextItem {
                photoCard(
                    nextItem,
                    counter: index + 1,
                    tilt: 3.5,
                    x: 26,
                    scale: 0.94
                )
                .allowsHitTesting(false)
            }

            if let currentItem {
                photoCard(
                    currentItem,
                    counter: index,
                    tilt: dragOffset.width / 24,
                    x: dragOffset.width,
                    scale: 1
                )
                .gesture(dragGesture)
                .overlay {
                    if dragOffset.width < -40 {
                        stamp(L10n.text("DELETE"), color: Theme.red)
                            .rotationEffect(.degrees(8))
                            .offset(x: -48, y: -60)
                    } else if dragOffset.width > 40 {
                        stamp(L10n.text("KEEP"), color: Theme.green)
                            .rotationEffect(.degrees(-8))
                            .offset(x: 48, y: -60)
                    }
                }

                Button {
                    decide(delete: true)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 58, height: 58)
                        .background(Theme.red, in: Circle())
                        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                }
                .buttonStyle(.plain)
                .disabled(isDeciding)
                .offset(x: -92, y: 18)
            }
        }
    }

    private func photoCard(
        _ item: MediaItem,
        counter: Int,
        tilt: Double,
        x: CGFloat,
        scale: CGFloat
    ) -> some View {
        ZStack(alignment: .topLeading) {
            MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 800, height: 1000))

            LinearGradient(
                colors: [.black.opacity(0.42), .clear, .black.opacity(0.52)],
                startPoint: .top,
                endPoint: .bottom
            )

            Text("\(counter) / \(items.count)")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.black.opacity(0.35), in: Capsule())
                .padding(12)

            VStack {
                Spacer()
                HStack {
                    heartButton(item)
                    Spacer()
                }
            }
            .padding(12)
        }
        .frame(width: 320, height: 400)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.55), radius: 24, y: 14)
        .rotationEffect(.degrees(tilt))
        .offset(x: x)
        .scaleEffect(scale)
    }

    private func heartButton(_ item: MediaItem) -> some View {
        let isFavorite = favoriteOverrides[item.id] ?? item.isFavorite

        return Button {
            let newValue = !isFavorite
            favoriteOverrides[item.id] = newValue
            Task { await store.toggleFavorite(item) }
        } label: {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isFavorite ? Theme.red : .white)
                .glassCircle(size: 34)
        }
        .buttonStyle(.plain)
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard !isDeciding else { return }
                dragOffset = value.translation
            }
            .onEnded { value in
                guard !isDeciding else { return }
                if value.translation.width < -110 {
                    decide(delete: true)
                } else if value.translation.width > 110 {
                    decide(delete: false)
                } else {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    private var controls: some View {
        HStack(spacing: 18) {
            CircleIconButton(systemName: "arrow.uturn.backward", size: 46) {
                undo()
            }
            .opacity(index == 0 ? 0.4 : 1)
            .disabled(index == 0)

            Button {
                decide(delete: true)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 62, height: 62)
                    .background(Theme.red, in: Circle())
            }
            .buttonStyle(.plain)

            Button {
                decide(delete: false)
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 62, height: 62)
                    .background(Theme.green, in: Circle())
            }
            .buttonStyle(.plain)

            CircleIconButton(systemName: "trash", size: 46) {
                showTrashConfirmation = true
            }
        }
    }

    private var completion: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 50, weight: .light))
                .foregroundStyle(Theme.green)

            Text("Review complete")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)

            Text("Your choices are reflected in the selection. Nothing is deleted until you confirm in Duplicates.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)

            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 220, height: 52)
                    .background(Theme.blue, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
    }

    private func stamp(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 26, weight: .heavy))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(color, lineWidth: 3)
            )
    }

    private func decide(delete: Bool) {
        guard !isDeciding, let currentItem else { return }
        isDeciding = true

        if delete {
            store.selectedDuplicateIDs.insert(currentItem.id)
        } else {
            store.selectedDuplicateIDs.remove(currentItem.id)
        }

        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            dragOffset = CGSize(width: delete ? -620 : 620, height: 0)
        }

        Task {
            try? await Task.sleep(for: .milliseconds(190))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                index += 1
                dragOffset = .zero
            }
            isDeciding = false
        }
    }

    private func undo() {
        guard !isDeciding, index > 0 else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
            index -= 1
            dragOffset = .zero
        }
    }
}
