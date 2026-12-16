import SwiftUI

struct AddTransactionView: View {
    let defaultCardID: UUID?
    @Environment(CardStore.self) private var cards
    @Environment(TransactionStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var cardID: UUID?
    @State private var amountText = ""
    @State private var merchant = ""
    @State private var date = Date.now
    @State private var category: SpendCategory = .other
    @State private var categoryTouched = false
    @State private var isRefund = false

    private var amount: Double? { Double(amountText.replacingOccurrences(of: ",", with: "")) }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Card", selection: $cardID) {
                    ForEach(cards.cards) { Text($0.displayName).tag(Optional($0.id)) }
                }
                Section {
                    TextField("Amount (\u{20B9})", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.amount(22))
                    Toggle("Refund or payment (money back)", isOn: $isRefund)
                    TextField("Merchant, e.g. Swiggy", text: $merchant)
                        .onChange(of: merchant) { _, new in
                            if !categoryTouched { category = Categorizer.category(for: new) }
                        }
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    Picker("Category", selection: Binding(get: { category }, set: { category = $0; categoryTouched = true })) {
                        ForEach(SpendCategory.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                } footer: {
                    Text("The category is guessed from the merchant; change it if it's wrong. The merchant name is encrypted.")
                }
            }
            .navigationTitle("Add transaction")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let cardID, let amount else { return }
                        try? store.add(cardID: cardID, date: date, amount: isRefund ? -abs(amount) : abs(amount),
                                       merchant: merchant.trimmingCharacters(in: .whitespaces),
                                       category: isRefund && !categoryTouched ? .payment : category)
                        dismiss()
                    }
                    .disabled(cardID == nil || (amount ?? 0) == 0 || merchant.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { cardID = defaultCardID ?? cards.cards.first?.id }
        }
    }
}
