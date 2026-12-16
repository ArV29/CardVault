import Foundation

/// The headline numbers from one card statement, read from the statement PDF in your Gmail.
/// Stored on the card itself (not secret), so the wallet and Pay tab can show what you owe.
struct StatementSummary: Codable, Sendable, Hashable {
    var totalDue: Double
    var minimumDue: Double?
    var dueDate: Date?
    var statementDate: Date?
    /// "gmail:<message id>" of the email it came from.
    var sourceID: String?
    var importedAt = Date.now

    /// When the statement was made, or failing that when it arrived.
    var asOf: Date { statementDate ?? importedAt }
}

extension Card {
    /// What's still owed on the latest statement, after any payment you confirmed since it was made.
    /// nil when no statement has been imported for this card.
    /// Your billing due day, or the one from the latest statement.
    var effectiveDueDay: Int? {
        dueDay ?? statement?.dueDate.map { Self.indianCalendar.component(.day, from: $0) }
    }

    /// Statement dates are read as Indian dates, so take the day in IST.
    private static let indianCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }()

    var amountDue: Double? {
        guard let statement else { return nil }
        guard statement.totalDue > 0 else { return 0 }
        if let paidAt = lastPaidAt, paidAt >= statement.asOf {
            guard let paid = lastPaidAmount else { return 0 }
            return max(0, statement.totalDue - paid)
        }
        return statement.totalDue
    }
}
