import CryptoKit
import Foundation
import Testing
@testable import CardVault

private func ist(_ y: Int, _ m: Int, _ d: Int) -> Date {
    var c = DateComponents(year: y, month: m, day: d)
    c.timeZone = TimeZone(identifier: "Asia/Kolkata")
    return Calendar(identifier: .gregorian).date(from: c)!
}

private func sameDay(_ a: Date?, _ b: Date) -> Bool {
    guard let a else { return false }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
    return cal.isDate(a, inSameDayAs: b)
}

struct StatementTextTests {
    @Test func labelledLayout() {
        let text = """
        HDFC Bank Credit Card Statement
        Statement Date: 15/11/2026
        Total Amount Due: ₹12,345.67   Minimum Amount Due: ₹620.00
        Payment Due Date: 05/12/2026
        Credit Limit 2,00,000.00
        """
        let s = StatementText.summary(from: text)
        #expect(s?.totalDue == 12345.67)
        #expect(s?.minimumDue == 620)
        #expect(sameDay(s?.dueDate, ist(2026, 12, 5)))
        #expect(sameDay(s?.statementDate, ist(2026, 11, 15)))
    }

    @Test func tableLayout() {
        let text = """
        Statement Date  Payment Due Date  Total Amount Due  Minimum Amount Due
        18 Nov 2026     08 Dec 2026       1,02,450.00       5,123.00
        """
        let s = StatementText.summary(from: text)
        #expect(s?.totalDue == 102450)
        #expect(s?.minimumDue == 5123)
        #expect(sameDay(s?.dueDate, ist(2026, 12, 8)))
        #expect(sameDay(s?.statementDate, ist(2026, 11, 18)))
    }

    @Test func valuesOnNextLines() {
        let text = """
        Total Dues
        Rs. 8,999.00
        Min. Amt. Due
        Rs. 450.00
        Due Date
        December 10, 2026
        """
        let s = StatementText.summary(from: text)
        #expect(s?.totalDue == 8999)
        #expect(s?.minimumDue == 450)
        #expect(sameDay(s?.dueDate, ist(2026, 12, 10)))
    }

    @Test func creditBalanceMeansNothingDue() {
        let s = StatementText.summary(from: "Total Amount Due 1,250.00 Cr\nMinimum Amount Due 0.00")
        #expect(s?.totalDue == 0)
    }

    @Test func noTotalNoSummary() {
        #expect(StatementText.summary(from: "Thank you for banking with us. Due date 05/12/2026") == nil)
    }
}

struct GmailBridgeTests {
    @Test func decodesBridgeResponse() throws {
        let json = """
        {"ok":true,"cursor":1765000000,"transactions":[
          {"id":"gmail:abc","receivedAt":1765000000,"date":1764892800,"amount":1234.5,"last4":"4321","merchant":"SWIGGY","bank":"HDFC","credit":false},
          {"id":"gmail:def","receivedAt":1765000100,"amount":25000,"last4":"4444","merchant":"Payment / refund","bank":null,"credit":true}
        ]}
        """
        let r = try JSONDecoder().decode(BridgeResponse.self, from: Data(json.utf8))
        #expect(r.ok)
        #expect(r.transactions?.count == 2)
        #expect(r.transactions?[0].signedAmount == 1234.5)
        #expect(r.transactions?[1].signedAmount == -25000)
        #expect(r.transactions?[1].when == Date(timeIntervalSince1970: 1765000100))
    }

    @Test func onlyAppsScriptURLsAccepted() {
        #expect(GmailBridgeConfig.isValidURL("https://script.google.com/macros/s/AKfycbx123/exec") != nil)
        #expect(GmailBridgeConfig.isValidURL(" https://script.google.com/macros/s/AKfycbx123/exec\n") != nil)
        #expect(GmailBridgeConfig.isValidURL("http://script.google.com/macros/s/AKfycbx123/exec") == nil)
        #expect(GmailBridgeConfig.isValidURL("https://evil.example.com/macros/s/x/exec") == nil)
        #expect(GmailBridgeConfig.isValidURL("https://script.google.com/macros/s/AKfycbx123/dev") == nil)
    }

    private func card(_ issuer: String, _ last4: String) -> Card {
        var c = Card(issuer: issuer, variant: "X", network: .visa, design: DesignPresets.all[0].design, sealedSecrets: Data())
        c.last4 = last4
        return c
    }

    @Test func matchesByLast4ThenBank() {
        let sbi = card("SBI", "1111"), hdfc = card("HDFC", "1111"), amex = card("American Express", "1005"), icici = card("ICICI", "9876")
        let cards = [sbi, hdfc, amex, icici]
        #expect(GmailMatcher.card(last4: "9876", bank: nil, in: cards) == icici.id)
        #expect(GmailMatcher.card(last4: "1111", bank: "HDFC", in: cards) == hdfc.id)
        #expect(GmailMatcher.card(last4: "1005", bank: "American Express", in: cards) == amex.id)
        #expect(GmailMatcher.card(last4: "0000", bank: "ICICI", in: cards) == nil)
        #expect(GmailMatcher.card(last4: nil, bank: "ICICI", in: cards) == icici.id)
        #expect(GmailMatcher.card(last4: nil, bank: "Axis", in: cards) == nil)
    }
}

@MainActor
struct GmailImportTests {
    let crypto = CryptoService(key: SymmetricKey(size: .bits256))

    private func alert(_ id: String, amount: Double, merchant: String, credit: Bool = false) -> BridgeAlert {
        BridgeAlert(id: id, receivedAt: 1_765_000_000, date: 1_764_892_800, amount: amount, last4: "4321", merchant: merchant, bank: "HDFC", credit: credit)
    }

    @Test func importsOnceAndSkipsCSVDuplicates() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "cardvault-tests/\(UUID().uuidString)/transactions.json")
        let crypto = self.crypto
        let store = TransactionStore(fileURL: url) { crypto }
        let cardID = UUID()
        let a = alert("gmail:1", amount: 450, merchant: "SWIGGY")
        // Same spend already imported from a CSV statement.
        _ = try store.importRows([StatementCSV.Row(date: a.when, merchant: "ZOMATO", amount: 299)], cardID: cardID)
        let csvTwin = alert("gmail:2", amount: 299, merchant: "ZOMATO")
        let payment = alert("gmail:3", amount: 10_000, merchant: "Payment / refund", credit: true)

        #expect(try store.importAlerts([(cardID, a), (cardID, csvTwin), (cardID, payment)]) == 2)
        #expect(try store.importAlerts([(cardID, a)]) == 0)
        let paid = store.transactions.first { $0.dedupeKey == "gmail:3" }
        #expect(paid?.amount == -10_000)
        #expect(paid?.category == .payment)
        #expect(paid?.source == .email)
        #expect(store.merchant(store.transactions.first { $0.dedupeKey == "gmail:1" }!) == "SWIGGY")
    }
}

struct AmountDueTests {
    private var card: Card {
        Card(issuer: "SBI", variant: "Cashback", network: .visa, design: DesignPresets.all[0].design, sealedSecrets: Data())
    }

    @Test func dueUntilPaid() {
        var c = card
        #expect(c.amountDue == nil)
        c.statement = StatementSummary(totalDue: 5000, minimumDue: 250, dueDate: ist(2026, 12, 20), statementDate: ist(2026, 12, 1))
        #expect(c.amountDue == 5000)
        #expect(c.effectiveDueDay == 20)
        // A payment before the statement doesn't count against it.
        c.lastPaidAt = ist(2026, 11, 25); c.lastPaidAmount = 5000
        #expect(c.amountDue == 5000)
        c.lastPaidAt = ist(2026, 12, 10); c.lastPaidAmount = 2000
        #expect(c.amountDue == 3000)
        c.lastPaidAmount = nil
        #expect(c.amountDue == 0)
    }
}
