import SwiftUI

struct RootView: View {
    @State private var store = LibraryStore()
    @State private var screen: RootScreen = .home
    @State private var showDuplicates = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if store.authorization.canReadLibrary {
                content
            } else if store.authorization == .notDetermined {
                PermissionView(isDenied: false) {
                    await store.requestAccess()
                }
            } else {
                PermissionView(isDenied: true) {
                    await store.requestAccess()
                }
            }
        }
        .environment(store)
        .preferredColorScheme(.dark)
        .background(Theme.background.ignoresSafeArea())
        .task {
            await store.bootstrap()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                BackgroundTaskManager.shared.scheduleIfNeeded()
            } else if phase == .active {
                Task { await store.bootstrap() }
            }
        }
        .alert(
            "Une erreur est survenue",
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { newValue in
                    if !newValue { store.errorMessage = nil }
                }
            )
        ) {
            Button("OK", role: .cancel) {
                store.errorMessage = nil
            }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    private var content: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            switch screen {
            case .home:
                HomeView(onOpenCompress: { screen = .compress })
            case .compress:
                CompressView(onClose: { screen = .home })
            case .settings:
                SettingsView(onClose: { screen = .home })
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FloatingActionBar(
                screen: screen,
                onDuplicates: { showDuplicates = true },
                onScreenshots: { openScreenshots() },
                onCompress: { screen = .compress },
                onSettings: { screen = .settings }
            )
        }
        .fullScreenCover(isPresented: $showDuplicates) {
            DuplicatesView()
        }
    }

    private func openScreenshots() {
        store.filter = MediaFilter()
        store.filter.category = .screenshot
        store.albumIdentifiers = nil
        screen = .compress
    }
}
