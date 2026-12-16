import SwiftUI

struct FloatingProgressBar: View {
    let item: MediaItem?
    let progress: Double
    let isPaused: Bool
    let onStop: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if let item {
                MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 120, height: 120))
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(isPaused ? "En pause · refroidissement" : "Compression")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("\(Int(min(max(progress, 0), 1) * 100))%")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(isPaused ? Theme.amber.opacity(0.55) : Theme.amber)
                            .frame(width: max(6, proxy.size.width * min(max(progress, 0), 1)))
                    }
                }
                .frame(height: 6)
            }

            Button(action: onStop) {
                HStack(spacing: 5) {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 9, weight: .bold))
                    Text("Arrêter")
                        .font(.footnote.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background(Theme.red, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}