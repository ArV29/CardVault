import Foundation

/// The bundled card catalog (`Resources/cards.json`): product links, designs and benefit templates.
struct CardCatalog: Codable, Sendable {
    let schemaVersion: Int
    let asOf: String
    let cards: [CatalogCard]
}

struct CatalogCard: Codable, Sendable, Identifiable, Hashable {
    let key: String
    let issuer: String
    let variant: String
    let network: CardNetwork
    let productURL: URL
    let design: CardDesign
    let benefits: [BenefitTemplate]

    var id: String { key }
    var displayName: String { "\(issuer) \(variant)" }
}

enum CardNetwork: String, Codable, Sendable, CaseIterable {
    case visa, mastercard, rupay, amex, diners
}

struct CardDesign: Codable, Sendable, Hashable {
    let from: String
    let to: String
    let ink: String
    let pattern: CardPattern
}

enum CardPattern: String, Codable, Sendable, CaseIterable {
    case hex, lines, waves, dots, brushed
}

struct BenefitTemplate: Codable, Sendable, Hashable {
    let kind: String
    let title: String
    let detail: String
}

enum CatalogError: Error {
    case missingFile
}

enum CatalogLoader {
    static func load(bundle: Bundle = .main) throws -> CardCatalog {
        guard let url = bundle.url(forResource: "cards", withExtension: "json") else {
            throw CatalogError.missingFile
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(CardCatalog.self, from: data)
    }
}

/// Holds the catalog for the UI. Firestore takes over in phase 3.
@MainActor
@Observable
final class CatalogStore {
    private(set) var cards: [CatalogCard] = []
    private(set) var loadError: String?

    func loadIfNeeded() {
        guard cards.isEmpty else { return }
        do {
            cards = try CatalogLoader.load().cards
        } catch {
            loadError = String(describing: error)
        }
    }
}
