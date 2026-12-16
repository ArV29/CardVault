import SwiftUI

struct SpendsView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(title: "Spends", subtitle: "Where your money goes, per card")
                    ComingSoonPanel(
                        symbol: "chart.pie.fill",
                        title: "Spend analyzer",
                        detail: "Category donut, monthly bars, top merchants and limit used, built from your statements and alerts.",
                        phase: 8
                    )
                }
                .padding(Theme.screenPadding)
            }
            .background { AmbientBackground() }
        }
    }
}
