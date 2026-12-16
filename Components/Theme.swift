import SwiftUI

enum Theme {
    static let background = Color(hex: 0x141416)
    static let surface = Color(hex: 0x222225)
    static let surfaceElevated = Color(hex: 0x2C2C30)
    static let stroke = Color.white.opacity(0.08)
    static let blue = Color(hex: 0x3B7BF6)
    static let green = Color(hex: 0x4CD964)
    static let red = Color(hex: 0xD95B5B)
    static let coral = Color(hex: 0x8F4E4E)
    static let purple = Color(hex: 0x7A5C99)
    static let amber = Color(hex: 0xC8A258)
    static let orange = Color(hex: 0xFF9500)
    static let gray = Color(hex: 0x8E8E93)
    static let secondaryText = Color.white.opacity(0.58)
    static let tertiaryText = Color.white.opacity(0.38)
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

    @ViewBuilder
    func glassCircle(size: CGFloat, fill: Color? = nil) -> some View {
        if let fill {
            frame(width: size, height: size)
                .background(Circle().fill(fill))
                .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
        } else {
            frame(width: size, height: size)
                .glassEffect(.regular.interactive(), in: Circle())
        }
    }

    func glassSurface(cornerRadius: CGFloat = 24) -> some View {
        glassEffect(
            .regular,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
    }
}

struct CircleIconButton: View {
    let systemName: String
    var size: CGFloat = 44
    var foreground: Color = .white
    var fill: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(foreground)
                .glassCircle(size: size, fill: fill)
        }
        .buttonStyle(.plain)
    }
}

struct SectionLabel: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.caption2.weight(.semibold))
            .tracking(1.1)
            .foregroundStyle(Theme.secondaryText)
    }
}

struct StatRow: View {
    let title: String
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