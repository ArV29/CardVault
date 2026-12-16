import SwiftUI

/// The four main tabs from the approved prototype. iOS 26 draws the tab bar in Liquid Glass.
struct RootView: View {
    @State private var catalog = CatalogStore()
    @State private var store = CardStore()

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
        .environment(catalog)
        .environment(store)
        .task { catalog.loadIfNeeded() }
    }
}
