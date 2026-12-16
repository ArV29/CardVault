import Foundation

/// Pure functions behind the Spends charts, so they can be tested without the UI.
enum SpendAnalyzer {
    struct Slice: Identifiable, Equatable {
        let category: SpendCategory
        let total: Double
        var id: SpendCategory { category }
    }

    struct Month: Identifiable, Equatable {
        let start: Date
        let total: Double
        var id: Date { start }
    }

    struct MerchantTotal: Identifiable, Equatable {
        let name: String
        let total: Double
        let count: Int
        var id: String { name }
    }

    static func spends(_ txns: [Transaction], in range: ClosedRange<Date>) -> [Transaction] {
        txns.filter { range.contains($0.date) && $0.category.isSpend && $0.amount > 0 }
    }

    static func byCategory(_ txns: [Transaction], in range: ClosedRange<Date>) -> [Slice] {
        Dictionary(grouping: spends(txns, in: range), by: \.category)
            .map { Slice(category: $0.key, total: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.total > $1.total }
    }

    /// Spend per calendar month for the last `count` months, oldest first, empty months included.
    static func monthly(_ txns: [Transaction], months count: Int, now: Date, calendar: Calendar = .current) -> [Month] {
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now))!
        let starts = (0..<count).reversed().map { calendar.date(byAdding: .month, value: -$0, to: thisMonth)! }
        let earliest = starts.first!
        let recent = txns.filter { $0.date >= earliest && $0.category.isSpend && $0.amount > 0 }
        let grouped = Dictionary(grouping: recent) { calendar.date(from: calendar.dateComponents([.year, .month], from: $0.date))! }
        return starts.map { Month(start: $0, total: grouped[$0]?.reduce(0) { $0 + $1.amount } ?? 0) }
    }

    static func topMerchants(_ txns: [Transaction], merchant: (Transaction) -> String, in range: ClosedRange<Date>, limit: Int = 5) -> [MerchantTotal] {
        Dictionary(grouping: spends(txns, in: range)) { normalise(merchant($0)) }
            .map { MerchantTotal(name: $0.key, total: $0.value.reduce(0) { $0 + $1.amount }, count: $0.value.count) }
            .sorted { $0.total > $1.total }
            .prefix(limit)
            .map { $0 }
    }

    /// Spends since the last statement date (or this calendar month when the statement day isn't set).
    static func currentCycleSpend(_ txns: [Transaction], card: Card, now: Date, calendar: Calendar = .current) -> Double {
        let start: Date
        if let day = card.statementDay {
            start = calendar.date(byAdding: .day, value: 1, to: DueDates.previous(dueDay: day, from: calendar.date(byAdding: .day, value: 1, to: now)!, calendar: calendar))!
        } else {
            start = calendar.date(from: calendar.dateComponents([.year, .month], from: now))!
        }
        return txns.filter { $0.cardID == card.id && $0.date >= start && $0.date <= now && $0.category.isSpend }
            .reduce(0) { $0 + $1.amount }
    }

    /// "SWIGGY*BANGALORE 12345" and "Swiggy Bangalore" count as one merchant.
    static func normalise(_ merchant: String) -> String {
        let cleaned = merchant
            .replacingOccurrences(of: #"[*#/_\-]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\b\d{3,}\b"#, with: " ", options: .regularExpression)
            .split(separator: " ")
            .prefix(2)
            .joined(separator: " ")
        return cleaned.isEmpty ? "Unknown" : cleaned.capitalized
    }

    static func dedupeKey(date: Date, amount: Double, merchant: String, calendar: Calendar = .current) -> String {
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)|\(String(format: "%.2f", amount))|\(normalise(merchant).lowercased())"
    }
}
