import SwiftUI

struct GlassNavHeader: View {
    let title: String
    var showsBack = false
    var showsTools = true
    var onBack: () -> Void = {}
    var onSort: () -> Void = {}
    var onFilter: () -> Void = {}
    var onSettings: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                if showsBack {
                    CircleIconButton(systemName: "chevron.left", action: onBack)
                }

                Spacer()

                if showsTools {
                    HStack(spacing: 2) {
                        CircleIconButton(systemName: "arrow.up.arrow.down", size: 38, action: onSort)
                        CircleIconButton(systemName: "line.3.horizontal.decrease", size: 38, action: onFilter)
                    }
                    .padding(3)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))

                    CircleIconButton(systemName: "gearshape", action: onSettings)
                }
            }

            Text(title)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }
}
