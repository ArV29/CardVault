import Foundation
import Testing
@testable import CardVault

struct UPITemplateTests {
    @Test func iciciUsesMobileAndLastFour() {
        #expect(UPITemplates.suggest(issuer: "ICICI", cardNumber: "4111 1111 1111 1234", mobile: "+91 99999 99999") == "ccpay.99999999991234@icici")
    }

    @Test func auMatchesTheBanksExample() {
        #expect(UPITemplates.suggest(issuer: "AU", cardNumber: "4111111111114444", mobile: "9999999999") == "AUCC.99999999994444@AUBANK")
    }

    @Test func idfcNeedsSixteenDigits() {
        #expect(UPITemplates.suggest(issuer: "IDFC FIRST", cardNumber: "4111111111111111", mobile: "") == "4111111111111111.cc@idfcbank")
        #expect(UPITemplates.suggest(issuer: "IDFC FIRST", cardNumber: "41111111", mobile: "") == nil)
    }

    @Test func amexNeedsFifteenDigits() {
        #expect(UPITemplates.suggest(issuer: "American Express", cardNumber: "3782 822463 10005", mobile: "") == "AEBC378282246310005@SC")
    }

    @Test func axisIsMarkedCommunity() {
        #expect(UPITemplates.template(forIssuer: "Axis")?.source == .community("https://github.com/RedeemApp/cc-billpay-upi-id"))
    }

    @Test func unknownIssuersHaveNoTemplate() {
        #expect(UPITemplates.template(forIssuer: "HSBC") == nil)
        #expect(UPITemplates.template(forIssuer: "AUTUMN BANK") == nil)
    }

    @Test func mobileIsRequiredWhereNeeded() {
        #expect(UPITemplates.suggest(issuer: "ICICI", cardNumber: "4111111111111234", mobile: "12345") == nil)
    }
}

struct PaymentLinkTests {
    @Test func buildsAnNPCIIntent() throws {
        let url = try #require(PaymentLinks.upiURL(app: .any, vpa: "ccpay.99999999991234@icici", payeeName: "ICICI", amount: 1234.5, note: "Coral bill"))
        let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(parts.scheme == "upi")
        #expect(parts.host == "pay")
        let q = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(q["pa"] == "ccpay.99999999991234@icici")
        #expect(q["am"] == "1234.50")
        #expect(q["cu"] == "INR")
        #expect(q["tn"] == "Coral bill")
    }

    @Test func appSchemes() throws {
        #expect(PaymentLinks.upiURL(app: .gpay, vpa: "a@b", payeeName: "X", amount: nil, note: "n") == nil) // "a" too short
        let gpay = try #require(PaymentLinks.upiURL(app: .gpay, vpa: "ab@icici", payeeName: "X", amount: nil, note: "n"))
        #expect(gpay.absoluteString.hasPrefix("tez://upi/pay?"))
        #expect(!gpay.absoluteString.contains("am="))
    }

    @Test func validatesVPAs() {
        #expect(PaymentLinks.isValidVPA("AEBC378282246310005@SC"))
        #expect(!PaymentLinks.isValidVPA("no-at-sign"))
        #expect(!PaymentLinks.isValidVPA("x y@bank"))
    }

    @Test func knowsSBIBillDesk() {
        #expect(PaymentLinks.bankPage(forIssuer: "SBI")?.host == "www.billdesk.com")
        #expect(PaymentLinks.bankPage(forIssuer: "YES") == nil)
    }
}

struct DueDateTests {
    let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return c
    }()

    private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 10) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    @Test func nextDueIsThisMonthOrNext() {
        #expect(DueDates.next(dueDay: 20, from: day(2026, 12, 16), calendar: cal) == cal.startOfDay(for: day(2026, 12, 20)))
        #expect(DueDates.next(dueDay: 5, from: day(2026, 12, 16), calendar: cal) == cal.startOfDay(for: day(2027, 1, 5)))
        #expect(DueDates.next(dueDay: 16, from: day(2026, 12, 16), calendar: cal) == cal.startOfDay(for: day(2026, 12, 16)))
    }

    @Test func dayThirtyOneClampsToMonthEnd() {
        #expect(DueDates.next(dueDay: 31, from: day(2027, 2, 3), calendar: cal) == cal.startOfDay(for: day(2027, 2, 28)))
    }

    @Test func paidAfterPreviousDueCounts() {
        let now = day(2026, 12, 16)
        #expect(DueDates.isPaid(lastPaidAt: day(2026, 12, 10), dueDay: 20, now: now, calendar: cal))
        #expect(!DueDates.isPaid(lastPaidAt: day(2026, 11, 10), dueDay: 20, now: now, calendar: cal))
        #expect(!DueDates.isPaid(lastPaidAt: nil, dueDay: 20, now: now, calendar: cal))
    }

    @Test func remindersFireFiveAndOneDayBefore() {
        var card = Card(issuer: "SBI", variant: "Cashback", network: .visa, design: DesignPresets.all[0].design, sealedSecrets: Data())
        card.dueDay = 25
        let plans = DueReminders.plans(for: [card], now: day(2026, 12, 16), calendar: cal)
        #expect(plans.count == 2)
        #expect(plans.map { cal.component(.day, from: $0.fireDate) } == [20, 24])
        card.lastPaidAt = day(2026, 12, 15)
        #expect(DueReminders.plans(for: [card], now: day(2026, 12, 16), calendar: cal).isEmpty)
    }
}
