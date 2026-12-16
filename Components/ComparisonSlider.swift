import SwiftUI

struct ComparisonSlider<Before: View, After: View>: View {
    let fraction: Binding<Double>
    let before: Before
    let after: After
    let beforeLabel: String
    let afterLabel: String

    @State private var isDragging = false

    private let handleSize: CGFloat = 44
    private let space = "comparison-slider"

    init(
        fraction: Binding<Double>,
        beforeLabel: String = "Original",
        afterLabel: String = "Compressé",
        @ViewBuilder before: () -> Before,
        @ViewBuilder after: () -> After
    ) {
        self.fraction = fraction
        self.beforeLabel = beforeLabel
        self.afterLabel = afterLabel
        self.before = before()
        self.after = after()
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let width = max(size.width, 1)
            let clamped = min(max(fraction.wrappedValue, 0), 1)
            let x = clamped * width

            ZStack(alignment: .topLeading) {
                layer(after, size: size)

                layer(before, size: size)
                    .mask(alignment: .topLeading) {
                        Rectangle()
                            .frame(width: x, height: size.height)
                    }

                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2, height: size.height)
                    .offset(x: x - 1)
                    .shadow(color: .black.opacity(0.45), radius: 5)

                handle
                    .scaleEffect(isDragging ? 1.12 : 1)
                    .animation(.snappy(duration: 0.16), value: isDragging)
                    .offset(x: x - handleSize / 2, y: (size.height - handleSize) / 2)

                labels

                Color.clear
                    .contentShape(Rectangle())
                    .simultaneousGesture(dragGesture(width: width))
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(.named(space))
            .onTapGesture(coordinateSpace: .named(space)) { point in
                fraction.wrappedValue = min(max(point.x / width, 0), 1)
            }
            .accessibilityElement()
            .accessibilityLabel("Comparaison avant et après compression")
            .accessibilityValue("\(Int(clamped * 100)) pour cent d'image d'origine")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    fraction.wrappedValue = min(1, clamped + 0.1)
                case .decrement:
                    fraction.wrappedValue = max(0, clamped - 0.1)
                @unknown default:
                    break
                }
            }
        }
        .clipped()
    }

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named(space))
            .onChanged { value in
                if !isDragging {
                    guard abs(value.translation.width) >= abs(value.translation.height) else { return }
                    isDragging = true
                }
                fraction.wrappedValue = min(max(value.location.x / width, 0), 1)
            }
            .onEnded { _ in
                isDragging = false
            }
    }

    private func layer<Content: View>(_ content: Content, size: CGSize) -> some View {
        content
            .frame(width: size.width, height: size.height)
            .clipped()
    }

    private var handle: some View {
        ZStack {
            Circle()
                .fill(.white)
                .frame(width: handleSize, height: handleSize)
                .shadow(color: .black.opacity(0.35), radius: 8, y: 2)

            HStack(spacing: 3) {
                Image(systemName: "chevron.left")
                Image(systemName: "chevron.right")
            }
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Theme.background)
        }
        .frame(width: handleSize, height: handleSize)
        .allowsHitTesting(false)
    }

    private var labels: some View {
        VStack {
            HStack {
                pill(beforeLabel, color: Theme.background.opacity(0.55))
                Spacer(minLength: 8)
                pill(afterLabel, color: Theme.green.opacity(0.85))
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .allowsHitTesting(false)
    }

    private func pill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(color, in: Capsule())
    }
}
