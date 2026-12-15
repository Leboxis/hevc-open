import SwiftUI

@main
struct HEVCutApp: App {
    init() {
        BackgroundTaskManager.shared.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
    }
}
