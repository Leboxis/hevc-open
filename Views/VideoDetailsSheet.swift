import SwiftUI

struct VideoDetailsSheet: View {
    let item: MediaItem

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var showPlayer = false
    @State private var showDeleteConfirmation = false

    private var estimate: CompressionEstimate {
        store.estimate(for: item)
    }

    private var job: CompressionJob? {
        store.activeJobs[item.id]
    }

    private var statusText: String {
        guard let job else { return "Ready" }
        return switch job.phase {
        case .queued: "Queued"
        case .preparing: "Preparing"
        case .compressing(let progress): "Compressing \(Int(progress * 100))%"
        case .verifying: "Verifying"
        case .completed(let savedBytes):
            "Compressed · saved \(savedBytes.formatted(.byteCount(style: .file)))"
        case .failed(let failure): failure.localizedDescription
        case .cancelled: "Cancelled"
        }
    }

    private var statusColor: Color {
        guard let job else { return .white }
        return switch job.phase {
        case .completed: Theme.green
        case .failed: Theme.red
        case .cancelled: Theme.secondaryText
        case .queued, .preparing, .compressing, .verifying: Theme.amber
        }
    }

    private var formatText: String {
        var parts: [String] = []
        if let codec = item.codec {
            parts.append(codec.displayName)
        } else {
            parts.append(item.formatLabel)
        }
        if let hdr = item.hdrFormat {
            parts.append(hdr.displayName)
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                preview

                VStack(alignment: .leading, spacing: 5) {
                    Text(item.originalFilename ?? (item.isVideo ? "Video" : "Photo"))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(item.detailSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                }

                section("Compression") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Quality")
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryText)
                            Spacer()
                            Text("\(Int(store.quality * 100))%")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.white)
                        }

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

                        divider

                        StatRow(
                            title: "Estimated size",
                            value: estimate.estimatedSizeLabel,
                            valueColor: Theme.blue
                        )
                        StatRow(
                            title: "Savings",
                            value: estimate.savingsLabel,
                            valueColor: Theme.green
                        )
                    }
                }

                section("Status & Processing") {
                    StatRow(title: "Status", value: statusText, valueColor: statusColor)
                    divider
                    StatRow(title: "Resolution", value: item.resolutionLabel)
                    divider
                    StatRow(title: "Format", value: formatText)
                    divider
                    StatRow(title: "Current size", value: item.byteCountLabel)
                    divider
                    StatRow(
                        title: "Potential savings",
                        value: "\(estimate.savingsLabel) · \(estimate.estimatedSizeLabel)",
                        valueColor: Theme.green
                    )
                }

                section("Actions") {
                    Button {
                        Task {
                            await store.startCompression(
                                deleteOriginalsApproved: false,
                                items: [item]
                            )
                        }
                    } label: {
                        actionRow(
                            icon: "arrow.down.circle.fill",
                            title: store.isCompressing ? "Compression in progress" : "Compress this item",
                            color: Theme.blue
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isCompressing || job != nil)

                    divider

                    Button {
                        showDeleteConfirmation = true
                    } label: {
                        actionRow(
                            icon: "trash",
                            title: "Delete original",
                            color: Theme.red
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isCompressing || job != nil)
                }

                Text("The compressed copy is saved to Photos and verified before anything else happens. Originals only move to Recently Deleted after your confirmation.")
                    .font(.caption)
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(20)
            .padding(.bottom, 20)
        }
        .background(Theme.background)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .fullScreenCover(isPresented: $showPlayer) {
            VideoPlayerScreen(identifier: item.id)
        }
        .onChange(of: job?.phase) { _, newPhase in
            if item.isVideo,
               case .completed = newPhase,
               store.pendingDeleteOriginals.contains(where: { $0.id == item.id }) {
                showDeleteConfirmation = true
            }
        }
        .confirmationDialog(
            "Delete original video?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete original", role: .destructive) {
                Task {
                    await store.deleteOriginal(item)
                    dismiss()
                }
            }
            Button("Keep original", role: .cancel) {
                store.pendingDeleteOriginals.removeAll { $0.id == item.id }
            }
        } message: {
            Text("The compressed video is saved in your library. The original will move to Recently Deleted.")
        }
    }

    private var preview: some View {
        ZStack {
            MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 900, height: 600))
            LinearGradient(
                colors: [.clear, .black.opacity(0.35)],
                startPoint: .center,
                endPoint: .bottom
            )
            if item.isVideo {
                Button {
                    showPlayer = true
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 62, height: 62)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }

    private var divider: some View {
        Divider().overlay(Theme.stroke)
    }

    @ViewBuilder
    private func section<Content: View>(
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

    private func actionRow(icon: String, title: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 24)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
            Spacer()
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}
