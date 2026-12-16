import SwiftUI

struct SwipeReviewView: View {
    let onClose: () -> Void

    @Environment(LibraryStore.self) private var store

    @State private var reviewedCount = 0
    @State private var queuedDeleteIDs: [String] = []
    @State private var history: [(id: String, queuedForDelete: Bool)] = []
    @State private var fillCard = true
    @State private var useBlurredBackground = true
    @State private var showDeleteConfirmation = false
    @State private var programmaticDirection: SwipeDirection?

    private var queue: [MediaItem] {
        let deletedSet = Set(queuedDeleteIDs)
        return store.visibleItems.filter { !deletedSet.contains($0.id) }
    }

    private var totalCount: Int {
        store.items.count
    }

    var body: some View {
        let pending = queue
        let current = pending.first
        let next = pending.count > 1 ? pending[1] : nil

        ZStack {
            backdrop(current: current)

            VStack(spacing: 14) {
                navigationBar

                if let item = current {
                    ZStack {
                        if let next {
                            SwipeCardContent(
                                item: next,
                                reviewedCount: reviewedCount + 1,
                                totalCount: totalCount,
                                fillCard: fillCard,
                                onToggleFavorite: {}
                            )
                            .scaleEffect(0.95)
                            .opacity(0.65)
                            .allowsHitTesting(false)
                        }

                        DraggableSwipeCard(
                            item: item,
                            reviewedCount: reviewedCount,
                            totalCount: totalCount,
                            fillCard: fillCard,
                            programmaticDirection: $programmaticDirection,
                            onKeep: { commitKeep(item) },
                            onTrash: { commitTrash(item) },
                            onToggleFavorite: { Task { await store.toggleFavorite(item) } }
                        )
                        .id(item.id)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 16)

                    bottomControls
                        .padding(.bottom, 14)
                } else {
                    emptyState
                        .padding(.horizontal, 24)
                    Spacer()
                }
            }
        }
        .confirmationDialog(
            "Supprimer \(queuedDeleteIDs.count) éléments ?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Supprimer \(queuedDeleteIDs.count) éléments", role: .destructive) {
                let ids = queuedDeleteIDs
                queuedDeleteIDs.removeAll()
                Task { await store.deleteItems(identifiers: ids) }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Ils rejoignent Supprimés récemment pendant 30 jours.")
        }
    }

    @ViewBuilder
    private func backdrop(current: MediaItem?) -> some View {
        ZStack {
            Theme.background

            if useBlurredBackground, let item = current {
                MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 240, height: 420))
                    .scaleEffect(1.4)
                    .blur(radius: 55)
                    .opacity(0.45)
                    .animation(.easeInOut(duration: 0.25), value: item.id)
            }

            LinearGradient(
                colors: [.black.opacity(0.35), .black.opacity(0.75)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }

    private var navigationBar: some View {
        HStack(spacing: 10) {
            CircleIconButton(systemName: "chevron.left", size: 40, action: onClose)

            CircleIconButton(systemName: "arrow.uturn.backward", size: 40) {
                undoLast()
            }
            .opacity(history.isEmpty ? 0.45 : 1)
            .disabled(history.isEmpty)

            Spacer(minLength: 6)

            HStack(spacing: 0) {
                Menu {
                    Section("Trier") {
                        Picker("Trier", selection: sortBinding) {
                            ForEach(MediaSortOrder.allCases) { order in
                                Label(order.label, systemImage: order.icon).tag(order)
                            }
                        }
                        .pickerStyle(.inline)
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 34)
                }

                Menu {
                    Section("Type") {
                        Picker("Type", selection: typeBinding) {
                            ForEach(MediaTypeFilter.allCases) { type in
                                Label(type.label, systemImage: type.icon).tag(type)
                            }
                        }
                        .pickerStyle(.inline)
                    }

                    Section("Filtres") {
                        Menu {
                            Picker("Catégorie", selection: categoryBinding) {
                                ForEach(MediaCategory.allCases) { category in
                                    Label(category.label, systemImage: category.icon).tag(category)
                                }
                            }
                            .pickerStyle(.inline)
                        } label: {
                            Label("Catégorie", systemImage: "square.grid.2x2")
                        }

                        if store.filter.isActive {
                            Button(role: .destructive) {
                                Task { await store.resetFilter() }
                            } label: {
                                Label("Effacer les filtres", systemImage: "xmark.circle")
                            }
                        }
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 34)
                }
            }
            .padding(3)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))

            Menu {
                Section("Affichage des médias") {
                    Button {
                        fillCard = true
                    } label: {
                        Label("Remplir la carte", systemImage: fillCard ? "checkmark" : "rectangle.arrowtriangle.2.outward")
                    }

                    Button {
                        fillCard = false
                    } label: {
                        Label("Ratio d'aspect d'origine", systemImage: !fillCard ? "checkmark" : "rectangle")
                    }
                }

                Section("Arrière-plan") {
                    Button {
                        useBlurredBackground = true
                    } label: {
                        Label("Flou photo", systemImage: useBlurredBackground ? "checkmark" : "photo")
                    }

                    Button {
                        useBlurredBackground = false
                    } label: {
                        Label("Fond de l'app", systemImage: !useBlurredBackground ? "checkmark" : "square.grid.2x2")
                    }
                }

                Divider()

                Button {
                    rewindAll()
                } label: {
                    Label("Rembobiner tout ce qui a été relu", systemImage: "arrow.counterclockwise")
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var bottomControls: some View {
        HStack(spacing: 22) {
            Button {
                if !queuedDeleteIDs.isEmpty {
                    showDeleteConfirmation = true
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "trash")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white.opacity(queuedDeleteIDs.isEmpty ? 0.45 : 0.95))
                        .frame(width: 48, height: 48)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))

                    if !queuedDeleteIDs.isEmpty {
                        Text("\(queuedDeleteIDs.count)")
                            .font(.system(size: 10, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.red, in: Capsule())
                            .offset(x: 4, y: -4)
                    }
                }
            }
            .buttonStyle(.plain)

            Button {
                programmaticDirection = .left
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 66, height: 66)
                    .background(Theme.coral, in: Circle())
            }
            .buttonStyle(.plain)

            Button {
                programmaticDirection = .right
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 66, height: 66)
                    .background(Color(hex: 0x528A5B), in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Theme.green)
            Text("Tout a été vérifié")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            if !queuedDeleteIDs.isEmpty {
                Button("Supprimer \(queuedDeleteIDs.count) éléments") {
                    showDeleteConfirmation = true
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(Theme.coral, in: Capsule())
            }
            Button("Rembobiner tout") {
                rewindAll()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.blue)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .surfaceCard()
    }

    private func commitKeep(_ item: MediaItem) {
        store.markHandled(item)
        history.append((id: item.id, queuedForDelete: false))
        reviewedCount += 1
    }

    private func commitTrash(_ item: MediaItem) {
        queuedDeleteIDs.append(item.id)
        history.append((id: item.id, queuedForDelete: true))
        reviewedCount += 1
    }

    private func undoLast() {
        guard let last = history.popLast() else { return }
        if last.queuedForDelete {
            queuedDeleteIDs.removeAll { $0 == last.id }
        } else {
            store.handledIdentifiers.remove(last.id)
        }
        reviewedCount = max(0, reviewedCount - 1)
    }

    private func rewindAll() {
        store.restoreHandledItems()
        queuedDeleteIDs.removeAll()
        history.removeAll()
        reviewedCount = 0
    }

    private var sortBinding: Binding<MediaSortOrder> {
        Binding(get: { store.sortOrder }, set: { store.sortOrder = $0 })
    }

    private var typeBinding: Binding<MediaTypeFilter> {
        Binding(get: { store.filter.type }, set: { store.filter.type = $0 })
    }

    private var categoryBinding: Binding<MediaCategory> {
        Binding(get: { store.filter.category }, set: { store.filter.category = $0 })
    }
}

private enum SwipeDirection: Equatable {
    case left
    case right
}

private struct DraggableSwipeCard: View {
    let item: MediaItem
    let reviewedCount: Int
    let totalCount: Int
    let fillCard: Bool
    @Binding var programmaticDirection: SwipeDirection?
    let onKeep: () -> Void
    let onTrash: () -> Void
    let onToggleFavorite: () -> Void

    @State private var dragOffset: CGSize = .zero
    @State private var isCommitting = false

    var body: some View {
        SwipeCardContent(
            item: item,
            reviewedCount: reviewedCount,
            totalCount: totalCount,
            fillCard: fillCard,
            onToggleFavorite: onToggleFavorite
        )
        .overlay {
            if dragOffset.width > 30 {
                Image(systemName: "checkmark")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 72, height: 72)
                    .background(Theme.green.opacity(0.9), in: Circle())
                    .opacity(min(Double(dragOffset.width - 30) / 80, 1))
            } else if dragOffset.width < -30 {
                Image(systemName: "xmark")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 72, height: 72)
                    .background(Theme.red.opacity(0.9), in: Circle())
                    .opacity(min(Double(-dragOffset.width - 30) / 80, 1))
            }
        }
        .offset(dragOffset)
        .rotationEffect(.degrees(Double(dragOffset.width) / 22))
        .gesture(
            DragGesture()
                .onChanged { value in
                    guard !isCommitting else { return }
                    dragOffset = value.translation
                }
                .onEnded { value in
                    guard !isCommitting else { return }
                    if value.translation.width > 110 {
                        trigger(.right)
                    } else if value.translation.width < -110 {
                        trigger(.left)
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            dragOffset = .zero
                        }
                    }
                }
        )
        .onChange(of: programmaticDirection) { _, direction in
            guard let direction, !isCommitting else { return }
            programmaticDirection = nil
            trigger(direction)
        }
    }

    private func trigger(_ direction: SwipeDirection) {
        isCommitting = true
        withAnimation(.easeOut(duration: 0.18)) {
            dragOffset = CGSize(width: direction == .right ? 420 : -420, height: 0)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(160))
            if direction == .right {
                onKeep()
            } else {
                onTrash()
            }
        }
    }
}

private struct SwipeCardContent: View {
    let item: MediaItem
    let reviewedCount: Int
    let totalCount: Int
    let fillCard: Bool
    let onToggleFavorite: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if fillCard {
                    cardImage(contentMode: .fill, size: proxy.size)
                } else {
                    cardImage(contentMode: .fill, size: proxy.size)
                        .blur(radius: 22)
                        .overlay(Color.black.opacity(0.35))
                    cardImage(contentMode: .fit, size: proxy.size)
                }

                LinearGradient(
                    colors: [.black.opacity(0.25), .clear, .clear, .black.opacity(0.75)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack {
                    HStack {
                        Spacer()
                        Text("\(reviewedCount) / \(totalCount)")
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.55), in: Capsule())
                    }
                    .padding(14)

                    Spacer()

                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 6) {
                            if let date = item.creationDate {
                                Text(date.formatted(.dateTime.day().month(.abbreviated).year()))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                            }

                            HStack(spacing: 6) {
                                Text(item.byteCountLabel)
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(.black.opacity(0.55), in: Capsule())

                                if !item.durationLabel.isEmpty {
                                    Text(item.durationLabel)
                                        .font(.caption.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(.black.opacity(0.55), in: Capsule())
                                }
                            }
                        }

                        Spacer()

                        Button(action: onToggleFavorite) {
                            Image(systemName: item.isFavorite ? "heart.fill" : "heart")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(item.isFavorite ? Theme.red : .white)
                                .frame(width: 42, height: 42)
                                .background(.black.opacity(0.45), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private func cardImage(contentMode: ContentMode, size: CGSize) -> some View {
        MediaThumbnail(
            identifier: item.id,
            targetSize: CGSize(width: 420, height: 560),
            contentMode: contentMode
        )
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}
