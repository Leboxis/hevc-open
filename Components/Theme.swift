import SwiftUI

enum Theme {
    static let background = Color.black
    static let surface = Color(hex: 0x1C1C1E)
    static let surfaceElevated = Color(hex: 0x2C2C2E)
    static let stroke = Color.white.opacity(0.10)
    static let blue = Color(hex: 0x0A84FF)
    static let green = Color(hex: 0x30D158)
    static let red = Color(hex: 0xFF453A)
    static let amber = Color(hex: 0xFFB340)
    static let secondaryText = Color.white.opacity(0.55)
    static let tertiaryText = Color.white.opacity(0.35)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

extension View {
    func surfaceCard(cornerRadius: CGFloat = 24) -> some View {
        background(
            Theme.surface,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }

    func glassCircle(size: CGFloat) -> some View {
        frame(width: size, height: size)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
    }
}

struct CircleIconButton: View {
    let systemName: String
    var size: CGFloat = 44
    var foreground: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(foreground)
                .glassCircle(size: size)
        }
        .buttonStyle(.plain)
    }
}

struct SectionLabel: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .textCase(.uppercase)
            .font(.caption2.weight(.semibold))
            .tracking(1.1)
            .foregroundStyle(Theme.secondaryText)
    }
}

struct StatRow: View {
    let title: LocalizedStringKey
    let value: String
    var valueColor: Color = .white

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            Spacer(minLength: 12)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 10)
    }
}
