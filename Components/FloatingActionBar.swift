import SwiftUI

enum RootScreen {
    case home
    case compress
    case settings
}

struct FloatingActionBar: View {
    let screen: RootScreen
    let onDuplicates: () -> Void
    let onScreenshots: () -> Void
    let onCompress: () -> Void
    let onSettings: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            action(
                icon: "trash.fill",
                fill: Theme.red,
                label: "Doublons",
                isActive: false,
                action: onDuplicates
            )

            action(
                icon: "car.fill",
                fill: Theme.orange,
                label: "Captures d'écran",
                isActive: false,
                action: onScreenshots
            )

            action(
                icon: "checkmark",
                fill: Theme.green,
                label: "Compression",
                isActive: screen == .compress,
                action: onCompress
            )

            action(
                icon: "gearshape.fill",
                fill: Theme.gray,
                label: "Réglages",
                isActive: screen == .settings,
                action: onSettings
            )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 20, y: 8)
        .padding(.bottom, 6)
    }

    private func action(
        icon: String,
        fill: Color,
        label: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        CircleIconButton(systemName: icon, size: 42, fill: fill, action: action)
            .overlay {
                Circle()
                    .stroke(Color.white.opacity(isActive ? 0.85 : 0), lineWidth: 2)
                    .padding(-3)
            }
            .scaleEffect(isActive ? 1.07 : 1)
            .animation(.snappy(duration: 0.2), value: isActive)
            .accessibilityLabel(label)
            .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }
}
