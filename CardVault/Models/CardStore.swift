import Foundation

/// Where card changes go besides this iPhone (Firestore once you're signed in).
@MainActor
protocol CardSyncing: AnyObject {
    func upsert(_ cards: [Card])
    func delete(_ id: Card.ID)
}

/// Your cards on this iPhone: a JSON file in Application Support with iOS file protection,
/// and every secret already sealed with AES-GCM before it gets there.
/// When you're signed in, every change is also written to Firestore and
/// the Firestore copy (with its offline cache) becomes the source of truth.
@MainActor
@Observable
final class CardStore {
    private(set) var cards: [Card] = []
    private(set) var lastError: String?
    private(set) var crypto: CryptoService?

    @ObservationIgnored weak var sync: CardSyncing?
    private let fileURL: URL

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
            debugLog(.error, lastError ?? "")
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
        card.last4 = String(CardNumber.digits(secrets.number).suffix(4))
        card.updatedAt = .now
        if let i = cards.firstIndex(where: { $0.id == card.id }) {
            cards[i] = card
        } else {
            card.sortIndex = (cards.compactMap(\.sortIndex).max() ?? Double(cards.count)) + 1
            cards.append(card)
        }
        try persist()
        sync?.upsert([card])
    }

    func delete(_ id: Card.ID) throws {
        cards.removeAll { $0.id == id }
        try persist()
        sync?.delete(id)
    }

    func move(from source: IndexSet, to destination: Int) throws {
        cards.move(fromOffsets: source, toOffset: destination)
        for i in cards.indices {
            cards[i].sortIndex = Double(i)
            cards[i].updatedAt = .now
        }
        try persist()
        sync?.upsert(cards)
    }

    /// Records a bill payment you confirmed (UPI apps don't report results back to iOS apps).
    func markPaid(_ id: Card.ID, amount: Double?, at date: Date = .now) throws {
        guard let i = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[i].lastPaidAt = date
        cards[i].lastPaidAmount = amount
        cards[i].updatedAt = .now
        try persist()
        sync?.upsert([cards[i]])
    }

    /// Saves the latest statement for a card. Older statements than the one already stored are ignored.
    @discardableResult
    func setStatement(_ statement: StatementSummary, for id: Card.ID) throws -> Bool {
        guard let i = cards.firstIndex(where: { $0.id == id }) else { return false }
        if let current = cards[i].statement,
           current.asOf > statement.asOf || current.sourceID == statement.sourceID { return false }
        cards[i].statement = statement
        cards[i].updatedAt = .now
        try persist()
        sync?.upsert([cards[i]])
        return true
    }

    // MARK: Sync and keys

    /// Replace the local list with what Firestore holds.
    func applyRemote(_ remote: [Card]) {
        cards = remote.sorted { ($0.sortIndex ?? 0, $0.createdAt) < ($1.sortIndex ?? 0, $1.createdAt) }
        try? persist()
    }

    /// Re-encrypts every card with a new data key (the one restored from your vault), then uses it from now on.
    func adopt(_ newCrypto: CryptoService) throws {
        if let old = crypto, old.keyID != newCrypto.keyID {
            for i in cards.indices {
                let secrets = try old.open(json: cards[i].sealedSecrets, as: CardSecrets.self)
                cards[i].sealedSecrets = try newCrypto.seal(json: secrets)
                cards[i].updatedAt = .now
            }
            try persist()
        }
        crypto = newCrypto
    }

    /// Removes every card and the data key from this iPhone (after sign-out; they stay in your cloud account).
    func wipe() {
        cards = []
        try? FileManager.default.removeItem(at: fileURL)
        CryptoService.forgetKey()
        crypto = try? .live()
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
            debugLog(.error, "Couldn't read saved cards: \(error.localizedDescription)")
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
