import Foundation

/// Bill-payment UPI IDs that some issuers derive from your card number or registered mobile.
/// Formats were checked against each bank's own page (Dec 2026); "community" ones come from
/// github.com/RedeemApp/cc-billpay-upi-id and are not confirmed by the bank. Always shown for review.
struct UPITemplate: Sendable {
    enum Source: Sendable, Equatable {
        case official(String)
        case community(String)
    }

    let issuerPrefixes: [String]
    let format: String
    let needsMobile: Bool
    let source: Source
    private let make: @Sendable (_ digits: String, _ mobile: String) -> String?

    init(_ prefixes: [String], format: String, needsMobile: Bool, source: Source,
         make: @escaping @Sendable (_ digits: String, _ mobile: String) -> String?) {
        issuerPrefixes = prefixes
        self.format = format
        self.needsMobile = needsMobile
        self.source = source
        self.make = make
    }

    func build(cardNumber: String, mobile: String) -> String? {
        let digits = CardNumber.digits(cardNumber)
        var phone = CardNumber.digits(mobile)
        if phone.count == 12, phone.hasPrefix("91") { phone.removeFirst(2) }
        if needsMobile && phone.count != 10 { return nil }
        return make(digits, phone)
    }
}

enum UPITemplates {
    static let all: [UPITemplate] = [
        UPITemplate(["icici"], format: "ccpay.<mobile><last 4>@icici", needsMobile: true,
                    source: .official("https://www.icici.bank.in/personal-banking/blogs/card/credit-card/credit-card-payment-procedure")) { d, m in
            d.count >= 12 ? "ccpay.\(m)\(d.suffix(4))@icici" : nil
        },
        UPITemplate(["au "], format: "AUCC.<mobile><last 4>@AUBANK", needsMobile: true,
                    source: .official("https://www.au.bank.in/commercial-credit-cards-bill-payment")) { d, m in
            d.count >= 12 ? "AUCC.\(m)\(d.suffix(4))@AUBANK" : nil
        },
        UPITemplate(["idfc"], format: "<16-digit card number>.cc@idfcbank", needsMobile: false,
                    source: .official("https://www.idfcfirst.bank.in/finfirst-blogs/credit-card/ways-to-make-credit-card-bill-payment")) { d, _ in
            d.count == 16 ? "\(d).cc@idfcbank" : nil
        },
        UPITemplate(["american express", "amex"], format: "AEBC<15-digit card number>@SC", needsMobile: false,
                    source: .official("https://www.americanexpress.com/in/customer-service/payments-statements-and-balance/making-a-payment.html")) { d, _ in
            d.count == 15 ? "AEBC\(d)@SC" : nil
        },
        UPITemplate(["axis"], format: "CC.91<mobile><last 4>@axisbank", needsMobile: true,
                    source: .community("https://github.com/RedeemApp/cc-billpay-upi-id")) { d, m in
            d.count >= 12 ? "CC.91\(m)\(d.suffix(4))@axisbank" : nil
        },
    ]

    static func template(forIssuer issuer: String) -> UPITemplate? {
        let name = issuer.lowercased() + " "
        return all.first { t in t.issuerPrefixes.contains { name.hasPrefix($0) } }
    }

    static func suggest(issuer: String, cardNumber: String, mobile: String) -> String? {
        template(forIssuer: issuer)?.build(cardNumber: cardNumber, mobile: mobile)
    }
}
