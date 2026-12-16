import SwiftUI

/// After unlocking: sign-in and vault screens when needed, otherwise the four tabs.
struct RootView: View {
    @Environment(CloudAccount.self) private var account

    var body: some View {
        switch account.state {
        case .signedOut where !account.skippedSignIn:
            SignInView()
        case .working(let message):
            WorkingView(message: message)
        case .needsVaultSetup:
            VaultPassphraseView(mode: .create)
        case .needsVaultUnlock:
            VaultPassphraseView(mode: .unlock)
        default:
            MainTabs()
        }
    }
}

/// The four main tabs from the approved prototype. iOS 26 draws the tab bar in Liquid Glass.
struct MainTabs: View {
    @Environment(GmailSync.self) private var gmail
    @Environment(CardStore.self) private var cards
    @Environment(TransactionStore.self) private var transactions

    var body: some View {
        TabView {
            Tab("Wallet", systemImage: "creditcard.fill") {
                WalletView()
            }
            Tab("Spends", systemImage: "chart.pie.fill") {
                SpendsView()
            }
            Tab("Pay", systemImage: "indianrupeesign.circle.fill") {
                PayView()
            }
            Tab("Perks", systemImage: "sparkles") {
                PerksView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .task { await gmail.runIfDue(cards: cards, transactions: transactions) }
    }
}
