import CryptoKit
import Foundation
import Testing
@testable import CardVault

struct CategorizerTests {
    @Test func knownMerchants() {
        #expect(Categorizer.category(for: "SWIGGY*BANGALORE") == .food)
        #expect(Categorizer.category(for: "BPCL FUEL STATION PUNE") == .fuel)
        #expect(Categorizer.category(for: "UBER INDIA SYSTEMS") == .travel)
        #expect(Categorizer.category(for: "AMAZON PAY INDIA") == .shopping)
        #expect(Categorizer.category(for: "NETFLIX.COM") == .entertainment)
        #expect(Categorizer.category(for: "PAYMENT RECEIVED - THANK YOU") == .payment)
        #expect(Categorizer.category(for: "Some Unknown Shop") == .other)
    }
}

struct StatementCSVTests {
    @Test func debitCreditColumns() throws {
        let csv = """
        Card statement for XXXX1234
        Date,Description,Debit,Credit
        05/12/2026,"SWIGGY, BANGALORE",450.00,
        07/12/2026,PAYMENT RECEIVED,,"12,000.00"
        """
        let rows = try StatementCSV.parse(csv)
        #expect(rows.count == 2)
        #expect(rows[0].merchant == "SWIGGY, BANGALORE")
        #expect(rows[0].amount == 450)
        #expect(rows[1].amount == -12000)
    }

    @Test func amountWithDrCr() throws {
        let csv = """
        Transaction Date,Transaction Details,Amount (INR),Dr/Cr
        01-Dec-2026,UBER TRIP,"1,234.50",Dr
        03-Dec-2026,REFUND AMAZON,500.00,Cr
        """
        let rows = try StatementCSV.parse(csv)
        #expect(rows.map(\.amount) == [1234.5, -500])
    }

    @Test func amountWithSuffix() throws {
        let csv = "Date,Narration,Amount\n2026-12-02,ZOMATO,250.00 Dr\n2026-12-04,CASHBACK,25.00 Cr\n"
        let rows = try StatementCSV.parse(csv)
        #expect(rows.map(\.amount) == [250, -25])
    }

    @Test func rejectsFilesWithoutHeaders() {
        #expect(throws: StatementCSV.Failure.noHeader) { try StatementCSV.parse("hello,world\n1,2") }
    }

    @Test func quotedFieldsWithDoubledQuotes() {
        #expect(StatementCSV.rows("a,\"b \"\"x\"\", c\",d") == [["a", "b \"x\", c", "d"]])
    }
}

struct AnalyzerTests {
    let cal = Calendar(identifier: .gregorian)
    let card = UUID()

    private func txn(_ y: Int, _ m: Int, _ d: Int, _ amount: Double, _ category: SpendCategory) -> Transaction {
        Transaction(cardID: card, date: cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!,
                    amount: amount, category: category, sealedMerchant: Data())
    }

    @Test func groupsByCategoryAndIgnoresPayments() {
        let txns = [txn(2026, 12, 2, 100, .food), txn(2026, 12, 3, 50, .food), txn(2026, 12, 4, 300, .travel), txn(2026, 12, 5, -5000, .payment)]
        let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 1))!
        let slices = SpendAnalyzer.byCategory(txns, in: start...cal.date(from: DateComponents(year: 2026, month: 12, day: 31))!)
        #expect(slices.map(\.category) == [.travel, .food])
        #expect(slices.map(\.total) == [300, 150])
    }

    @Test func monthlyIncludesEmptyMonths() {
        let txns = [txn(2026, 10, 2, 100, .food), txn(2026, 12, 3, 200, .shopping)]
        let months = SpendAnalyzer.monthly(txns, months: 3, now: cal.date(from: DateComponents(year: 2026, month: 12, day: 16))!, calendar: cal)
        #expect(months.map(\.total) == [100, 0, 200])
    }

    @Test func normalisesMerchants() {
        #expect(SpendAnalyzer.normalise("SWIGGY*BANGALORE 123456") == SpendAnalyzer.normalise("Swiggy Bangalore"))
    }
}

@MainActor
struct TransactionStoreTests {
    @Test func importSkipsDuplicatesAndEncryptsMerchants() throws {
        let crypto = CryptoService(key: SymmetricKey(size: .bits256))
        let url = FileManager.default.temporaryDirectory.appending(path: "cardvault-tests/\(UUID().uuidString)/transactions.json")
        let store = TransactionStore(fileURL: url) { crypto }
        let card = UUID()
        let rows = [StatementCSV.Row(date: .now, merchant: "SWIGGY BANGALORE", amount: 450),
                    StatementCSV.Row(date: .now, merchant: "UBER", amount: 300)]
        #expect(try store.importRows(rows, cardID: card) == 2)
        #expect(try store.importRows(rows, cardID: card) == 0)
        #expect(store.transactions.first { $0.amount == 450 }?.category == .food)

        let raw = try String(contentsOf: url, encoding: .utf8)
        #expect(!raw.contains("SWIGGY"))
        let reloaded = TransactionStore(fileURL: url) { crypto }
        #expect(Set(reloaded.transactions.map { reloaded.merchant($0) }) == ["SWIGGY BANGALORE", "UBER"])
    }
}
