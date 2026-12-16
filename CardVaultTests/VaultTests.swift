import CryptoKit
import Foundation
import Testing
@testable import CardVault

struct CryptoServiceTests {
    let crypto = CryptoService(key: SymmetricKey(size: .bits256))

    @Test func roundTripsText() throws {
        let box = try crypto.seal("4111 1111 1111 1111")
        #expect(try crypto.openString(box) == "4111 1111 1111 1111")
    }

    @Test func sealsDifferentlyEachTime() throws {
        #expect(try crypto.seal("123") != crypto.seal("123"))
    }

    @Test func wrongKeyCannotOpen() throws {
        let box = try crypto.seal("secret")
        let other = CryptoService(key: SymmetricKey(size: .bits256))
        #expect(throws: (any Error).self) { try other.open(box) }
    }

    @Test func tamperedBoxIsRejected() throws {
        var box = try crypto.seal("secret")
        box[box.count - 1] ^= 0xFF
        #expect(throws: (any Error).self) { try crypto.open(box) }
    }
}

@MainActor
struct CardStoreTests {
    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "cardvault-tests/\(UUID().uuidString)/cards.json")
    }

    private func sampleCard() -> Card {
        Card(issuer: "SBI", variant: "Cashback", network: .visa,
             design: DesignPresets.all[0].design, sealedSecrets: Data())
    }

    @Test func savesEncryptedAndReloads() throws {
        let url = tempURL()
        let crypto = CryptoService(key: SymmetricKey(size: .bits256))
        let secrets = CardSecrets(number: "4111111111111111", cvv: "123", pin: "9876", holderName: "ARV",
                                  extras: [SecretField(label: "IPIN", value: "5555")])

        let store = CardStore(fileURL: url, crypto: crypto)
        try store.save(sampleCard(), secrets: secrets)
        #expect(store.cards.count == 1)
        #expect(store.cards[0].last4 == "1111")

        let raw = try String(contentsOf: url, encoding: .utf8)
        #expect(!raw.contains("4111111111111111"))
        #expect(!raw.contains("9876"))

        let reloaded = CardStore(fileURL: url, crypto: crypto)
        #expect(reloaded.cards.count == 1)
        #expect(reloaded.secrets(for: reloaded.cards[0]) == secrets)
    }

    @Test func editsAndDeletes() throws {
        let store = CardStore(fileURL: tempURL(), crypto: CryptoService(key: SymmetricKey(size: .bits256)))
        var card = sampleCard()
        try store.save(card, secrets: CardSecrets(number: "4111111111111111"))
        card.nickname = "Groceries"
        try store.save(card, secrets: CardSecrets(number: "5555555555554444"))
        #expect(store.cards.count == 1)
        #expect(store.cards[0].displayName == "Groceries")
        #expect(store.cards[0].last4 == "4444")
        try store.delete(card.id)
        #expect(store.cards.isEmpty)
    }
}
