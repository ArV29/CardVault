import Foundation

/// Your cards on this iPhone: a JSON file in Application Support with iOS file protection,
/// and every secret already sealed with AES-GCM before it gets there. Firestore sync arrives in phase 3.
@MainActor
@Observable
final class CardStore {
    private(set) var cards: [Card] = []
    private(set) var lastError: String?

    private let fileURL: URL
    private let crypto: CryptoService?

    init(fileURL: URL = CardStore.defaultURL, crypto: CryptoService? = try? .live()) {
        self.fileURL = fileURL
        self.crypto = crypto
        load()
    }

    nonisolated static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "vault/cards.json")
    }

    // MARK: Reading

    func secrets(for card: Card) -> CardSecrets {
        guard let crypto else { return CardSecrets() }
        do {
            return try crypto.open(json: card.sealedSecrets, as: CardSecrets.self)
        } catch {
            lastError = "Couldn't decrypt \(card.displayName)"
            return CardSecrets()
        }
    }

    func card(id: Card.ID) -> Card? {
        cards.first { $0.id == id }
    }

    // MARK: Writing

    func save(_ card: Card, secrets: CardSecrets) throws {
        guard let crypto else { throw CryptoService.Failure.badBox }
        var card = card
        card.sealedSecrets = try crypto.seal(json: secrets)
        let digits = CardNumber.digits(secrets.number)
        card.last4 = String(digits.suffix(4))
        if let i = cards.firstIndex(where: { $0.id == card.id }) {
            cards[i] = card
        } else {
            cards.append(card)
        }
        try persist()
    }

    func delete(_ id: Card.ID) throws {
        cards.removeAll { $0.id == id }
        try persist()
    }

    func move(from source: IndexSet, to destination: Int) throws {
        cards.move(fromOffsets: source, toOffset: destination)
        try persist()
    }

    // MARK: File

    private struct FileFormat: Codable {
        var version = 1
        var cards: [Card]
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do {
            cards = try JSONDecoder().decode(FileFormat.self, from: data).cards
        } catch {
            lastError = "Couldn't read saved cards"
        }
    }

    private func persist() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(FileFormat(cards: cards))
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
    }
}
