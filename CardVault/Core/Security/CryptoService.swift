import CryptoKit
import Foundation

/// Seals and opens secret card fields with AES-256-GCM.
/// The 256-bit data key is created once and kept in this iPhone's Keychain (device only).
/// Phase 3 wraps the same key with your vault passphrase so another device can restore it.
struct CryptoService: Sendable {
    enum Failure: Error {
        case badBox
        case notUTF8
    }

    private let key: SymmetricKey

    init(key: SymmetricKey) {
        self.key = key
    }

    private static let account = "vault.dataKey"

    /// The app's data key from the Keychain, created on first use.
    static func live() throws -> CryptoService {
        if let data = try Keychain.read(account) {
            return CryptoService(key: SymmetricKey(data: data))
        }
        let key = SymmetricKey(size: .bits256)
        try Keychain.write(key.withUnsafeBytes { Data($0) }, for: account)
        return CryptoService(key: key)
    }

    /// Replaces this iPhone's data key, e.g. with the one restored from your vault passphrase.
    static func install(keyData: Data) throws -> CryptoService {
        try Keychain.write(keyData, for: account)
        return CryptoService(key: SymmetricKey(data: keyData))
    }

    /// Forgets the data key (on sign-out). A new one is made on next use.
    static func forgetKey() {
        Keychain.delete(account)
    }

    var keyData: Data { key.withUnsafeBytes { Data($0) } }
    var keyID: String { VaultKey.keyID(of: keyData) }

    func seal(_ data: Data) throws -> Data {
        guard let combined = try AES.GCM.seal(data, using: key).combined else { throw Failure.badBox }
        return combined
    }

    func open(_ box: Data) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: box), using: key)
    }

    func seal(_ text: String) throws -> Data {
        try seal(Data(text.utf8))
    }

    func openString(_ box: Data) throws -> String {
        guard let text = String(data: try open(box), encoding: .utf8) else { throw Failure.notUTF8 }
        return text
    }

    func seal<T: Encodable>(json value: T) throws -> Data {
        try seal(JSONEncoder().encode(value))
    }

    func open<T: Decodable>(json box: Data, as type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: open(box))
    }
}
