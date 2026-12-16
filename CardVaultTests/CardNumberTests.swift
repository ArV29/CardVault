import Foundation
import Testing
@testable import CardVault

struct CardNumberTests {
    @Test func validLuhnPasses() {
        #expect(CardNumber.isValidLuhn("4111 1111 1111 1111"))
        #expect(CardNumber.isValidLuhn("378282246310005"))
    }

    @Test func invalidLuhnFails() {
        #expect(!CardNumber.isValidLuhn("4111 1111 1111 1112"))
        #expect(!CardNumber.isValidLuhn("1234"))
    }

    @Test func detectsNetworks() {
        #expect(CardNumber.network(for: "4111111111111111") == .visa)
        #expect(CardNumber.network(for: "378282246310005") == .amex)
        #expect(CardNumber.network(for: "5555555555554444") == .mastercard)
        #expect(CardNumber.network(for: "6521000000000000") == .rupay)
    }

    @Test func formatsAmexAndOthers() {
        #expect(CardNumber.formatted("378282246310005", network: .amex) == "3782 822463 10005")
        #expect(CardNumber.formatted("4111111111111111", network: .visa) == "4111 1111 1111 1111")
    }
}

struct CatalogTests {
    @Test func bundledCatalogHasAllCards() throws {
        let catalog = try CatalogLoader.load()
        #expect(catalog.cards.count == 11)
        #expect(Set(catalog.cards.map(\.key)).count == 11)
        #expect(catalog.cards.allSatisfy { $0.productURL.scheme == "https" })
    }
}
