import Foundation

/// Reads total due, minimum due, due date and statement date out of a statement PDF's text.
///
/// Banks lay these out two ways, and PDF text extraction keeps the reading order:
///   "Total Amount Due: ₹12,345.00  Minimum Amount Due: ₹620.00  Payment Due Date: 05/01/2027"
/// or as a table, labels first, values on the next line:
///   "Total Amount Due  Minimum Amount Due  Payment Due Date"
///   "12,345.00         620.00              05/01/2027"
/// So labels that come one after another with no value between them form a "run", and the
/// n-th label of a run takes the n-th value after the run.
enum StatementText {
    enum Field: CaseIterable { case total, minimum, dueDate, statementDate }

    static let labels: [(Field, String)] = [
        (.total, "total amount due"), (.total, "total payment due"), (.total, "total amount payable"),
        (.total, "total dues"), (.total, "total due"), (.total, "total outstanding"),
        (.minimum, "minimum amount due"), (.minimum, "minimum payment due"), (.minimum, "min\\.? amount due"),
        (.minimum, "min\\.? amt\\.? due"), (.minimum, "minimum due"), (.minimum, "minimum amount payable"),
        (.dueDate, "payment due date"), (.dueDate, "due date"), (.dueDate, "pay by"),
        (.statementDate, "statement date"), (.statementDate, "statement generation date"), (.statementDate, "bill date"),
    ]

    private enum Value {
        case amount(Double)
        case date(Date)
    }

    private struct Token {
        enum Kind { case label(Field), value(Value) }
        let kind: Kind
        let range: NSRange
    }

    static func summary(from text: String, sourceID: String? = nil) -> StatementSummary? {
        let fields = parse(text)
        guard let total = fields.total else { return nil }
        return StatementSummary(
            totalDue: total, minimumDue: fields.minimum,
            dueDate: fields.dueDate, statementDate: fields.statementDate,
            sourceID: sourceID
        )
    }

    static func parse(_ text: String) -> (total: Double?, minimum: Double?, dueDate: Date?, statementDate: Date?) {
        let tokens = tokenize(text)
        var amounts: [Field: Double] = [:]
        var dates: [Field: Date] = [:]

        var i = 0
        while i < tokens.count {
            // Collect a run of labels with no value between them.
            var run: [Field] = []
            while i < tokens.count, case .label(let f) = tokens[i].kind {
                run.append(f)
                i += 1
            }
            guard !run.isEmpty else { i += 1; continue }
            // Values that follow, up to the next label.
            var values: [Value] = []
            var j = i
            while j < tokens.count, case .value(let v) = tokens[j].kind {
                values.append(v)
                j += 1
            }
            for (n, field) in run.enumerated() {
                let wantsDate = field == .dueDate || field == .statementDate
                // The value in this label's slot if it's the right type, else the first of the right type.
                let slot = n < values.count ? [values[n]] : []
                for v in slot + values {
                    if wantsDate, case .date(let d) = v { dates[field] = dates[field] ?? d; break }
                    if !wantsDate, case .amount(let a) = v { amounts[field] = amounts[field] ?? a; break }
                }
            }
            i = j
        }
        return (amounts[.total], amounts[.minimum], dates[.dueDate], dates[.statementDate])
    }

    // MARK: Tokens

    private static let labelRegex: NSRegularExpression = {
        // Longest phrases first so "payment due date" wins over "due date".
        let alternatives = labels.map(\.1).sorted { $0.count > $1.count }
            .map { $0.replacingOccurrences(of: " ", with: "\\s+") }
        return try! NSRegularExpression(pattern: "\\b(" + alternatives.joined(separator: "|") + ")\\b", options: [.caseInsensitive])
    }()

    private static let dateRegex = try! NSRegularExpression(pattern:
        "\\b(\\d{1,2}[/\\-.]\\d{1,2}[/\\-.]\\d{2,4}" +
        "|\\d{4}-\\d{2}-\\d{2}" +
        "|\\d{1,2}(?:st|nd|rd|th)?[\\s\\-]+[A-Za-z]{3,9}[\\s\\-,]+\\d{2,4}" +
        "|[A-Za-z]{3,9}\\s+\\d{1,2},?\\s+\\d{4})\\b")

    private static let amountRegex = try! NSRegularExpression(pattern:
        "(?:(?:\u{20B9}|rs\\.?|inr|`)\\s*)?(-?\\d{1,3}(?:,\\d{2,3})+(?:\\.\\d{1,2})?|-?\\d+\\.\\d{2})(?:\\s*(cr|dr)\\b)?",
        options: [.caseInsensitive])

    private static let currencyRegex = try! NSRegularExpression(pattern:
        "(?:\u{20B9}|rs\\.?|inr|`)\\s*(\\d+)(?![\\d,.])", options: [.caseInsensitive])

    private static func tokenize(_ text: String) -> [Token] {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        var tokens: [Token] = []
        var taken: [NSRange] = []
        func free(_ r: NSRange) -> Bool { !taken.contains { NSIntersectionRange($0, r).length > 0 } }

        for m in labelRegex.matches(in: text, range: full) {
            let phrase = ns.substring(with: m.range).lowercased().replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            guard let field = labels.first(where: { phrase.range(of: "^" + $0.1 + "$", options: .regularExpression) != nil })?.0 else { continue }
            tokens.append(Token(kind: .label(field), range: m.range))
            taken.append(m.range)
        }
        for m in dateRegex.matches(in: text, range: full) where free(m.range) {
            guard let date = parseDate(ns.substring(with: m.range)) else { continue }
            tokens.append(Token(kind: .value(.date(date)), range: m.range))
            taken.append(m.range)
        }
        for m in amountRegex.matches(in: text, range: full) where free(m.range) {
            let number = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            guard var amount = Double(number.replacingOccurrences(of: ",", with: "")) else { continue }
            if m.range(at: 2).location != NSNotFound, ns.substring(with: m.range(at: 2)).lowercased() == "cr" {
                amount = 0   // a credit balance: nothing to pay
            }
            tokens.append(Token(kind: .value(.amount(max(0, amount))), range: m.range))
            taken.append(m.range)
        }
        for m in currencyRegex.matches(in: text, range: full) where free(m.range) {
            guard let amount = Double(ns.substring(with: m.range(at: 1))) else { continue }
            tokens.append(Token(kind: .value(.amount(amount)), range: m.range))
            taken.append(m.range)
        }
        return tokens.sorted { $0.range.location < $1.range.location }
    }

    private static let extraFormats = ["dd MMMM yyyy", "dd MMMM, yyyy", "MMMM dd, yyyy", "MMMM dd yyyy", "MMM dd yyyy", "dd MMM, yyyy", "dd.MM.yy", "d/M/yyyy", "d-M-yyyy"]

    static func parseDate(_ raw: String) -> Date? {
        let cleaned = raw
            .replacingOccurrences(of: "(\\d)(st|nd|rd|th)", with: "$1", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if let d = StatementCSV.parseDate(cleaned) { return d }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Kolkata")
        formatter.isLenient = false
        for format in extraFormats + ["dd MMM yyyy", "dd-MMM-yyyy", "dd MMM yy", "dd-MMM-yy"] {
            formatter.dateFormat = format
            if let d = formatter.date(from: cleaned) { return d }
        }
        return nil
    }
}
