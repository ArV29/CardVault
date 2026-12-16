import Foundation

/// Your transactions on this iPhone (encrypted merchant names), mirrored to
/// users/{uid}/transactions in Firestore when you're signed in.
@MainActor
@Observable
final class TransactionStore {
    private(set) var transactions: [Transaction] = []
    @ObservationIgnored private var merchantCache: [UUID: String] = [:]
    @ObservationIgnored weak var sync: (any TransactionSyncing)?
    @ObservationIgnored private let cryptoProvider: @MainActor () -> CryptoService?
    private let fileURL: URL

    init(fileURL: URL = TransactionStore.defaultURL, crypto: @escaping @MainActor () -> CryptoService?) {
        self.fileURL = fileURL
        self.cryptoProvider = crypto
        load()
    }

    nonisolated static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "vault/transactions.json")
    }

    func merchant(_ txn: Transaction) -> String {
        if let cached = merchantCache[txn.id] { return cached }
        let text = (try? cryptoProvider()?.openString(txn.sealedMerchant)) ?? "Unknown"
        merchantCache[txn.id] = text
        return text
    }

    func transactions(for cardID: UUID?) -> [Transaction] {
        guard let cardID else { return transactions }
        return transactions.filter { $0.cardID == cardID }
    }

    // MARK: Writing

    @discardableResult
    func add(cardID: UUID, date: Date, amount: Double, merchant: String, category: SpendCategory? = nil, source: Transaction.Source = .manual) throws -> Transaction {
        guard let crypto = cryptoProvider() else { throw CryptoService.Failure.badBox }
        let txn = Transaction(
            cardID: cardID, date: date, amount: amount,
            category: category ?? Categorizer.category(for: merchant),
            sealedMerchant: try crypto.seal(merchant),
            source: source,
            dedupeKey: SpendAnalyzer.dedupeKey(date: date, amount: amount, merchant: merchant),
            updatedAt: .now
        )
        transactions.append(txn)
        merchantCache[txn.id] = merchant
        sortAndPersist()
        sync?.upsert([txn])
        return txn
    }

    /// Imports statement rows for one card, skipping any already present. Returns how many were added.
    func importRows(_ rows: [StatementCSV.Row], cardID: UUID) throws -> Int {
        guard let crypto = cryptoProvider() else { throw CryptoService.Failure.badBox }
        let existing = Set(transactions.filter { $0.cardID == cardID }.compactMap(\.dedupeKey))
        var added: [Transaction] = []
        for row in rows {
            let key = SpendAnalyzer.dedupeKey(date: row.date, amount: row.amount, merchant: row.merchant)
            guard !existing.contains(key), !added.contains(where: { $0.dedupeKey == key }) else { continue }
            let txn = Transaction(
                cardID: cardID, date: row.date, amount: row.amount,
                category: row.amount < 0 ? .payment : Categorizer.category(for: row.merchant),
                sealedMerchant: try crypto.seal(row.merchant),
                source: .csv, dedupeKey: key, updatedAt: .now
            )
            merchantCache[txn.id] = row.merchant
            added.append(txn)
        }
        transactions += added
        sortAndPersist()
        if !added.isEmpty { sync?.upsert(added) }
        return added.count
    }

    /// Adds card alerts pulled from Gmail. Each email is added once (keyed by its Gmail id), and an
    /// alert that matches a row you already imported from CSV (same date, amount and merchant) is skipped.
    func importAlerts(_ alerts: [(cardID: UUID, alert: BridgeAlert)]) throws -> Int {
        guard let crypto = cryptoProvider() else { throw CryptoService.Failure.badBox }
        var seen = Set(transactions.compactMap(\.dedupeKey))
        var added: [Transaction] = []
        for (cardID, alert) in alerts {
            let contentKey = SpendAnalyzer.dedupeKey(date: alert.when, amount: alert.signedAmount, merchant: alert.merchant)
            guard !seen.contains(alert.id), !seen.contains(contentKey) else { continue }
            let txn = Transaction(
                cardID: cardID, date: alert.when, amount: alert.signedAmount,
                category: alert.credit ? .payment : Categorizer.category(for: alert.merchant),
                sealedMerchant: try crypto.seal(alert.merchant),
                source: .email, dedupeKey: alert.id, updatedAt: .now
            )
            seen.insert(alert.id)
            seen.insert(contentKey)
            merchantCache[txn.id] = alert.merchant
            added.append(txn)
        }
        transactions += added
        sortAndPersist()
        if !added.isEmpty { sync?.upsert(added) }
        return added.count
    }

    func setCategory(_ category: SpendCategory, for id: UUID) {
        guard let i = transactions.firstIndex(where: { $0.id == id }) else { return }
        transactions[i].category = category
        transactions[i].updatedAt = .now
        sortAndPersist()
        sync?.upsert([transactions[i]])
    }

    func delete(_ id: UUID) {
        transactions.removeAll { $0.id == id }
        merchantCache[id] = nil
        sortAndPersist()
        sync?.delete(id)
    }

    // MARK: Sync

    func applyRemote(_ remote: [Transaction]) {
        transactions = remote
        merchantCache = [:]
        sortAndPersist()
    }

    /// Re-seal merchants with a new data key (vault restored on a new phone).
    func adopt(old: CryptoService, new: CryptoService) throws {
        guard old.keyID != new.keyID else { return }
        for i in transactions.indices {
            let text = try old.openString(transactions[i].sealedMerchant)
            transactions[i].sealedMerchant = try new.seal(text)
        }
        merchantCache = [:]
        sortAndPersist()
    }

    func wipe() {
        transactions = []
        merchantCache = [:]
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: File

    private struct FileFormat: Codable {
        var version = 1
        var transactions: [Transaction]
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let file = try? JSONDecoder().decode(FileFormat.self, from: data) else { return }
        transactions = file.transactions
    }

    private func sortAndPersist() {
        transactions.sort { $0.date > $1.date }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(FileFormat(transactions: transactions))
                .write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
        } catch {
            // Firestore still has the change when signed in; the next save retries the file.
        }
    }
}

@MainActor
protocol TransactionSyncing: AnyObject {
    func upsert(_ txns: [Transaction])
    func delete(_ id: UUID)
}
