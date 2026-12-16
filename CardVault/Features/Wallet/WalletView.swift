import SwiftUI

/// Home tab: the due summary, the 3D stack of your cards, and the focused card's panel.
struct WalletView: View {
    @Environment(CardStore.self) private var store
    @State private var showSettings = false
    @State private var showAdd = false
    @State private var path = NavigationPath()
    @Namespace private var zoom

    private var withStatements: [Card] { store.cards.filter { $0.statement != nil } }
    private var totalDue: Double { withStatements.compactMap(\.amountDue).reduce(0, +) }
    private var nextDue: (card: Card, date: Date)? {
        withStatements
            .compactMap { card -> (card: Card, date: Date)? in
                guard let date = card.statement?.dueDate else { return nil }
                return (card: card, date: date)
            }
            .filter { ($0.card.amountDue ?? 0) > 0 && $0.date >= Calendar.current.startOfDay(for: .now) }
            .min { $0.date < $1.date }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(title: "Wallet", subtitle: store.cards.isEmpty ? "No cards yet" : "\(store.cards.count) card\(store.cards.count == 1 ? "" : "s")")

                    GlassPanel {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Total due")
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink2)
                            Text(inr(totalDue))
                                .font(.amount(44))
                                .foregroundStyle(Theme.ink)
                                .contentTransition(.numericText(value: totalDue))
                                .animation(.snappy, value: totalDue)
                            Group {
                                if withStatements.isEmpty {
                                    Text("Bills appear here once statements come in from Gmail (Settings, Gmail).")
                                } else if let next = nextDue {
                                    Text("Next: \(next.card.displayName), \(next.date.formatted(.dateTime.day().month(.abbreviated))) · from \(withStatements.count) statement\(withStatements.count == 1 ? "" : "s")")
                                } else {
                                    Text("All paid · from \(withStatements.count) statement\(withStatements.count == 1 ? "" : "s")")
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(Theme.ink3)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("totalDue")
                    }

                    if store.cards.isEmpty {
                        EmptyWallet { showAdd = true }
                    } else {
                        HStack {
                            Text("My cards")
                                .font(.sectionTitle)
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            NavigationLink(value: WalletRoute.allCards) {
                                Label("View all \(store.cards.count)", systemImage: "creditcard")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(.regular.interactive(), in: .capsule)
                        }
                        .padding(.top, 4)

                        CardStackView(cards: store.cards, zoom: zoom) { card in
                            path.append(card.id)
                        }
                    }

                    if let error = store.lastError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(Theme.due)
                    }
                }
                .padding(Theme.screenPadding)
                .padding(.bottom, 40)
            }
            .background { AmbientBackground() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add card", systemImage: "plus") { showAdd = true }
                }
            }
            .navigationDestination(for: Card.ID.self) { id in
                CardDetailView(cardID: id)
                    .navigationTransition(.zoom(sourceID: id, in: zoom))
            }
            .navigationDestination(for: WalletRoute.self) { route in
                switch route {
                case .allCards: AllCardsView()
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showAdd) {
                CardFormView(editing: nil)
            }
        }
    }
}

enum WalletRoute: Hashable {
    case allCards
}

private struct EmptyWallet: View {
    let add: () -> Void

    var body: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "creditcard.and.123")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text("Add your first card")
                    .font(.sectionTitle)
                    .foregroundStyle(Theme.ink)
                Text("Pick one of your cards, then type its number, expiry, CVV and PIN. Everything is encrypted on this iPhone.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
                Button(action: add) {
                    Label("Add card", systemImage: "plus")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
            }
        }
    }
}

/// Every card in a list: tap to open, drag to reorder, swipe to delete.
struct AllCardsView: View {
    @Environment(CardStore.self) private var store
    @State private var pendingDelete: Card?

    var body: some View {
        List {
            ForEach(store.cards) { card in
                NavigationLink(value: card.id) {
                    HStack(spacing: 14) {
                        CardArtView(card: card)
                            .frame(width: 92)
                            .allowsHitTesting(false)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(card.displayName)
                                .font(.headline)
                            Text(card.last4.isEmpty ? card.network.rawValue.capitalized : "\u{2022}\u{2022}\u{2022}\u{2022} \(card.last4)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(Theme.ink2)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = card }
                }
            }
            .onMove { from, to in try? store.move(from: from, to: to) }
        }
        .scrollContentBackground(.hidden)
        .background { AmbientBackground() }
        .navigationTitle("All cards")
        .toolbar { EditButton() }
        .confirmationDialog(
            "Delete \(pendingDelete?.displayName ?? "card")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete card", role: .destructive) {
                if let pendingDelete { try? store.delete(pendingDelete.id) }
                pendingDelete = nil
            }
        } message: {
            Text("Its number, CVV, PIN and extra fields are removed from this iPhone.")
        }
    }
}
