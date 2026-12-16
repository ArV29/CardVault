import Foundation
import FoundationModels

/// What the on-device model returns for one benefit.
@Generable
struct BenefitDraft: Equatable {
    @Guide(description: "One of: rewards, cashback, lounge, travel, fuel, fees, milestone, insurance, dining, other")
    var kind: String
    @Guide(description: "Short title, at most 8 words, e.g. '4 domestic lounge visits a year'")
    var title: String
    @Guide(description: "One sentence with the exact numbers, limits and conditions from the page")
    var detail: String
}

@Generable
struct BenefitDraftList {
    @Guide(description: "Every distinct card benefit stated on the page, at most 12, no duplicates")
    var benefits: [BenefitDraft]
}

/// Downloads the product page and asks Apple's on-device model (Foundation Models) for the benefits.
/// Runs entirely on the iPhone; you review every suggestion before it's saved.
enum BenefitExtractor {
    enum Failure: LocalizedError {
        case modelUnavailable(String)
        case pageUnreadable
        case nothingFound

        var errorDescription: String? {
            switch self {
            case .modelUnavailable(let why): "Apple Intelligence isn't available: \(why). Add benefits by hand instead."
            case .pageUnreadable: "Couldn't read benefit text on that page. Banks sometimes load it with scripts; try another page or add by hand."
            case .nothingFound: "No benefits were found on that page."
            }
        }
    }

    static var availability: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(let reason): String(describing: reason)
        }
    }

    static func fetchText(from url: URL) async throws -> String {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let focused = PageText.benefitFocused(PageText.plainText(fromHTML: html))
        guard focused.count > 200 else { throw Failure.pageUnreadable }
        return focused
    }

    static func extract(cardName: String, from url: URL) async throws -> [BenefitDraft] {
        if let why = availability { throw Failure.modelUnavailable(why) }
        let text = try await fetchText(from: url)
        let session = LanguageModelSession(instructions: """
            You read Indian credit card product pages and list the card's benefits.
            Only use facts written in the page text. Keep amounts, percentages, limits and conditions exactly as written.
            Ignore eligibility, application steps, legal text and other cards.
            """)
        let response = try await session.respond(
            to: "Card: \(cardName)\n\nPage text:\n\(text)",
            generating: BenefitDraftList.self
        )
        let drafts = response.content.benefits.filter { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !drafts.isEmpty else { throw Failure.nothingFound }
        return drafts
    }
}
