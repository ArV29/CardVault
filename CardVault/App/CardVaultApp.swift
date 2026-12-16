import SwiftUI

@main
struct CardVaultApp: App {
    @State private var lock: AppLock
    @State private var catalog = CatalogStore()
    @State private var store: CardStore
    @State private var account: CloudAccount
    @State private var transactions: TransactionStore
    @State private var benefits: BenefitStore
    @State private var gmail: GmailSync

    init() {
        // UI tests start from an empty vault. Simulator only, so a real phone can never be wiped this way.
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-uiTestingReset") { UITestSupport.resetEverything() }
        #endif
        CloudAccount.configureFirebase()
        // Stores are made here, after any reset, because each one reads its saved state when created.
        let cards = CardStore()
        _lock = State(initialValue: AppLock())
        _store = State(initialValue: cards)
        _account = State(initialValue: CloudAccount())
        _transactions = State(initialValue: TransactionStore { [weak cards] in cards?.crypto })
        _benefits = State(initialValue: BenefitStore())
        _gmail = State(initialValue: GmailSync())
    }

    var body: some Scene {
        WindowGroup {
            LockGate()
                .environment(lock)
                .environment(catalog)
                .environment(store)
                .environment(account)
                .environment(transactions)
                .environment(benefits)
                .environment(gmail)
                .tint(Theme.accent)
                .task {
                    debugLog(.app, "Launched \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                    catalog.loadIfNeeded()
                    account.attach(store: store, transactions: transactions, benefits: benefits)
                }
                .onOpenURL { account.handle(url: $0) }
                .onChange(of: store.cards) { _, cards in
                    Task { await DueReminders.reschedule(for: cards) }
                }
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
