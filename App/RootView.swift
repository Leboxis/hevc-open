import SwiftUI

struct RootView: View {
    @State private var store = LibraryStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if store.authorization.canReadLibrary {
                TabView(selection: $store.selectedTab) {
                    CompressView(tab: .videos)
                        .tabItem {
                            Label(MediaTab.videos.title, systemImage: MediaTab.videos.icon)
                        }
                        .tag(MediaTab.videos)

                    CompressView(tab: .photos)
                        .tabItem {
                            Label(MediaTab.photos.title, systemImage: MediaTab.photos.icon)
                        }
                        .tag(MediaTab.photos)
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
            "Something went wrong",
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
