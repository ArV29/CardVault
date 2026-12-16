import CoreGraphics
import Vision

/// Reads text from a card photo with Apple's on-device Vision OCR.
enum CardScanner {
    static func scan(_ image: CGImage) async throws -> ScannedCard {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        let observations = try await request.perform(on: image)
        let lines = observations.compactMap { $0.topCandidates(1).first?.string }
        return CardTextParser.parse(lines)
    }
}
