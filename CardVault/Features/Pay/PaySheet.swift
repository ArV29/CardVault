import SafariServices
import SwiftUI
import UIKit

/// Pay one card: amount, UPI app hand-off or the bank's page, then confirm it went through.
struct PaySheet: View {
    let cardID: Card.ID

    @Environment(CardStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @State private var amountText = ""
    @State private var awaitingReturn = false
    @State private var askConfirm = false
    @State private var safariURL: URL?
    @State private var copied = false

    private var card: Card? { store.card(id: cardID) }
    private var amount: Double? { Double(amountText.replacingOccurrences(of: ",", with: "")) }

    private var installedApps: [UPIApp] {
        UPIApp.allCases.filter { app in
            guard let probe = URL(string: app == .any ? "upi://pay" : (app.homeURL?.absoluteString ?? "")) else { return false }
            return UIApplication.shared.canOpenURL(probe)
        }
    }

    var body: some View {
        NavigationStack {
            if let card {
                content(card)
                    .onAppear {
                        if amountText.isEmpty, let due = card.amountDue, due > 0 {
                            amountText = PaymentLinks.format(due).replacingOccurrences(of: ",", with: "")
                        }
                    }
            }
        }
        .presentationDetents([.large])
    }

    private func amountChip(_ title: String, value: Double) -> some View {
        Button(title) { amountText = PaymentLinks.format(value).replacingOccurrences(of: ",", with: "") }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.glass)
    }

    private func content(_ card: Card) -> some View {
        let vpa = card.payUPIID ?? ""
        let hasVPA = PaymentLinks.isValidVPA(vpa)
        let page = card.payURL ?? PaymentLinks.bankPage(forIssuer: card.issuer)

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CardArtView(card: card)
                    .padding(.horizontal, 30)

                GlassPanel {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Amount")
                            .font(.subheadline)
                            .foregroundStyle(Theme.ink2)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\u{20B9}").font(.amount(34)).foregroundStyle(Theme.ink2)
                            TextField("0", text: $amountText)
                                .font(.amount(40))
                                .keyboardType(.decimalPad)
                                .foregroundStyle(Theme.ink)
                        }
                        if let statement = card.statement {
                            HStack(spacing: 8) {
                                if let due = card.amountDue, due > 0 {
                                    amountChip("Due \(inr(due))", value: due)
                                }
                                if let minimum = statement.minimumDue, minimum > 0, card.amountDue ?? 0 > 0 {
                                    amountChip("Min \(inr(minimum))", value: minimum)
                                }
                            }
                            if let dueDate = statement.dueDate {
                                Text("Statement of \(statement.asOf.formatted(.dateTime.day().month(.abbreviated))), due \(dueDate.formatted(.dateTime.day().month(.abbreviated).year()))")
                                    .font(.caption)
                                    .foregroundStyle(Theme.ink3)
                            }
                        } else {
                            Text("Total and minimum due fill in once this card's statement comes in from Gmail.")
                                .font(.caption)
                                .foregroundStyle(Theme.ink3)
                        }
                    }
                }

                Text(hasVPA ? "Pay with UPI to \(vpa)" : "Pay with a UPI app")
                    .font(.sectionTitle)
                    .foregroundStyle(Theme.ink)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(installedApps) { app in
                        Button {
                            pay(with: app, card: card, vpa: vpa, hasVPA: hasVPA)
                        } label: {
                            Label(app.name, systemImage: app.symbol)
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.glass)
                        .disabled(!hasVPA && app == .any)
                    }
                }
                if installedApps.isEmpty {
                    Text("No UPI app found on this iPhone.")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink2)
                }
                if !hasVPA {
                    Text("This card has no bill-payment UPI ID saved, so the app opens on its home screen. Go to its credit card bill section (Bharat Connect), pick \(card.issuer) and pay. You can add the UPI ID in Edit card \u{2192} Payments.")
                        .font(.caption)
                        .foregroundStyle(Theme.ink2)
                }

                if let page {
                    Button {
                        safariURL = page
                        awaitingReturn = true
                    } label: {
                        Label(card.payURL == nil ? "Open \(card.issuer)'s pay page" : "Open your pay page", systemImage: "safari")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.glass)
                }

                HStack {
                    Button {
                        let number = CardNumber.digits(store.secrets(for: card).number)
                        UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: number]],
                                                      options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(60)])
                        copied = true
                    } label: {
                        Label(copied ? "Card number copied" : "Copy card number", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.glass)
                    Spacer()
                    Button("Mark as paid") { askConfirm = true }
                        .buttonStyle(.glass)
                }
                .font(.subheadline.weight(.semibold))

                if let paid = card.lastPaidAt {
                    Text("Last marked paid \(paid.formatted(.dateTime.day().month().year()))\(card.lastPaidAmount.map { ", \u{20B9}\(PaymentLinks.format($0))" } ?? "").")
                        .font(.caption)
                        .foregroundStyle(Theme.ink3)
                }
            }
            .padding(Theme.screenPadding)
        }
        .background { AmbientBackground() }
        .navigationTitle("Pay \(card.displayName)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // UPI apps don't report back to iOS apps, so ask when you return.
            if phase == .active && awaitingReturn {
                awaitingReturn = false
                askConfirm = true
            }
        }
        .sheet(item: $safariURL, onDismiss: {
            if awaitingReturn { awaitingReturn = false; askConfirm = true }
        }) { url in
            SafariView(url: url).ignoresSafeArea()
        }
        .alert("Did the payment go through?", isPresented: $askConfirm) {
            Button("Yes, mark as paid") {
                try? store.markPaid(card.id, amount: amount)
                dismiss()
            }
            Button("No", role: .cancel) {}
        } message: {
            Text(amount.map { "\u{20B9}\(PaymentLinks.format($0)) for \(card.displayName)" } ?? card.displayName)
        }
        .sensoryFeedback(.success, trigger: copied) { _, new in new }
    }

    private func pay(with app: UPIApp, card: Card, vpa: String, hasVPA: Bool) {
        let url = hasVPA
            ? PaymentLinks.upiURL(app: app, vpa: vpa, payeeName: card.issuer, amount: amount, note: "\(card.displayName) bill")
            : app.homeURL
        guard let url else { return }
        awaitingReturn = true
        openURL(url)
    }
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

/// In-app Safari for bank pay pages.
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
