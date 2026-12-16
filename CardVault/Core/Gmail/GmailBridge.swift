import Foundation

/// The CardVault side of the Gmail bridge: a small Google Apps Script web app that runs in
/// your own Google account (see bridge/Code.gs). The app sends it a secret and an action, and it
/// returns card alerts and statement PDFs parsed from your Gmail. Nothing else is stored anywhere.
struct GmailBridgeConfig: Codable, Equatable, Sendable {
    var url: URL
    var secret: String

    private static let account = "gmail.bridge"

    /// Kept in the Keychain on this iPhone only, never synced.
    static func load() -> GmailBridgeConfig? {
        guard let data = try? Keychain.read(account) else { return nil }
        return try? JSONDecoder().decode(GmailBridgeConfig.self, from: data)
    }

    static func save(_ config: GmailBridgeConfig) throws {
        try Keychain.write(JSONEncoder().encode(config), for: account)
    }

    static func clear() { Keychain.delete(account) }

    /// Only Apps Script web app URLs are accepted, so the secret is never sent anywhere else.
    static func isValidURL(_ text: String) -> URL? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", url.host() == "script.google.com",
              url.path().hasPrefix("/macros/s/"), url.path().hasSuffix("/exec") else { return nil }
        return url
    }
}

/// One card alert email, already parsed by the bridge.
struct BridgeAlert: Decodable, Sendable, Equatable {
    var id: String
    var receivedAt: Double
    var date: Double?
    var amount: Double
    var last4: String?
    var merchant: String
    var bank: String?
    var credit: Bool

    var when: Date { Date(timeIntervalSince1970: date ?? receivedAt) }
    /// Spends positive, payments and refunds negative, as in the rest of the app.
    var signedAmount: Double { credit ? -abs(amount) : abs(amount) }
}

/// One statement email with its PDF attachments.
struct BridgeStatement: Decodable, Sendable {
    struct PDF: Decodable, Sendable {
        var name: String
        var base64: String
        var data: Data? { Data(base64Encoded: base64) }
    }

    var id: String
    var receivedAt: Double
    var bank: String?
    var last4: String?
    var subject: String?
    var pdfs: [PDF]
}

struct BridgeResponse: Decodable, Sendable {
    var ok: Bool
    var error: String?
    var email: String?
    var transactions: [BridgeAlert]?
    var statements: [BridgeStatement]?
    var cursor: Double?
}

struct GmailBridgeClient: Sendable {
    enum Failure: LocalizedError {
        case unauthorized
        case server(String)
        case notJSON

        var errorDescription: String? {
            switch self {
            case .unauthorized: "The bridge rejected the secret. Copy it again from the script's log."
            case .server(let message): "The bridge reported: \(message)"
            case .notJSON: "The bridge didn't answer with data. Check the web app is deployed with access \"Anyone\"."
            }
        }
    }

    var config: GmailBridgeConfig
    var session: URLSession = .shared

    func call(_ action: String, since: Double = 0) async throws -> BridgeResponse {
        var request = URLRequest(url: config.url, timeoutInterval: 120)
        request.httpMethod = "POST"
        // text/plain keeps Apps Script from rejecting the request; the body is JSON all the same.
        request.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["secret": config.secret, "action": action, "since": Int(since)]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        // Apps Script answers with a redirect to script.googleusercontent.com, which URLSession follows.
        let (data, _) = try await session.data(for: request)
        let response: BridgeResponse
        do {
            response = try JSONDecoder().decode(BridgeResponse.self, from: data)
        } catch {
            throw Failure.notJSON
        }
        guard response.ok else {
            throw response.error == "unauthorized" ? Failure.unauthorized : Failure.server(response.error ?? "unknown error")
        }
        return response
    }
}

/// Matches emails to your cards by the last four digits, using the bank name to break ties.
enum GmailMatcher {
    static func card(last4: String?, bank: String?, in cards: [Card]) -> Card.ID? {
        let byBank: (Card) -> Bool = { card in
            guard let bank = bank?.lowercased() else { return false }
            let issuer = card.issuer.lowercased()
            return issuer.contains(bank) || bank.contains(issuer)
                || (bank == "american express" && issuer.contains("amex"))
                || (bank == "bob" && (issuer.contains("baroda") || issuer.contains("onecard")))
        }
        if let last4, !last4.isEmpty {
            let hits = cards.filter { $0.last4 == last4 }
            if hits.count == 1 { return hits[0].id }
            if hits.count > 1 { return hits.first(where: byBank)?.id ?? hits[0].id }
            return nil
        }
        let bankHits = cards.filter(byBank)
        return bankHits.count == 1 ? bankHits[0].id : nil
    }
}
