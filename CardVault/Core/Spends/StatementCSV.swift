import Foundation

/// Reads the CSV that netbanking lets you download for a card. Column names vary by bank,
/// so it looks for a date column, a description column, and either one amount column
/// (with an optional Dr/Cr column) or separate debit and credit columns.
enum StatementCSV {
    struct Row: Equatable, Sendable {
        let date: Date
        let merchant: String
        /// Spend positive, credit negative.
        let amount: Double
    }

    enum Failure: Error, Equatable {
        case noHeader
        case noRows
    }

    static func parse(_ text: String) throws -> [Row] {
        let table = rows(text)
        guard let headerIndex = table.firstIndex(where: isHeader) else { throw Failure.noHeader }
        let header = table[headerIndex].map { $0.lowercased().trimmingCharacters(in: .whitespaces) }

        func column(_ names: [String]) -> Int? {
            header.firstIndex { cell in names.contains { cell.contains($0) } }
        }
        guard let dateCol = column(["transaction date", "txn date", "date"]),
              let descCol = column(["description", "narration", "details", "particulars", "merchant", "transaction details", "remarks"])
        else { throw Failure.noHeader }
        let debitCol = column(["debit", "withdrawal", "dr amount"])
        let creditCol = column(["credit", "deposit", "cr amount"])
        let amountCol = column(["amount", "inr", "value"]).flatMap { $0 == debitCol || $0 == creditCol ? nil : $0 }
        let typeCol = column(["dr/cr", "cr/dr", "type", "debit/credit"])

        var result: [Row] = []
        for cells in table[(headerIndex + 1)...] {
            func cell(_ i: Int?) -> String { i.flatMap { $0 < cells.count ? cells[$0] : nil } ?? "" }
            guard let date = parseDate(cell(dateCol)) else { continue }
            let merchant = cell(descCol).trimmingCharacters(in: .whitespaces)
            var amount: Double?
            if let debit = parseAmount(cell(debitCol)), debit != 0 {
                amount = abs(debit)
            } else if let credit = parseAmount(cell(creditCol)), credit != 0 {
                amount = -abs(credit)
            } else if let value = parseAmount(cell(amountCol)) {
                let raw = cell(amountCol).lowercased() + " " + cell(typeCol).lowercased()
                let isCredit = raw.contains("cr") && !raw.contains("dr")
                amount = isCredit ? -abs(value) : value
            }
            guard let amount, !merchant.isEmpty else { continue }
            result.append(Row(date: date, merchant: merchant, amount: amount))
        }
        guard !result.isEmpty else { throw Failure.noRows }
        return result
    }

    private static func isHeader(_ cells: [String]) -> Bool {
        let joined = cells.joined(separator: " ").lowercased()
        return joined.contains("date") && (joined.contains("amount") || joined.contains("debit") || joined.contains("withdrawal"))
    }

    static func parseAmount(_ text: String) -> Double? {
        let cleaned = text.lowercased()
            .replacingOccurrences(of: "\u{20B9}", with: "")
            .replacingOccurrences(of: "inr", with: "")
            .replacingOccurrences(of: "rs.", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "cr", with: "")
            .replacingOccurrences(of: "dr", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty else { return nil }
        if cleaned.hasPrefix("("), cleaned.hasSuffix(")") {
            return Double(cleaned.dropFirst().dropLast()).map { -$0 }
        }
        return Double(cleaned)
    }

    private static let dateFormats = [
        "dd/MM/yyyy", "dd-MM-yyyy", "dd.MM.yyyy", "dd/MM/yy", "dd-MM-yy",
        "dd MMM yyyy", "dd-MMM-yyyy", "dd MMM yy", "dd-MMM-yy", "yyyy-MM-dd", "MMM dd, yyyy",
        "dd/MM/yyyy HH:mm:ss", "dd/MM/yyyy HH:mm", "yyyy-MM-dd HH:mm:ss",
    ]

    static func parseDate(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_IN")
        formatter.timeZone = TimeZone(identifier: "Asia/Kolkata")
        formatter.isLenient = false
        for format in dateFormats {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) { return date }
        }
        return nil
    }

    /// RFC 4180-style splitting: commas, quoted fields, doubled quotes, CRLF.
    static func rows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var chars = text.makeIterator()
        var pending: Character?
        while let ch = pending ?? chars.next() {
            pending = nil
            if quoted {
                if ch == "\"" {
                    if let next = chars.next() {
                        if next == "\"" { field.append("\"") } else { quoted = false; pending = next }
                    } else {
                        quoted = false
                    }
                } else {
                    field.append(ch)
                }
                continue
            }
            switch ch {
            case "\"": quoted = true
            case ",": row.append(field); field = ""
            case "\n", "\r\n", "\r":
                row.append(field); field = ""
                if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
                row = []
            default: field.append(ch)
            }
        }
        row.append(field)
        if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
        return rows.map { $0.map { $0.trimmingCharacters(in: .whitespaces) } }
    }
}
