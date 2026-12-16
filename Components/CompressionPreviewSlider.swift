import SwiftUI

struct CompressionPreviewSlider: View {
    let original: UIImage
    let compressed: UIImage
    @Binding var fraction: Double

    private let handleSize: CGFloat = 44
    private let grabWidth: CGFloat = 64
    private let space = "compression-preview"

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let width = max(size.width, 1)
            let x = min(max(fraction, 0), 1) * width

            ZStack(alignment: .topLeading) {
                layer(compressed, size: size)

                layer(original, size: size)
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
                    .offset(x: x - handleSize / 2, y: (size.height - handleSize) / 2)

                Color.clear
                    .frame(width: grabWidth, height: size.height)
                    .offset(x: x - grabWidth / 2)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
                            .onChanged { value in
                                fraction = min(max(value.location.x / width, 0), 1)
                            }
                    )

                labels
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .coordinateSpace(.named(space))
            .onTapGesture(coordinateSpace: .named(space)) { point in
                fraction = min(max(point.x / width, 0), 1)
            }
            .accessibilityElement()
            .accessibilityLabel("Comparaison avant et après compression")
            .accessibilityValue("\(Int(min(max(fraction, 0), 1) * 100)) pour cent d'image d'origine")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    fraction = min(1, fraction + 0.1)
                case .decrement:
                    fraction = max(0, fraction - 0.1)
                @unknown default:
                    break
                }
            }
        }
        .clipped()
    }

    private func layer(_ image: UIImage, size: CGSize) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: size.height, alignment: .center)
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
                pill("Original", color: Theme.background.opacity(0.55))
                Spacer(minLength: 8)
                pill("Compressé", color: Theme.green.opacity(0.85))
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
