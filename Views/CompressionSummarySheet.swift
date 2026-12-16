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

    private var compressedBytes: Int64 {
        max(0, stats.sourceBytes - stats.savedBytes)
    }

    private var savedFraction: Double {
        guard stats.sourceBytes > 0 else { return 0 }
        return min(max(Double(stats.savedBytes) / Double(stats.sourceBytes), 0), 1)
    }

    private var completedJobs: [CompressionJob] {
        store.activeJobs.values
            .filter { job in
                if case .completed = job.phase { return true }
                return false
            }
            .sorted { $0.sourceBytes > $1.sourceBytes }
    }

    private func mediaName(for job: CompressionJob) -> String {
        store.items.first { $0.id == job.assetIdentifier }?.originalFilename
            ?? (job.kind == .video ? "Vidéo" : "Photo")
    }

    private var sizeComparison: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                sizeColumn("Avant", value: stats.sourceBytes, tint: .white)

                Image(systemName: "arrow.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.tertiaryText)

                sizeColumn("Après", value: compressedBytes, tint: Theme.green)

                Text("-\(Int((savedFraction * 100).rounded())) %")
                    .font(.system(size: 11, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Theme.green.opacity(0.85), in: Capsule())
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                    Capsule()
                        .fill(Theme.green)
                        .frame(width: max(6, proxy.size.width * savedFraction))
                }
            }
            .frame(height: 8)

            if let only = completedJobs.first, completedJobs.count == 1 {
                Text(mediaName(for: only))
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            } else if stats.completedCount > 0 {
                Text("\(stats.completedCount) fichiers compressés")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .surfaceCard(cornerRadius: 20)
    }

    private func sizeColumn(_ title: String, value: Int64, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Theme.secondaryText)
            Text(value.formatted(.byteCount(style: .file)))
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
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

            if stats.sourceBytes > 0 {
                sizeComparison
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
                ScrollView {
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
                }
                .frame(maxHeight: 132)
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
        .presentationDetents([failures.isEmpty ? (pendingCount > 0 ? .fraction(0.72) : .fraction(0.78)) : .large])
        .presentationDragIndicator(.visible)
    }
}

private struct FailureEntry: Identifiable {
    let id: String
    let name: String
    let reason: String
}