import Foundation

/// One of your cards. Everything sensitive lives in `sealedSecrets`, an AES-GCM box of `CardSecrets`.
/// The rest is what the wallet needs to draw and sort cards without decrypting anything.
struct Card: Codable, Sendable, Identifiable, Hashable {
    var id = UUID()
    /// Key into cards.json when the card is one of the catalog cards.
    var catalogKey: String?
    var issuer: String
    var variant: String
    var network: CardNetwork
    var nickname: String = ""
    var last4: String = ""
    var expiryMonth: Int?
    var expiryYear: Int?
    var design: CardDesign
    var creditLimit: Int?
    var statementDay: Int?
    var dueDay: Int?
    /// UPI ID your bank gives this card for bill payments, if any.
    var payUPIID: String?
    /// Your own pay page for this card; otherwise the bank's known page is used.
    var payURL: URL?
    var lastPaidAt: Date?
    var lastPaidAmount: Double?
    /// Latest statement read from Gmail (phase 7).
    var statement: StatementSummary?
    var createdAt = Date.now
    var updatedAt: Date?
    /// Wallet order; lower comes first.
    var sortIndex: Double?
    var sealedSecrets: Data

    var displayName: String { nickname.isEmpty ? "\(issuer) \(variant)" : nickname }

    var expiryText: String? {
        guard let expiryMonth, let expiryYear else { return nil }
        return String(format: "%02d/%02d", expiryMonth, expiryYear % 100)
    }

    var face: CardFace {
        CardFace(issuer: issuer, variant: variant, network: network, design: design)
    }
}

/// The secret part of a card, never written to disk unencrypted.
struct CardSecrets: Codable, Sendable, Equatable {
    var number: String = ""
    var cvv: String = ""
    var pin: String = ""
    var holderName: String = ""
    var extras: [SecretField] = []
    /// Password that opens this card's statement PDFs (banks often use name + birth date).
    var statementPassword: String?
}

/// A custom secret, e.g. "Net banking ID" or "IPIN".
struct SecretField: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var label: String
    var value: String
}

/// What the card artwork needs.
struct CardFace: Sendable, Hashable {
    let issuer: String
    let variant: String
    let network: CardNetwork
    let design: CardDesign
}

extension CatalogCard {
    var face: CardFace { CardFace(issuer: issuer, variant: variant, network: network, design: design) }
}

/// Gradients offered for cards that aren't in the catalog.
enum DesignPresets {
    static let all: [(name: String, design: CardDesign)] = [
        ("Midnight", CardDesign(from: "#1B1F3B", to: "#4A3F8F", ink: "#FFFFFF", pattern: .hex)),
        ("Ocean", CardDesign(from: "#0B4F6C", to: "#20A4F3", ink: "#FFFFFF", pattern: .waves)),
        ("Emerald", CardDesign(from: "#0B6E4F", to: "#38B000", ink: "#FFFFFF", pattern: .lines)),
        ("Sunset", CardDesign(from: "#FF6A3D", to: "#C2185B", ink: "#FFFFFF", pattern: .waves)),
        ("Graphite", CardDesign(from: "#2B2B2F", to: "#5A5A63", ink: "#F5F6FA", pattern: .brushed)),
        ("Gold", CardDesign(from: "#B8860B", to: "#F2D17A", ink: "#1A1408", pattern: .dots)),
        ("Rose", CardDesign(from: "#F7C6D0", to: "#E26D8A", ink: "#2A0E16", pattern: .dots)),
        ("Violet", CardDesign(from: "#5B47F5", to: "#8E7BFF", ink: "#FFFFFF", pattern: .hex)),
    ]
}
