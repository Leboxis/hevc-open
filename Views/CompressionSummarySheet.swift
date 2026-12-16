import SwiftUI

struct CompressionSummarySheet: View {
    let stats: CompressionStats

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var pendingCount: Int {
        store.pendingDeleteOriginals.count
    }

    private var failures: [FailureEntry] {
        store.failedJobs.compactMap { job in
            guard case .failed(let failure) = job.phase else { return nil }
            let name = store.items.first { $0.id == job.assetIdentifier }?.originalFilename
                ?? (job.kind == .video ? "Vidéo" : "Photo")
            return FailureEntry(
                id: job.assetIdentifier,
                name: name,
                reason: failure.localizedDescription
            )
        }
    }

    private var deleteButtonTitle: String {
        pendingCount == 1
            ? "Supprimer l'original"
            : "Supprimer les \(pendingCount) originaux"
    }

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: stats.completedCount > 0 || stats.keptCount > 0 ? "checkmark.circle.fill" : "info.circle.fill")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(stats.completedCount > 0 ? Theme.green : Theme.amber)

            VStack(spacing: 6) {
                Text(stats.completedCount > 0 ? "Compression terminée" : "Rien n'a été compressé")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)

                Text(stats.savedBytes.formatted(.byteCount(style: .file)) + " économisés")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(stats.savedBytes > 0 ? Theme.green : Theme.secondaryText)
            }

            VStack(spacing: 0) {
                StatRow(title: "Fichiers compressés", value: "\(stats.completedCount)")
                Divider().overlay(Theme.stroke)
                StatRow(title: "Déjà optimisés", value: "\(stats.keptCount)", valueColor: stats.keptCount > 0 ? Theme.amber : .white)
                Divider().overlay(Theme.stroke)
                StatRow(title: "Échecs", value: "\(stats.failedCount)", valueColor: stats.failedCount > 0 ? Theme.red : .white)
                Divider().overlay(Theme.stroke)
                StatRow(title: "Annulés", value: "\(stats.cancelledCount)")
            }
            .padding(.horizontal, 16)
            .surfaceCard(cornerRadius: 20)

            if !failures.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(failures, id: \.id) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            Text(entry.reason)
                                .font(.caption2)
                                .foregroundStyle(Theme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(16)
                .surfaceCard(cornerRadius: 18)
                .padding(.horizontal, 16)
            }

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
                        Text(pendingCount == 1 ? "Conserver l'original" : "Conserver les originaux")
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
                        Text("Terminé")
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
        .presentationDetents([failures.isEmpty ? (pendingCount > 0 ? .fraction(0.62) : .medium) : .large])
        .presentationDragIndicator(.visible)
    }
}

private struct FailureEntry: Identifiable {
    let id: String
    let name: String
    let reason: String
}