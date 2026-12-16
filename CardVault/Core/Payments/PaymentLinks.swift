import Foundation

/// UPI apps the Pay sheet can hand off to.
enum UPIApp: String, CaseIterable, Identifiable, Sendable {
    case gpay, phonepe, paytm, any

    var id: String { rawValue }

    var name: String {
        switch self {
        case .gpay: "Google Pay"
        case .phonepe: "PhonePe"
        case .paytm: "Paytm"
        case .any: "Other UPI app"
        }
    }

    var symbol: String {
        switch self {
        case .gpay: "g.circle.fill"
        case .phonepe: "p.circle.fill"
        case .paytm: "indianrupeesign.circle.fill"
        case .any: "arrow.up.forward.app.fill"
        }
    }

    /// Scheme + path prefix for a payment intent (NPCI deep-link format after the "?").
    fileprivate var payBase: String {
        switch self {
        case .gpay: "tez://upi/pay"
        case .phonepe: "phonepe://pay"
        case .paytm: "paytmmp://pay"
        case .any: "upi://pay"
        }
    }

    /// Opens the app itself, for paying through its own credit card bill section (Bharat Connect).
    var homeURL: URL? {
        switch self {
        case .gpay: URL(string: "tez://")
        case .phonepe: URL(string: "phonepe://")
        case .paytm: URL(string: "paytmmp://")
        case .any: nil
        }
    }
}

/// Builds payment hand-off links. The app never fills your card number into a web page.
enum PaymentLinks {
    /// NPCI UPI intent: upi://pay?pa=<vpa>&pn=<name>&am=<amount>&cu=INR&tn=<note>
    static func upiURL(app: UPIApp, vpa: String, payeeName: String, amount: Double?, note: String) -> URL? {
        let vpa = vpa.trimmingCharacters(in: .whitespaces)
        guard isValidVPA(vpa), var components = URLComponents(string: app.payBase) else { return nil }
        var items = [
            URLQueryItem(name: "pa", value: vpa),
            URLQueryItem(name: "pn", value: payeeName),
        ]
        if let amount, amount > 0 {
            items.append(URLQueryItem(name: "am", value: format(amount)))
        }
        items.append(URLQueryItem(name: "cu", value: "INR"))
        items.append(URLQueryItem(name: "tn", value: note))
        components.queryItems = items
        // URLComponents leaves "@" unescaped, which every UPI app accepts.
        return components.url
    }

    static func isValidVPA(_ vpa: String) -> Bool {
        vpa.wholeMatch(of: /[A-Za-z0-9._\-]{2,256}@[A-Za-z][A-Za-z0-9.\-]{1,64}/) != nil
    }

    /// "1234.50" style, always two decimals, no grouping.
    static func format(_ amount: Double) -> String {
        String(format: "%.2f", (amount * 100).rounded() / 100)
    }

    /// Issuer quick-pay pages we know of. You can override the page per card.
    private static let bankPages: [(match: String, url: String)] = [
        ("sbi", "https://www.billdesk.com/pgidsk/pgijsp/sbicard/SBI_card.jsp"),
        ("icici", "https://www.icici.bank.in/online-services/clicktopay"),
        ("indusind", "https://www.billdesk.com/pgmerc/induscard/index1.htm"),
        ("hdfc", "https://www.hdfc.bank.in/credit-cards/services/credit-cards-bill-payment"),
    ]

    static func bankPage(forIssuer issuer: String) -> URL? {
        let name = issuer.lowercased()
        return bankPages.first { name.hasPrefix($0.match) }.flatMap { URL(string: $0.url) }
    }
}
