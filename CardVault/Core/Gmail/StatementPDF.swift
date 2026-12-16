import Foundation
import PDFKit

/// Opens a statement PDF (trying the card's statement password if it's locked) and returns its text.
enum StatementPDF {
    enum Outcome: Equatable {
        case text(String)
        /// The PDF is password protected and none of the passwords opened it.
        case locked
        case unreadable
    }

    static func read(_ data: Data, passwords: [String]) -> Outcome {
        guard let document = PDFDocument(data: data) else { return .unreadable }
        if document.isLocked {
            let opened = passwords.contains { !$0.isEmpty && document.unlock(withPassword: $0) }
            guard opened else { return .locked }
        }
        guard let text = document.string, !text.isEmpty else { return .unreadable }
        return .text(text)
    }
}
