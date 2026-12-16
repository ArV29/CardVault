import Testing
@testable import CardVault

struct CardTextParserTests {
    @Test func readsATypicalCardFront() {
        let scan = CardTextParser.parse([
            "HDFC BANK", "Regalia Gold", "4111 1111 1111 1111", "VALID FROM 03/24", "VALID THRU 03/29", "ARYAN R VAIDYA", "VISA",
        ])
        #expect(scan.number == "4111111111111111")
        #expect(scan.expiryMonth == 3)
        #expect(scan.expiryYear == 2029)
        #expect(scan.holderName == "ARYAN R VAIDYA")
    }

    @Test func joinsANumberSplitAcrossLines() {
        #expect(CardTextParser.number(in: ["4111 1111", "1111 1111"]) == "4111111111111111")
    }

    @Test func readsAmexFifteenDigits() {
        #expect(CardTextParser.number(in: ["3782 822463 10005"]) == "378282246310005")
    }

    @Test func ignoresNumbersThatFailLuhn() {
        #expect(CardTextParser.number(in: ["1800 1234 5678 9012", "Customer care 1800 180 1234"]) == nil)
    }

    @Test func fixesLetterOForZero() {
        #expect(CardTextParser.number(in: ["4111 1111 1111 1111".replacingOccurrences(of: "0", with: "O")]) == "4111111111111111")
    }

    @Test func readsFourDigitYears() {
        let e = CardTextParser.expiry(in: ["EXP 11/2031"])
        #expect(e?.month == 11)
        #expect(e?.year == 2031)
    }

    @Test func skipsBankWordingForName() {
        #expect(CardTextParser.name(in: ["PLATINUM TRAVEL", "MEMBER SINCE 19", "PRIYA SHARMA"]) == "PRIYA SHARMA")
    }
}
