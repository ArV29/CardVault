import SwiftUI

@main
struct CardVaultApp: App {
    @State private var lock = AppLock()

    var body: some Scene {
        WindowGroup {
            LockGate()
                .environment(lock)
                .tint(Theme.accent)
        }
    }
}

/// Keeps the app behind the lock screen until Face ID or the PIN succeeds,
/// re-locks on background, and hides content in the app switcher.
struct LockGate: View {
    @Environment(AppLock.self) private var lock
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if lock.state == .unlocked {
                RootView()
                    .transition(.opacity)
            } else {
                LockView()
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
            }
            if scenePhase != .active && lock.state == .unlocked {
                PrivacyCover()
            }
        }
        .animation(.easeInOut(duration: 0.3), value: lock.state)
        .onChange(of: scenePhase) { _, phase in
            lock.sceneChanged(to: phase)
        }
    }
}
