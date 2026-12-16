import SwiftUI

struct CompressionSummarySheet: View {
    let stats: CompressionStats

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var pendingCount: Int {
        store.pendingDeleteOriginals.count
    }

    private var deleteButtonTitle: String {
        pendingCount == 1
            ? L10n.text("Delete original video")
            : L10n.format("Delete %lld original videos", pendingCount)
    }

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: stats.completedCount > 0 ? "checkmark.circle.fill" : "info.circle.fill")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(stats.completedCount > 0 ? Theme.green : Theme.amber)

            VStack(spacing: 6) {
                Text(stats.completedCount > 0 ? "Compression complete" : "Nothing was compressed")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)

                Text(L10n.format("%@ saved", stats.savedBytes.formatted(.byteCount(style: .file))))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(stats.savedBytes > 0 ? Theme.green : Theme.secondaryText)
            }

            VStack(spacing: 0) {
                StatRow(title: "Files compressed", value: "\(stats.completedCount)")
                Divider().overlay(Theme.stroke)
                StatRow(title: "Failed", value: "\(stats.failedCount)", valueColor: stats.failedCount > 0 ? Theme.red : .white)
                Divider().overlay(Theme.stroke)
                StatRow(title: "Cancelled", value: "\(stats.cancelledCount)")
            }
            .padding(.horizontal, 16)
            .surfaceCard(cornerRadius: 20)

            VStack(spacing: 10) {
                if pendingCount > 0 {
                    Button {
                        Task {
                            await store.deletePendingOriginals()
                            dismiss()
                        }
                    } label: {
                        Text(deleteButtonTitle)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Theme.red, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.dismissPendingDeleteOriginals()
                        dismiss()
                    } label: {
                        Text(pendingCount == 1 ? "Keep original" : "Keep originals")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.secondaryText)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Theme.blue, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(24)
        .background(Theme.background)
        .presentationDetents([pendingCount > 0 ? .fraction(0.62) : .medium])
        .presentationDragIndicator(.visible)
    }
}
