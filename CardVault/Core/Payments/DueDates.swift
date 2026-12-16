import Foundation

/// Due-date maths for cards that have a due day of the month.
enum DueDates {
    /// The next due date on or after `now` (start of day). Day 31 in a 30-day month becomes the 30th.
    static func next(dueDay: Int, from now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        var month = calendar.dateComponents([.year, .month], from: today)
        for _ in 0..<2 {
            if let candidate = date(day: dueDay, in: month, calendar: calendar), candidate >= today {
                return candidate
            }
            month = calendar.dateComponents([.year, .month], from: calendar.date(byAdding: .month, value: 1, to: calendar.date(from: month)!)!)
        }
        return today
    }

    /// The due date just before `next(dueDay:)`, i.e. last cycle's.
    static func previous(dueDay: Int, from now: Date, calendar: Calendar = .current) -> Date {
        let upcoming = next(dueDay: dueDay, from: now, calendar: calendar)
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: upcoming)!
        return date(day: dueDay, in: calendar.dateComponents([.year, .month], from: lastMonth), calendar: calendar) ?? lastMonth
    }

    static func daysLeft(until due: Date, from now: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: due).day ?? 0
    }

    /// Paid this cycle: a payment was marked after the previous due date.
    static func isPaid(lastPaidAt: Date?, dueDay: Int, now: Date, calendar: Calendar = .current) -> Bool {
        guard let lastPaidAt else { return false }
        return lastPaidAt > previous(dueDay: dueDay, from: now, calendar: calendar)
    }

    private static func date(day: Int, in month: DateComponents, calendar: Calendar) -> Date? {
        guard let first = calendar.date(from: month),
              let range = calendar.range(of: .day, in: .month, for: first) else { return nil }
        var components = month
        components.day = min(day, range.upperBound - 1)
        return calendar.date(from: components)
    }
}
