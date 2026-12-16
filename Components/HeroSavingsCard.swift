import SwiftUI

struct HeroSavingsCard: View {
    let summary: LibrarySummary
    let isRunning: Bool
    let isPaused: Bool
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("VOTRE BIBLIOTHÈQUE PEUT DIMINUER DE")
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Theme.secondaryText)

            Text(summary.potentialSavingsLabel)
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())

            Button(action: action) {
                HStack(spacing: 8) {
                    Image(systemName: isRunning ? "stop.fill" : "sparkles")
                        .font(.system(size: 14, weight: .semibold))
                    Text(isRunning ? (isPaused ? "En pause" : "Arrêter") : "Compresser")
                        .font(.system(size: 15, weight: .semibold))
                    if !isRunning {
                        Text("\(summary.itemCount.formatted()) éléments")
                            .font(.system(size: 14, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(isRunning ? Theme.red : Color(hex: 0x354F7A), in: Capsule())
                .overlay(
                    Capsule()
                        .stroke((isRunning ? Theme.red : Theme.blue).opacity(0.35), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(summary.itemCount == 0 && !isRunning)
            .opacity(summary.itemCount == 0 && !isRunning ? 0.5 : 1)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard(cornerRadius: 24)
    }
}