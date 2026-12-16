import Foundation
import Testing
@testable import CardVault

struct PageTextTests {
    @Test func stripsScriptsAndTags() {
        let html = """
        <html><head><style>.a{color:red}</style><script>var x = "reward";</script></head>
        <body><nav>Menu</nav><h2>Key benefits</h2><ul><li>Earn 5% cashback on Amazon&nbsp;with Prime</li>
        <li>Complimentary 4 domestic lounge visits per year</li></ul><footer>Fees apply</footer></body></html>
        """
        let text = PageText.plainText(fromHTML: html)
        #expect(!text.contains("var x"))
        #expect(!text.contains("color:red"))
        #expect(text.contains("Earn 5% cashback on Amazon with Prime"))
        #expect(!text.contains("Menu"))
    }

    @Test func keepsOnlyBenefitLines() {
        let text = "Apply now\nEarn 10 reward points per Rs. 100 spent\nAbout us page link\nAnnual fee of Rs. 499 waived on spends above Rs. 1 lakh\nCookie settings"
        let focused = PageText.benefitFocused(text)
        #expect(focused.contains("reward points"))
        #expect(focused.contains("Annual fee"))
        #expect(!focused.contains("Cookie settings"))
    }

    @Test func respectsTheBudget() {
        let text = (0..<2000).map { "Earn reward points line number \($0)" }.joined(separator: "\n")
        #expect(PageText.benefitFocused(text, budget: 500).count <= 500)
    }
}

struct BenefitKindTests {
    @Test func mapsLooseWords() {
        #expect(Benefit.Kind(loose: "Lounge") == .lounge)
        #expect(Benefit.Kind(loose: "reward points") == .rewards)
        #expect(Benefit.Kind(loose: "annual fee waiver") == .fees)
        #expect(Benefit.Kind(loose: "something new") == .other)
    }
}

@MainActor
struct BenefitStoreTests {
    @Test func savesPerCardAndReloads() {
        let url = FileManager.default.temporaryDirectory.appending(path: "cardvault-tests/\(UUID().uuidString)/benefits.json")
        let store = BenefitStore(fileURL: url)
        let a = UUID(), b = UUID()
        store.save([Benefit(cardID: a, kind: .lounge, title: "4 lounge visits", detail: ""),
                    Benefit(cardID: b, kind: .cashback, title: "5% on Amazon", detail: "")])
        #expect(store.benefits(for: a).map(\.title) == ["4 lounge visits"])
        #expect(BenefitStore(fileURL: url).benefits.count == 2)
    }
}
