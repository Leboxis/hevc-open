import SwiftUI

struct HeroSavingsCard: View {
    let summary: LibrarySummary
    let isRunning: Bool
    let isPaused: Bool
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionLabel(title: "Votre bibliothèque peut réduire de")

            Text(summary.potentialSavingsLabel)
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())

            Text(
                "\(summary.itemCount) éléments · \(summary.totalBytes.formatted(.byteCount(style: .file)))"
            )
            .font(.subheadline)
            .foregroundStyle(Theme.secondaryText)

            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: isRunning ? "stop.fill" : "arrow.down.circle.fill")
                    Text(isRunning ? (isPaused ? "En pause" : "Arrêter") : "Compresser")
                }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(isRunning ? Theme.red : Theme.blue, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(summary.itemCount == 0 && !isRunning)
            .opacity(summary.itemCount == 0 && !isRunning ? 0.5 : 1)
        }
        .padding(22)
        .surfaceCard()
    }
}