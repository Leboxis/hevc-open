import SwiftUI

struct QualitySlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0.35...0.9

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let span = range.upperBound - range.lowerBound
            let fraction = min(max((value - range.lowerBound) / span, 0), 1)
            let thumbSize: CGFloat = 28

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 8)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Theme.blue, Theme.green],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(8, width * fraction), height: 8)

                Circle()
                    .fill(.white)
                    .frame(width: thumbSize, height: thumbSize)
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                    .offset(x: min(max(width * fraction - thumbSize / 2, 0), width - thumbSize))
            }
            .frame(height: thumbSize)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let x = min(max(drag.location.x, 0), width)
                        let raw = range.lowerBound + (x / width) * span
                        let stepped = (raw / 0.05).rounded() * 0.05
                        value = min(max(stepped, range.lowerBound), range.upperBound)
                    }
            )
        }
        .frame(height: 30)
        .accessibilityElement()
        .accessibilityLabel(L10n.text("Compression quality"))
        .accessibilityValue(
            L10n.format(
                "%lld percent",
                Int(((value - range.lowerBound) / (range.upperBound - range.lowerBound)) * 100)
            )
        )
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                value = min(range.upperBound, value + 0.05)
            case .decrement:
                value = max(range.lowerBound, value - 0.05)
            @unknown default:
                break
            }
        }
    }
}
