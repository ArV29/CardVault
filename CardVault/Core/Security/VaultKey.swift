import CryptoKit
import Foundation
import Security

/// Your data key, wrapped with your vault passphrase so a new iPhone can restore it.
/// Only this wrapped form is ever uploaded; the passphrase never leaves the phone.
struct WrappedVaultKey: Codable, Sendable, Equatable {
    var salt: Data
    var rounds: Int
    var wrappedKey: Data
    /// First 8 bytes of SHA-256 of the data key, hex. Lets a device tell whether it already has the right key.
    var keyID: String
}

enum VaultKey {
    static let rounds = 600_000
    static let minimumPassphraseLength = 8

    enum Failure: Error {
        case wrongPassphrase
    }

    static func keyID(of keyData: Data) -> String {
        SHA256.hash(data: keyData).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    static func wrap(_ keyData: Data, passphrase: String, rounds: Int = rounds) throws -> WrappedVaultKey {
        var salt = Data(count: 16)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        precondition(status == errSecSuccess, "No secure randomness")
        let kek = SymmetricKey(data: PINHasher.derive(pin: passphrase, salt: salt, rounds: rounds))
        guard let box = try AES.GCM.seal(keyData, using: kek).combined else { throw CryptoService.Failure.badBox }
        return WrappedVaultKey(salt: salt, rounds: rounds, wrappedKey: box, keyID: keyID(of: keyData))
    }

    static func unwrap(_ wrapped: WrappedVaultKey, passphrase: String) throws -> Data {
        let kek = SymmetricKey(data: PINHasher.derive(pin: passphrase, salt: wrapped.salt, rounds: wrapped.rounds))
        do {
            return try AES.GCM.open(AES.GCM.SealedBox(combined: wrapped.wrappedKey), using: kek)
        } catch {
            throw Failure.wrongPassphrase
        }
    }
}
