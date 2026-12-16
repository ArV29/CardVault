import Foundation

/// What a scan found on a card.
struct ScannedCard: Sendable, Equatable {
    var number: String?
    var expiryMonth: Int?
    var expiryYear: Int?
    var holderName: String?

    var expiryText: String? {
        guard let expiryMonth, let expiryYear else { return nil }
        return String(format: "%02d/%02d", expiryMonth, expiryYear % 100)
    }

    var isEmpty: Bool { number == nil && expiryMonth == nil && holderName == nil }
}

/// Pulls the number, expiry and name out of OCR text lines. Runs entirely on the phone.
enum CardTextParser {
    private static let bannedNameWords: Set<String> = [
        "VALID", "THRU", "FROM", "UPTO", "MONTH", "YEAR", "BANK", "CARD", "CREDIT", "DEBIT", "PLATINUM",
        "SIGNATURE", "INFINITE", "WORLD", "ELITE", "GOLD", "RUPAY", "VISA", "MASTERCARD", "AMERICAN", "EXPRESS",
        "SELECT", "PRIVILEGE", "MEMBER", "SINCE", "AUTHORISED", "AUTHORIZED", "CUSTOMER", "CARE", "INTERNATIONAL",
        "CONTACTLESS", "ELECTRONIC", "USE", "ONLY", "BUSINESS", "PREMIER", "WEALTH", "TRAVEL", "CASHBACK", "HSBC",
        "SBI", "ICICI", "AXIS", "HDFC", "KOTAK", "YES", "IDFC", "FIRST", "BOB", "ONECARD", "AU", "AMAZON", "PAY",
        "CORAL", "OCTANE", "BPCL", "KIWI", "IXIGO", "TRAVELONE", "SAPPHIRO", "REGALIA", "MILLENNIA",
    ]

    static func parse(_ lines: [String]) -> ScannedCard {
        ScannedCard(
            number: number(in: lines),
            expiryMonth: expiry(in: lines)?.month,
            expiryYear: expiry(in: lines)?.year,
            holderName: name(in: lines)
        )
    }

    /// The first run of 13 to 19 digits (spaces allowed between groups) that passes the Luhn check.
    static func number(in lines: [String]) -> String? {
        let joined = lines.map { $0.replacingOccurrences(of: "O", with: "0") }
        var candidates: [String] = []
        for line in joined {
            let compact = line.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
            candidates += runs(ofDigitsIn: compact)
        }
        // Card numbers are often split across OCR lines: try neighbours joined too.
        for i in joined.indices.dropLast() {
            let pair = (joined[i] + joined[i + 1]).replacingOccurrences(of: " ", with: "")
            candidates += runs(ofDigitsIn: pair)
        }
        return candidates.first { (13...19).contains($0.count) && CardNumber.isValidLuhn($0) }
    }

    private static func runs(ofDigitsIn text: String) -> [String] {
        var runs: [String] = []
        var current = ""
        for ch in text {
            if ch.isASCII && ch.isNumber {
                current.append(ch)
            } else {
                if !current.isEmpty { runs.append(current) }
                current = ""
            }
        }
        if !current.isEmpty { runs.append(current) }
        return runs
    }

    /// MM/YY or MM/YYYY. When a card shows "valid from" and "valid thru", the later date wins.
    static func expiry(in lines: [String]) -> (month: Int, year: Int)? {
        let pattern = /(?:^|\D)(0[1-9]|1[0-2])\s?[\/\-]\s?(\d{4}|\d{2})(?!\d)/
        var found: [(month: Int, year: Int)] = []
        for line in lines {
            for match in line.matches(of: pattern) {
                guard let month = Int(match.output.1), var year = Int(match.output.2) else { continue }
                if year < 100 { year += 2000 }
                guard (2000...2099).contains(year) else { continue }
                found.append((month, year))
            }
        }
        return found.max { ($0.year, $0.month) < ($1.year, $1.month) }
    }

    /// A line of two to four alphabetic words in capitals that isn't bank or card wording.
    static func name(in lines: [String]) -> String? {
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let words = trimmed.split(separator: " ").map(String.init)
            guard (2...4).contains(words.count), trimmed.count <= 26 else { continue }
            guard trimmed == trimmed.uppercased() else { continue }
            guard words.allSatisfy({ word in word.allSatisfy { $0.isLetter || $0 == "." } }) else { continue }
            guard !words.contains(where: { bannedNameWords.contains($0.replacingOccurrences(of: ".", with: "")) }) else { continue }
            return trimmed
        }
        return nil
    }
}
