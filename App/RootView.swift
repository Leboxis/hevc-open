import SwiftUI

enum HomeRoute: Hashable {
    case compress
}

struct RootView: View {
    @State private var store = LibraryStore()
    @State private var path: [HomeRoute] = []
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var zoomNamespace

    var body: some View {
        Group {
            if store.authorization.canReadLibrary {
                NavigationStack(path: $path) {
                    HomeView(
                        zoomNamespace: zoomNamespace,
                        onOpenCompress: { path.append(.compress) }
                    )
                    .navigationDestination(for: HomeRoute.self) { route in
                        switch route {
                        case .compress:
                            CompressView()
                                .navigationTransition(
                                    .zoom(sourceID: HomeRoute.compress, in: zoomNamespace)
                                )
                        }
                    }
                }
                .tint(Theme.blue)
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
}