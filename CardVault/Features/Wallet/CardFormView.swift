import SwiftUI

/// Add or edit a card. Nothing here is masked: this is your own vault, unlocked by Face ID or PIN.
struct CardFormView: View {
    let editing: Card?

    @Environment(CardStore.self) private var store
    @Environment(CatalogStore.self) private var catalog
    @Environment(\.dismiss) private var dismiss

    private static let otherKey = "__other__"

    @State private var catalogKey: String = ""
    @State private var issuer = ""
    @State private var variant = ""
    @State private var network: CardNetwork = .visa
    @State private var presetIndex = 0
    @State private var nickname = ""
    @State private var number = ""
    @State private var expiry = ""
    @State private var cvv = ""
    @State private var pin = ""
    @State private var holder = ""
    @State private var limit = ""
    @State private var statementDay = 0
    @State private var dueDay = 0
    @State private var extras: [SecretField] = []
    @State private var error: String?
    @State private var loaded = false

    private var isOther: Bool { catalogKey == Self.otherKey }
    private var catalogCard: CatalogCard? { catalog.cards.first { $0.key == catalogKey } }

    private var face: CardFace {
        if let catalogCard { return catalogCard.face }
        return CardFace(
            issuer: issuer.isEmpty ? "Bank" : issuer,
            variant: variant.isEmpty ? "Card" : variant,
            network: network,
            design: DesignPresets.all[presetIndex].design
        )
    }

    private var expiryParts: (month: Int, year: Int)? {
        let d = CardNumber.digits(expiry)
        guard d.count == 4, let m = Int(d.prefix(2)), let y = Int(d.suffix(2)), (1...12).contains(m) else { return nil }
        return (m, 2000 + y)
    }

    private var numberHint: String? {
        let d = CardNumber.digits(number)
        guard d.count >= 12 else { return nil }
        return CardNumber.isValidLuhn(d) ? nil : "This number doesn't pass the card checksum. Check for a typo."
    }

    private var canSave: Bool {
        !catalogKey.isEmpty && (!isOther || !issuer.trimmingCharacters(in: .whitespaces).isEmpty)
            && (expiry.isEmpty || expiryParts != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CardArtView(
                        face: face,
                        number: number.isEmpty ? nil : CardNumber.formatted(number, network: face.network),
                        holder: holder.isEmpty ? nil : holder,
                        expiry: expiryParts.map { String(format: "%02d/%02d", $0.month, $0.year % 100) }
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .animation(.smooth, value: face)
                }

                Section("Card") {
                    Picker("Card", selection: $catalogKey) {
                        Text("Choose\u{2026}").tag("")
                        ForEach(catalog.cards) { Text($0.displayName).tag($0.key) }
                        Text("Other card").tag(Self.otherKey)
                    }
                    if isOther {
                        TextField("Bank, e.g. HDFC", text: $issuer)
                        TextField("Card name, e.g. Regalia Gold", text: $variant)
                        Picker("Network", selection: $network) {
                            ForEach(CardNetwork.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                        }
                        Picker("Design", selection: $presetIndex) {
                            ForEach(DesignPresets.all.indices, id: \.self) { Text(DesignPresets.all[$0].name).tag($0) }
                        }
                    }
                    TextField("Nickname (optional)", text: $nickname)
                }

                Section {
                    TextField("Card number", text: $number)
                        .keyboardType(.numberPad)
                        .font(.system(.body, design: .monospaced))
                        .onChange(of: number) { _, new in
                            let formatted = CardNumber.formatted(new, network: isOther ? CardNumber.network(for: new) ?? network : face.network)
                            if formatted != new { number = formatted }
                            if isOther, let detected = CardNumber.network(for: new) { network = detected }
                        }
                    TextField("Expiry MM/YY", text: $expiry)
                        .keyboardType(.numberPad)
                        .font(.system(.body, design: .monospaced))
                        .onChange(of: expiry) { _, new in
                            let d = String(CardNumber.digits(new).prefix(4))
                            let formatted = d.count > 2 ? "\(d.prefix(2))/\(d.dropFirst(2))" : d
                            if formatted != new { expiry = formatted }
                        }
                    HStack {
                        TextField("CVV", text: $cvv)
                        Divider()
                        TextField("Card PIN", text: $pin)
                    }
                    .keyboardType(.numberPad)
                    .font(.system(.body, design: .monospaced))
                    TextField("Name on card", text: $holder)
                        .textInputAutocapitalization(.characters)
                } header: {
                    Text("Details")
                } footer: {
                    if let numberHint {
                        Text(numberHint).foregroundStyle(Theme.warning)
                    } else if !expiry.isEmpty && expiryParts == nil {
                        Text("Enter the expiry as MM/YY.").foregroundStyle(Theme.warning)
                    } else {
                        Text("Number, CVV, PIN, name and extra fields are encrypted with AES-256 before they're saved.")
                    }
                }

                Section("Billing") {
                    TextField("Credit limit (\u{20B9})", text: $limit)
                        .keyboardType(.numberPad)
                    Picker("Statement day", selection: $statementDay) {
                        Text("Not set").tag(0)
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Picker("Due day", selection: $dueDay) {
                        Text("Not set").tag(0)
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }
                }

                Section {
                    ForEach($extras) { $field in
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Label, e.g. Net banking ID", text: $field.label)
                                .font(.subheadline.weight(.semibold))
                            TextField("Value", text: $field.value)
                                .font(.system(.body, design: .monospaced))
                        }
                    }
                    .onDelete { extras.remove(atOffsets: $0) }
                    Button("Add a field", systemImage: "plus.circle.fill") {
                        withAnimation { extras.append(SecretField(label: "", value: "")) }
                    }
                } header: {
                    Text("Extra secret fields")
                } footer: {
                    Text("Anything else for this card: IPIN, customer ID, net banking login, card control code.")
                }

                if let error {
                    Section { Text(error).foregroundStyle(Theme.due) }
                }
            }
            .navigationTitle(editing == nil ? "Add card" : "Edit card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!canSave)
                }
            }
            .onAppear(perform: loadExisting)
        }
        .interactiveDismissDisabled(!number.isEmpty || !cvv.isEmpty)
    }

    private func loadExisting() {
        guard !loaded else { return }
        loaded = true
        guard let card = editing else { return }
        let secrets = store.secrets(for: card)
        catalogKey = card.catalogKey ?? Self.otherKey
        issuer = card.issuer
        variant = card.variant
        network = card.network
        presetIndex = DesignPresets.all.firstIndex { $0.design == card.design } ?? 0
        nickname = card.nickname
        number = CardNumber.formatted(secrets.number, network: card.network)
        expiry = card.expiryText ?? ""
        cvv = secrets.cvv
        pin = secrets.pin
        holder = secrets.holderName
        extras = secrets.extras
        limit = card.creditLimit.map(String.init) ?? ""
        statementDay = card.statementDay ?? 0
        dueDay = card.dueDay ?? 0
    }

    private func save() {
        let f = face
        var card = editing ?? Card(issuer: f.issuer, variant: f.variant, network: f.network, design: f.design, sealedSecrets: Data())
        card.catalogKey = isOther ? nil : catalogKey
        card.issuer = f.issuer
        card.variant = f.variant
        card.network = f.network
        card.design = f.design
        card.nickname = nickname.trimmingCharacters(in: .whitespaces)
        card.expiryMonth = expiryParts?.month
        card.expiryYear = expiryParts?.year
        card.creditLimit = Int(CardNumber.digits(limit))
        card.statementDay = statementDay == 0 ? nil : statementDay
        card.dueDay = dueDay == 0 ? nil : dueDay

        let secrets = CardSecrets(
            number: CardNumber.digits(number),
            cvv: cvv.trimmingCharacters(in: .whitespaces),
            pin: pin.trimmingCharacters(in: .whitespaces),
            holderName: holder.trimmingCharacters(in: .whitespaces),
            extras: extras.filter { !$0.label.isEmpty || !$0.value.isEmpty }
        )
        do {
            try store.save(card, secrets: secrets)
            dismiss()
        } catch {
            self.error = "Couldn't save the card: \(error.localizedDescription)"
        }
    }
}
