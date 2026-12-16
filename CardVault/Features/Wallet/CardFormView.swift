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
    /// -1 = the card's default look, 0... = a preset, `customIndex` = your own colours.
    @State private var presetIndex = -1
    @State private var customFrom = Color(hex: "#5B47F5")
    @State private var customTo = Color(hex: "#13B39A")
    @State private var customPattern: CardPattern = .waves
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
    @State private var statementPassword = ""
    @State private var upiID = ""
    @State private var payPage = ""
    @State private var payMobile = UserDefaults.standard.string(forKey: "pay.mobile") ?? ""
    @State private var error: String?
    @State private var loaded = false
    @State private var showScanner = false

    private var isOther: Bool { catalogKey == Self.otherKey }
    private var catalogCard: CatalogCard? { catalog.cards.first { $0.key == catalogKey } }

    private static let customIndex = 1_000

    private var defaultDesign: CardDesign {
        catalogCard?.design ?? IssuerDesigns.design(forIssuer: issuer) ?? DesignPresets.all[0].design
    }

    private var design: CardDesign {
        switch presetIndex {
        case Self.customIndex: .custom(from: customFrom, to: customTo, pattern: customPattern)
        case DesignPresets.all.indices: DesignPresets.all[presetIndex].design
        default: defaultDesign
        }
    }

    private var face: CardFace {
        if let catalogCard {
            return CardFace(issuer: catalogCard.issuer, variant: catalogCard.variant, network: catalogCard.network, design: design)
        }
        return CardFace(
            issuer: issuer.isEmpty ? "Bank" : issuer,
            variant: variant.isEmpty ? "Card" : variant,
            network: network,
            design: design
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
                    .accessibilityIdentifier("cardPicker")
                    if isOther {
                        TextField("Bank, e.g. HDFC", text: $issuer)
                        TextField("Card name, e.g. Regalia Gold", text: $variant)
                        Picker("Network", selection: $network) {
                            ForEach(CardNetwork.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                        }
                    }
                    TextField("Nickname (optional)", text: $nickname)
                }

                Section {
                    Picker("Look", selection: $presetIndex) {
                        Text(catalogCard != nil || IssuerDesigns.design(forIssuer: issuer) != nil ? "Bank design" : "Default").tag(-1)
                        ForEach(DesignPresets.all.indices, id: \.self) { Text(DesignPresets.all[$0].name).tag($0) }
                        Text("Custom colours").tag(Self.customIndex)
                    }
                    if presetIndex == Self.customIndex {
                        ColorPicker("Top colour", selection: $customFrom, supportsOpacity: false)
                        ColorPicker("Bottom colour", selection: $customTo, supportsOpacity: false)
                        Picker("Pattern", selection: $customPattern) {
                            ForEach(CardPattern.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                } header: {
                    Text("Design")
                }

                Section {
                    Button("Scan card with camera or photo", systemImage: "camera.viewfinder") { showScanner = true }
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
                    if let template = UPITemplates.template(forIssuer: face.issuer) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(face.issuer) format: \(template.format)")
                                .font(.footnote.monospaced())
                                .foregroundStyle(Theme.ink2)
                            if template.needsMobile {
                                TextField("Mobile number registered with \(face.issuer)", text: $payMobile)
                                    .keyboardType(.phonePad)
                            }
                            let suggestion = template.build(cardNumber: number, mobile: payMobile)
                            Button(suggestion.map { "Use \($0)" } ?? (template.needsMobile ? "Enter the card number and mobile to fill it" : "Enter the card number to fill it")) {
                                if let suggestion {
                                    upiID = suggestion
                                    UserDefaults.standard.set(payMobile, forKey: "pay.mobile")
                                }
                            }
                            .disabled(suggestion == nil)
                            switch template.source {
                            case .official(let link):
                                Link("Format from \(face.issuer)'s own page", destination: URL(string: link)!)
                                    .font(.caption)
                            case .community(let link):
                                Link("Community-reported format, not confirmed by the bank. Pay a small amount first.", destination: URL(string: link)!)
                                    .font(.caption)
                                    .foregroundStyle(Theme.warning)
                            }
                        }
                    }
                    TextField("Bill-payment UPI ID (if your bank has one)", text: $upiID)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Your pay page URL (optional)", text: $payPage)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Payments")
                } footer: {
                    if !upiID.isEmpty && !PaymentLinks.isValidVPA(upiID) {
                        Text("A UPI ID looks like name@bank.").foregroundStyle(Theme.warning)
                    } else {
                        Text("Some banks give each card a UPI ID for paying its bill; check your bank's app. Without one, Pay opens your UPI app's bill section or the bank's page.")
                    }
                }

                Section {
                    TextField("e.g. RAHU0512", text: $statementPassword)
                        .font(.system(.body, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Statement PDF password")
                } footer: {
                    Text("Lets the Gmail sync open this card's statement. Banks usually use the first 4 letters of your name plus your birth date (DDMM); the statement email says which.")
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
            .sheet(isPresented: $showScanner) {
                ScanCardView(onResult: apply)
            }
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
        let catalogDesign = card.catalogKey.flatMap { key in catalog.cards.first { $0.key == key }?.design }
        if card.design == catalogDesign ?? IssuerDesigns.design(forIssuer: card.issuer) {
            presetIndex = -1
        } else if let i = DesignPresets.all.firstIndex(where: { $0.design == card.design }) {
            presetIndex = i
        } else {
            presetIndex = Self.customIndex
            customFrom = Color(hex: card.design.from)
            customTo = Color(hex: card.design.to)
            customPattern = card.design.pattern
        }
        nickname = card.nickname
        number = CardNumber.formatted(secrets.number, network: card.network)
        expiry = card.expiryText ?? ""
        cvv = secrets.cvv
        pin = secrets.pin
        holder = secrets.holderName
        extras = secrets.extras
        statementPassword = secrets.statementPassword ?? ""
        limit = card.creditLimit.map(String.init) ?? ""
        statementDay = card.statementDay ?? 0
        dueDay = card.dueDay ?? 0
        upiID = card.payUPIID ?? ""
        payPage = card.payURL?.absoluteString ?? ""
    }

    private func apply(_ scan: ScannedCard) {
        if let n = scan.number {
            number = CardNumber.formatted(n, network: CardNumber.network(for: n))
            if isOther || catalogKey.isEmpty, let detected = CardNumber.network(for: n) { network = detected }
        }
        if let text = scan.expiryText { expiry = text }
        if let name = scan.holderName { holder = name }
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
        let trimmedUPI = upiID.trimmingCharacters(in: .whitespaces)
        card.payUPIID = PaymentLinks.isValidVPA(trimmedUPI) ? trimmedUPI : nil
        let trimmedPage = payPage.trimmingCharacters(in: .whitespaces)
        card.payURL = trimmedPage.hasPrefix("https://") ? URL(string: trimmedPage) : nil

        let secrets = CardSecrets(
            number: CardNumber.digits(number),
            cvv: cvv.trimmingCharacters(in: .whitespaces),
            pin: pin.trimmingCharacters(in: .whitespaces),
            holderName: holder.trimmingCharacters(in: .whitespaces),
            extras: extras.filter { !$0.label.isEmpty || !$0.value.isEmpty },
            statementPassword: statementPassword.isEmpty ? nil : statementPassword
        )
        do {
            try store.save(card, secrets: secrets)
            dismiss()
        } catch {
            self.error = "Couldn't save the card: \(error.localizedDescription)"
        }
    }
}
