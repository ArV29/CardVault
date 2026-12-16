import Foundation

/// Pulls new card alerts and statements through the Gmail bridge and files them under your cards.
/// Remembers how far it got (a time cursor per kind), so each run only fetches newer emails.
@MainActor
@Observable
final class GmailSync {
    struct Report: Equatable {
        var added = 0
        var unmatched = 0
        var statements = 0
        var locked: [String] = []
        var unreadable = 0

        var summary: String {
            var parts = ["\(added) new transaction\(added == 1 ? "" : "s")"]
            if statements > 0 { parts.append("\(statements) statement\(statements == 1 ? "" : "s")") }
            if unmatched > 0 { parts.append("\(unmatched) for cards not in your wallet") }
            if !locked.isEmpty { parts.append("locked PDF for \(locked.joined(separator: ", ")): add its statement password to the card") }
            if unreadable > 0 { parts.append("\(unreadable) PDF\(unreadable == 1 ? "" : "s") without readable totals") }
            return parts.joined(separator: " · ")
        }
    }

    enum State: Equatable {
        case idle
        case running
        case done(Report)
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var config: GmailBridgeConfig?

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        config = GmailBridgeConfig.load()
    }

    var isConfigured: Bool { config != nil }

    var lastRun: Date? {
        get { defaults.object(forKey: "gmail.lastRun") as? Date }
        set { defaults.set(newValue, forKey: "gmail.lastRun") }
    }

    private var transactionCursor: Double {
        get { defaults.double(forKey: "gmail.txnCursor") }
        set { defaults.set(newValue, forKey: "gmail.txnCursor") }
    }

    private var statementCursor: Double {
        get { defaults.double(forKey: "gmail.stmtCursor") }
        set { defaults.set(newValue, forKey: "gmail.stmtCursor") }
    }

    func save(_ config: GmailBridgeConfig) throws {
        try GmailBridgeConfig.save(config)
        if config.url != self.config?.url { resetCursors() }
        self.config = config
    }

    func disconnect() {
        GmailBridgeConfig.clear()
        config = nil
        resetCursors()
        state = .idle
    }

    /// Fetches everything again next time (duplicates are still skipped).
    func resetCursors() {
        transactionCursor = 0
        statementCursor = 0
        lastRun = nil
    }

    /// Returns the Gmail address the bridge runs as.
    func test(_ config: GmailBridgeConfig) async throws -> String {
        let response = try await GmailBridgeClient(config: config).call("ping")
        return response.email ?? "your Google account"
    }

    /// Runs on launch at most once an hour; the Sync button always runs.
    func runIfDue(cards: CardStore, transactions: TransactionStore) async {
        guard isConfigured, state != .running else { return }
        if let lastRun, Date.now.timeIntervalSince(lastRun) < 3600 { return }
        await run(cards: cards, transactions: transactions)
    }

    func run(cards: CardStore, transactions: TransactionStore) async {
        guard let config, state != .running else { return }
        state = .running
        debugLog(.gmail, "Sync started")
        let client = GmailBridgeClient(config: config)
        var report = Report()
        do {
            // 1. Alerts newer than the cursor (the bridge pages through Gmail itself).
            let alertResponse = try await client.call("transactions", since: transactionCursor)
            var matched: [(cardID: UUID, alert: BridgeAlert)] = []
            for alert in alertResponse.transactions ?? [] {
                if let id = GmailMatcher.card(last4: alert.last4, bank: alert.bank, in: cards.cards) {
                    matched.append((id, alert))
                } else {
                    report.unmatched += 1
                }
            }
            report.added = try transactions.importAlerts(matched)
            transactionCursor = max(transactionCursor, alertResponse.cursor ?? 0)

            // 2. Statements: open each PDF, read the totals, keep the newest per card.
            let response = try await client.call("statements", since: statementCursor)
            var heldBack: Double?
            for email in response.statements ?? [] {
                guard let cardID = GmailMatcher.card(last4: email.last4, bank: email.bank, in: cards.cards),
                      let card = cards.card(id: cardID) else { continue }
                let password = cards.secrets(for: card).statementPassword ?? ""
                var summary: StatementSummary?
                var wasLocked = false
                for pdf in email.pdfs {
                    guard let data = pdf.data else { continue }
                    switch StatementPDF.read(data, passwords: [password]) {
                    case .text(let text):
                        summary = summary ?? StatementText.summary(from: text, sourceID: "gmail:" + email.id)
                    case .locked:
                        wasLocked = true
                    case .unreadable:
                        break
                    }
                }
                if var summary {
                    if summary.statementDate == nil { summary.statementDate = Date(timeIntervalSince1970: email.receivedAt) }
                    if try cards.setStatement(summary, for: cardID) { report.statements += 1 }
                } else if wasLocked {
                    if !report.locked.contains(card.displayName) { report.locked.append(card.displayName) }
                    // Try this email again next time, once the password is added.
                    heldBack = min(heldBack ?? .infinity, email.receivedAt - 1)
                } else {
                    report.unreadable += 1
                }
            }
            let next = response.cursor ?? statementCursor
            statementCursor = max(statementCursor, min(next, heldBack ?? next))

            lastRun = .now
            state = .done(report)
            debugLog(.gmail, "Done: \(report.summary)")
        } catch {
            state = .failed(error.localizedDescription)
            debugLog(.error, "Gmail sync failed: \(error.localizedDescription)")
        }
    }
}
