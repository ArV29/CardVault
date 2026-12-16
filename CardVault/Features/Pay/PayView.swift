import SwiftUI

/// Pay tab: every card with a due day, soonest first, with paid / due-soon status.
struct PayView: View {
    @Environment(CardStore.self) private var store
    @State private var paying: Card?

    private struct Row: Identifiable {
        let card: Card
        let due: Date
        let daysLeft: Int
        let paid: Bool
        var id: Card.ID { card.id }
    }

    private var rows: [Row] {
        let now = Date.now
        return store.cards.compactMap { card -> Row? in
            guard let dueDay = card.effectiveDueDay else { return nil }
            let due = DueDates.next(dueDay: dueDay, from: now)
            return Row(card: card, due: due,
                       daysLeft: DueDates.daysLeft(until: due, from: now),
                       paid: DueDates.isPaid(lastPaidAt: card.lastPaidAt, dueDay: dueDay, now: now))
        }
        .sorted { ($0.paid ? 1 : 0, $0.daysLeft) < ($1.paid ? 1 : 0, $1.daysLeft) }
    }

    private var unscheduled: [Card] { store.cards.filter { $0.effectiveDueDay == nil } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(title: "Pay", subtitle: "Bills due across your cards")

                    if rows.isEmpty {
                        ComingSoonPanel(
                            symbol: "calendar.badge.clock",
                            title: "Set a due day on your cards",
                            detail: "Edit a card and choose its due day under Billing. It shows up here, sorted by what's due first, with reminders 5 days and 1 day before.",
                            phase: 9
                        )
                    } else {
                        GlassPanel(padding: 6) {
                            VStack(spacing: 0) {
                                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                                    if index > 0 { Divider().overlay(Theme.separator) }
                                    Button { paying = row.card } label: { rowView(row) }
                                        .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    if !unscheduled.isEmpty && !rows.isEmpty {
                        Text("No due day yet: \(unscheduled.map(\.displayName).joined(separator: ", ")). Add one in Edit card \u{2192} Billing.")
                            .font(.caption)
                            .foregroundStyle(Theme.ink3)
                    }
                }
                .padding(Theme.screenPadding)
            }
            .background { AmbientBackground() }
            .sheet(item: $paying) { card in
                PaySheet(cardID: card.id)
            }
            .task(id: rows.count) {
                if !rows.isEmpty && DueReminders.isEnabled {
                    _ = await DueReminders.requestPermission()
                    await DueReminders.reschedule(for: store.cards)
                }
            }
        }
    }

    private func rowView(_ row: Row) -> some View {
        HStack(spacing: 12) {
            CardArtView(card: row.card)
                .frame(width: 64)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.card.displayName)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Group {
                    if let due = row.card.amountDue, due > 0 {
                        Text("\(inr(due)) · due \(row.due.formatted(.dateTime.day().month(.abbreviated)))")
                    } else {
                        Text("Due \(row.due.formatted(.dateTime.day().month(.abbreviated)))")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Theme.ink2)
            }
            Spacer()
            status(row)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.ink3)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens payment options")
    }

    @ViewBuilder
    private func status(_ row: Row) -> some View {
        let (text, color): (String, Color) = row.paid ? ("Paid", Theme.positive)
            : row.daysLeft == 0 ? ("Due today", Theme.due)
            : row.daysLeft <= 5 ? ("\(row.daysLeft)d left", Theme.warning)
            : ("\(row.daysLeft) days", Theme.ink2)
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.14), in: .capsule)
    }
}
