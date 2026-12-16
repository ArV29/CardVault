import Foundation

/// Turns a bank's product page into plain text and keeps the parts about benefits,
/// so it fits the on-device model's context window.
enum PageText {
    static let keywords = [
        "reward", "point", "cashback", "cash back", "lounge", "fee", "waiver", "waived", "milestone",
        "voucher", "insurance", "cover", "fuel", "surcharge", "dining", "discount", "%", "complimentary",
        "welcome", "renewal", "annual", "spend", "earn", "miles", "redeem", "golf", "movie", "forex", "markup",
    ]

    static func plainText(fromHTML html: String) -> String {
        var text = html
        for tag in ["script", "style", "noscript", "svg", "header", "footer", "nav"] {
            text = text.replacingOccurrences(of: "<\(tag)[^>]*>[\\s\\S]*?</\(tag)>", with: " ", options: [.regularExpression, .caseInsensitive])
        }
        text = text.replacingOccurrences(of: "<(br|/p|/li|/h[1-6]|/div|/tr)[^>]*>", with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let entities = ["&nbsp;": " ", "&amp;": "&", "&#8377;": "\u{20B9}", "&rsquo;": "'", "&lsquo;": "'", "&quot;": "\"", "&#39;": "'", "&lt;": "<", "&gt;": ">", "&ndash;": "-", "&mdash;": "-"]
        for (entity, value) in entities { text = text.replacingOccurrences(of: entity, with: value) }
        text = text.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        return text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Lines that mention a benefit keyword (plus the next line when it holds a number), up to `budget` characters.
    static func benefitFocused(_ text: String, budget: Int = 9_000) -> String {
        let lines = text.split(separator: "\n").map(String.init)
        var keep = IndexSet()
        for (i, line) in lines.enumerated() where line.count >= 12 {
            let lower = line.lowercased()
            if keywords.contains(where: lower.contains) {
                keep.insert(i)
                if i + 1 < lines.count, lines[i + 1].contains(where: \.isNumber) { keep.insert(i + 1) }
            }
        }
        var out = ""
        var seen = Set<String>()
        for i in keep where seen.insert(lines[i]).inserted {
            if out.count + lines[i].count + 1 > budget { break }
            out += lines[i] + "\n"
        }
        return out
    }
}
