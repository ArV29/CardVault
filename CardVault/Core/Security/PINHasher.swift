import CommonCrypto
import Foundation
import Security

/// The app PIN is never stored. Only a salted PBKDF2-HMAC-SHA256 hash of it is kept in the Keychain.
struct PINRecord: Codable, Sendable, Equatable {
    let salt: Data
    let hash: Data
    let rounds: Int
}

enum PINHasher {
    static let defaultRounds = 210_000
    static let pinLength = 6

    static func makeRecord(pin: String, rounds: Int = defaultRounds) -> PINRecord {
        var salt = Data(count: 16)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        precondition(status == errSecSuccess, "No secure randomness")
        return PINRecord(salt: salt, hash: derive(pin: pin, salt: salt, rounds: rounds), rounds: rounds)
    }

    static func verify(pin: String, against record: PINRecord) -> Bool {
        let candidate = derive(pin: pin, salt: record.salt, rounds: record.rounds)
        guard candidate.count == record.hash.count else { return false }
        // Constant-time compare.
        return zip(candidate, record.hash).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    static func derive(pin: String, salt: Data, rounds: Int) -> Data {
        let password = Array(pin.utf8).map { Int8(bitPattern: $0) }
        var output = Data(count: 32)
        let status = output.withUnsafeMutableBytes { out in
            salt.withUnsafeBytes { saltBytes in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    password, password.count,
                    saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(rounds),
                    out.bindMemory(to: UInt8.self).baseAddress, 32
                )
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return output
    }

    static func isWellFormed(_ pin: String) -> Bool {
        pin.count == pinLength && pin.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
