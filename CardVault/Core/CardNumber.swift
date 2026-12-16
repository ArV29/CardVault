import Foundation

/// Card number helpers: Luhn validation, network detection and display formatting.
enum CardNumber {
    static func digits(_ text: String) -> String {
        String(text.filter { $0.isASCII && $0.isNumber })
    }

    static func isValidLuhn(_ text: String) -> Bool {
        let numbers = digits(text).compactMap { Int(String($0)) }
        guard (12...19).contains(numbers.count) else { return false }
        var sum = 0
        for (index, digit) in numbers.reversed().enumerated() {
            if index % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }

    /// Best guess from the leading digits; the user can always change it.
    static func network(for text: String) -> CardNetwork? {
        let d = digits(text)
        guard let first2 = Int(d.prefix(2)), let first4 = Int(d.prefix(4)) else {
            return d.hasPrefix("4") ? .visa : nil
        }
        if d.hasPrefix("4") { return .visa }
        if first2 == 34 || first2 == 37 { return .amex }
        if (51...55).contains(first2) || (2221...2720).contains(first4) { return .mastercard }
        if first2 == 36 || first2 == 38 || (3000...3059).contains(first4) { return .diners }
        if first2 == 60 || first2 == 65 || first2 == 81 || first2 == 82 || first4 == 5085 || first4 == 5086 || first4 == 3530 { return .rupay }
        return nil
    }

    /// Amex shows 4-6-5, everything else groups of four.
    static func formatted(_ text: String, network: CardNetwork?) -> String {
        let d = digits(text)
        let groups: [Int] = network == .amex ? [4, 6, 5] : Array(repeating: 4, count: 5)
        var parts: [String] = []
        var index = d.startIndex
        for size in groups where index < d.endIndex {
            let end = d.index(index, offsetBy: size, limitedBy: d.endIndex) ?? d.endIndex
            parts.append(String(d[index..<end]))
            index = end
        }
        return parts.joined(separator: " ")
    }
}
