import SwiftUI

@main
struct HEVCutApp: App {
    var body: some Scene {
        WindowGroup {
            PlaceholderView()
                .preferredColorScheme(.dark)
        }
    }
}

private struct PlaceholderView: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 14) {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(.white.opacity(0.85))

                Text("HEVCut Open")
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .foregroundStyle(.white)

                Text("Step 1 · Library engine ready")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
    }
}
