import SwiftUI

struct CompressionSummarySheet: View {
    let stats: CompressionStats

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: stats.completedCount > 0 ? "checkmark.circle.fill" : "info.circle.fill")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(stats.completedCount > 0 ? Theme.green : Theme.amber)

            VStack(spacing: 6) {
                Text(stats.completedCount > 0 ? "Compression complete" : "Nothing was compressed")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)

                Text(stats.savedBytes.formatted(.byteCount(style: .file)) + " saved")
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
        .padding(24)
        .background(Theme.background)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
