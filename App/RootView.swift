import SwiftUI
import UIKit

enum AppScreen: Hashable {
    case home
    case compress
    case duplicates
    case clutter
    case swipe
    case settings
}

struct RootView: View {
    @State private var store = LibraryStore()
    @State private var screen: AppScreen = .home
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("whatsNewSeenVersion") private var whatsNewSeenVersion = ""
    @State private var showWhatsNew = false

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
            if whatsNewSeenVersion != WhatsNew.currentVersion {
                showWhatsNew = true
            }
        }
        .sheet(isPresented: $showWhatsNew, onDismiss: {
            whatsNewSeenVersion = WhatsNew.currentVersion
        }) {
            WhatsNewSheet {
                whatsNewSeenVersion = WhatsNew.currentVersion
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.hidden)
        }
        .onChange(of: store.isCompressing, initial: true) { _, compressing in
            UIApplication.shared.isIdleTimerDisabled = compressing
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                BackgroundTaskManager.shared.scheduleIfNeeded()
            } else if phase == .active {
                Task {
                    await AppServices.queue.resume()
                    await store.bootstrap()
                }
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
                HomeView(
                    onOpenCompress: { screen = .compress },
                    onOpenDuplicates: { screen = .duplicates },
                    onOpenClutter: { screen = .clutter },
                    onOpenSwipe: { screen = .swipe },
                    onOpenSettings: { screen = .settings }
                )
                .transition(.opacity)
            case .compress:
                CompressView(onClose: { screen = .home })
                    .transition(.opacity)
            case .duplicates:
                DuplicatesView(onClose: { screen = .home })
                    .transition(.opacity)
            case .clutter:
                ClutterView(onClose: { screen = .home })
                    .transition(.opacity)
            case .swipe:
                SwipeReviewView(onClose: { screen = .home })
                    .transition(.opacity)
            case .settings:
                SettingsView(onClose: { screen = .home })
                    .transition(.opacity)
            }
        }
        .sheet(isPresented: Binding(
            get: { store.showSummary },
            set: { store.showSummary = $0 }
        )) {
            CompressionSummarySheet(stats: store.stats)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if store.isCompressing {
                    FloatingProgressBar(
                        item: store.currentItem,
                        progress: store.currentProgress,
                        isPaused: store.queuePhase.isPaused,
                        onStop: {
                            Task { await store.stopCompression() }
                        }
                    )
                }

                FloatingTabBar(current: screen) { next in
                    screen = next == screen ? .home : next
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.18), value: screen)
        .animation(.easeInOut(duration: 0.18), value: store.isCompressing)
    }
}
