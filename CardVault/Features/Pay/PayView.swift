import SwiftUI

struct PayView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(title: "Pay", subtitle: "Bills due across your cards")
                    ComingSoonPanel(
                        symbol: "indianrupeesign.circle.fill",
                        title: "Pay bills by UPI or BillDesk",
                        detail: "Pick total or minimum due, then hand off to GPay, PhonePe, Paytm or your bank's page.",
                        phase: 9
                    )
                }
                .padding(Theme.screenPadding)
            }
            .background { AmbientBackground() }
        }
    }
}
