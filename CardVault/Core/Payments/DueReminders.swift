import Foundation
import UserNotifications

/// Local notifications 5 days and 1 day before each card's due date, at 9 AM.
/// Rescheduled whenever cards change or the app opens; nothing is sent to a server.
enum DueReminders {
    static let offsets = [5, 1]
    private static let prefix = "due."

    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "reminders.enabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "reminders.enabled") }
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// What gets scheduled; pure so it can be tested.
    struct Plan: Equatable {
        let id: String
        let title: String
        let body: String
        let fireDate: Date
    }

    static func plans(for cards: [Card], now: Date, calendar: Calendar = .current) -> [Plan] {
        var plans: [Plan] = []
        for card in cards {
            guard let dueDay = card.effectiveDueDay,
                  !DueDates.isPaid(lastPaidAt: card.lastPaidAt, dueDay: dueDay, now: now, calendar: calendar) else { continue }
            let due = DueDates.next(dueDay: dueDay, from: now, calendar: calendar)
            for days in offsets {
                guard let day = calendar.date(byAdding: .day, value: -days, to: due),
                      let fire = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day),
                      fire > now else { continue }
                plans.append(Plan(
                    id: "\(prefix)\(card.id.uuidString).\(days)",
                    title: days == 1 ? "\(card.displayName) is due tomorrow" : "\(card.displayName) is due in \(days) days",
                    body: "Due \(due.formatted(.dateTime.day().month())). Open CardVault to pay.",
                    fireDate: fire
                ))
            }
        }
        return plans
    }

    static func reschedule(for cards: [Card]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard isEnabled else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        for plan in plans(for: cards, now: .now) {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: plan.fireDate)
            let request = UNNotificationRequest(
                identifier: plan.id,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            )
            try? await center.add(request)
        }
    }
}
