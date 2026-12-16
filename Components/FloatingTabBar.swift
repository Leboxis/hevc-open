import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case compress
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .compress: "Compression"
        case .settings: "Réglages"
        }
    }

    var icon: String {
        switch self {
        case .compress: "arrow.down.circle.fill"
        case .settings: "gearshape.fill"
        }
    }
}

struct FloatingTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        selection = tab
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 14, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(selection == tab ? Theme.background : Theme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background {
                        if selection == tab {
                            Capsule().fill(.white)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? [.isSelected] : [])
            }
        }
        .padding(5)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }
}
