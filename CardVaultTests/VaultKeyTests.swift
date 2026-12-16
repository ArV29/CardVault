import CryptoKit
import Foundation
import Testing
@testable import CardVault

struct VaultKeyTests {
    let keyData = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }

    @Test func unwrapsWithTheRightPassphrase() throws {
        let wrapped = try VaultKey.wrap(keyData, passphrase: "correct horse", rounds: 1_000)
        #expect(try VaultKey.unwrap(wrapped, passphrase: "correct horse") == keyData)
        #expect(wrapped.keyID == VaultKey.keyID(of: keyData))
        #expect(wrapped.wrappedKey != keyData)
    }

    @Test func rejectsAWrongPassphrase() throws {
        let wrapped = try VaultKey.wrap(keyData, passphrase: "correct horse", rounds: 1_000)
        #expect(throws: VaultKey.Failure.self) { try VaultKey.unwrap(wrapped, passphrase: "wrong horse") }
    }
}

@MainActor
struct RekeyTests {
    @Test func adoptingARestoredKeyReencryptsLocalCards() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "cardvault-tests/\(UUID().uuidString)/cards.json")
        let oldCrypto = CryptoService(key: SymmetricKey(size: .bits256))
        let newCrypto = CryptoService(key: SymmetricKey(size: .bits256))
        let store = CardStore(fileURL: url, crypto: oldCrypto)
        let secrets = CardSecrets(number: "4111111111111111", cvv: "321", pin: "1234")
        try store.save(Card(issuer: "AU", variant: "ixigo", network: .visa, design: DesignPresets.all[1].design, sealedSecrets: Data()), secrets: secrets)

        try store.adopt(newCrypto)

        #expect(store.secrets(for: store.cards[0]) == secrets)
        #expect(throws: (any Error).self) { try oldCrypto.open(store.cards[0].sealedSecrets) }
        let reloaded = CardStore(fileURL: url, crypto: newCrypto)
        #expect(reloaded.secrets(for: reloaded.cards[0]) == secrets)
    }

    @Test func remoteOrderIsRespected() throws {
        let store = CardStore(fileURL: FileManager.default.temporaryDirectory.appending(path: "cardvault-tests/\(UUID().uuidString)/cards.json"),
                              crypto: CryptoService(key: SymmetricKey(size: .bits256)))
        var a = Card(issuer: "A", variant: "1", network: .visa, design: DesignPresets.all[0].design, sealedSecrets: Data())
        var b = Card(issuer: "B", variant: "2", network: .visa, design: DesignPresets.all[0].design, sealedSecrets: Data())
        a.sortIndex = 2
        b.sortIndex = 1
        store.applyRemote([a, b])
        #expect(store.cards.map(\.issuer) == ["B", "A"])
    }
}
