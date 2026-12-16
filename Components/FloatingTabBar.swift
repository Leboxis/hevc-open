import SwiftUI

struct FloatingTabBar: View {
    let current: AppScreen
    let onSelect: (AppScreen) -> Void

    private struct Item: Identifiable {
        let id: String
        let screen: AppScreen
        let icon: String
        let label: String
    }

    private var items: [Item] {
        [
            Item(id: "compress", screen: .compress, icon: "wand.and.stars", label: "Compresser"),
            Item(id: "swipe", screen: .swipe, icon: "rectangle.stack", label: "Balayer"),
            Item(id: "settings", screen: .settings, icon: "gearshape", label: "Réglages")
        ]
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = current == item.screen
                Button {
                    onSelect(item.screen)
                } label: {
                    Image(systemName: item.icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isSelected ? Theme.background : Color.white.opacity(0.78))
                        .frame(width: 58, height: 40)
                        .background {
                            if isSelected {
                                Capsule().fill(.white)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.label)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(5)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule().stroke(
                LinearGradient(
                    colors: [Color.white.opacity(0.28), Color.white.opacity(0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
        )
        .shadow(color: .black.opacity(0.38), radius: 18, y: 8)
        .animation(.snappy(duration: 0.22), value: current)
    }
}
