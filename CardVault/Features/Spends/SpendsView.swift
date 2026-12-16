import Charts
import SwiftUI

/// Spend analyzer: per card or all cards, category donut, monthly bars, top merchants, recent transactions.
struct SpendsView: View {
    @Environment(CardStore.self) private var cards
    @Environment(TransactionStore.self) private var store
    @Environment(GmailSync.self) private var gmail

    enum Period: String, CaseIterable, Identifiable {
        case month = "This month", quarter = "3 months", half = "6 months", year = "12 months"
        var id: String { rawValue }
        var months: Int {
            switch self {
            case .month: 1
            case .quarter: 3
            case .half: 6
            case .year: 12
            }
        }
    }

    @State private var cardID: UUID?
    @State private var period: Period = .month
    @State private var selectedAngle: Double?
    @State private var showAdd = false
    @State private var showImport = false

    private var txns: [Transaction] { store.transactions(for: cardID) }

    private var range: ClosedRange<Date> {
        let cal = Calendar.current
        let thisMonth = cal.date(from: cal.dateComponents([.year, .month], from: .now))!
        let start = cal.date(byAdding: .month, value: -(period.months - 1), to: thisMonth)!
        return start...Date.now
    }

    private var slices: [SpendAnalyzer.Slice] { SpendAnalyzer.byCategory(txns, in: range) }
    private var total: Double { slices.reduce(0) { $0 + $1.total } }

    private var selectedSlice: SpendAnalyzer.Slice? {
        guard let selectedAngle else { return nil }
        var running = 0.0
        return slices.first { slice in
            running += slice.total
            return selectedAngle <= running
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(title: "Spends", subtitle: "Where your money goes")

                    filters

                    if store.transactions.isEmpty {
                        emptyState
                    } else {
                        donut
                        monthly
                        if let id = cardID, let card = cards.card(id: id), let limit = card.creditLimit, limit > 0 {
                            limitPanel(card: card, limit: Double(limit))
                        }
                        merchants
                        recent
                    }
                }
                .padding(Theme.screenPadding)
                .padding(.bottom, 40)
            }
            .background { AmbientBackground() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Add a transaction", systemImage: "plus") { showAdd = true }
                        Button("Import CSV from netbanking", systemImage: "square.and.arrow.down") { showImport = true }
                        if gmail.isConfigured {
                            Button("Pull from Gmail", systemImage: "envelope.arrow.triangle.branch") {
                                Task { await gmail.run(cards: cards, transactions: store) }
                            }
                            .disabled(gmail.state == .running)
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(cards.cards.isEmpty)
                }
            }
            .sheet(isPresented: $showAdd) { AddTransactionView(defaultCardID: cardID) }
            .sheet(isPresented: $showImport) { ImportCSVView(defaultCardID: cardID) }
        }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip("All cards", selected: cardID == nil) { cardID = nil }
                    ForEach(cards.cards) { card in
                        chip(card.displayName, selected: cardID == card.id) { cardID = card.id }
                    }
                }
            }
            .scrollIndicators(.hidden)
            Picker("Period", selection: $period) {
                ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { withAnimation(.snappy) { action() } }) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(selected ? Theme.accentInk : Theme.ink)
        }
        .buttonStyle(.plain)
        .glassEffect(selected ? .regular.tint(Theme.accent).interactive() : .regular.interactive(), in: .capsule)
    }

    private var emptyState: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "chart.pie.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text("No transactions yet")
                    .font(.sectionTitle)
                    .foregroundStyle(Theme.ink)
                Text("Add one with + or import the CSV your bank's netbanking gives you. Gmail import arrives in phases 6 and 7 and fills this automatically.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
            }
        }
    }

    private var donut: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text(period.rawValue).font(.subheadline).foregroundStyle(Theme.ink2)
                Chart(slices) { slice in
                    SectorMark(
                        angle: .value("Spent", slice.total),
                        innerRadius: .ratio(0.62),
                        outerRadius: selectedSlice?.category == slice.category ? .ratio(1) : .ratio(0.92),
                        angularInset: 1.5
                    )
                    .cornerRadius(4)
                    .foregroundStyle(slice.category.color)
                    .opacity(selectedSlice == nil || selectedSlice?.category == slice.category ? 1 : 0.4)
                    .accessibilityLabel(slice.category.label)
                    .accessibilityValue("\(inr(slice.total)), \(total > 0 ? Int((slice.total / total * 100).rounded()) : 0) percent")
                }
                .chartAngleSelection(value: $selectedAngle)
                .chartBackground { proxy in
                    GeometryReader { geo in
                        if let frame = proxy.plotFrame.map({ geo[$0] }) {
                            VStack(spacing: 2) {
                                Text(selectedSlice?.category.label ?? "Spent")
                                    .font(.caption)
                                    .foregroundStyle(Theme.ink2)
                                Text(inr(selectedSlice?.total ?? total))
                                    .font(.amount(24))
                                    .foregroundStyle(Theme.ink)
                                    .contentTransition(.numericText())
                            }
                            .position(x: frame.midX, y: frame.midY)
                        }
                    }
                }
                .frame(height: 220)
                .animation(.snappy, value: selectedSlice?.category)

                ForEach(slices.prefix(6)) { slice in
                    HStack {
                        Image(systemName: slice.category.symbol)
                            .foregroundStyle(slice.category.color)
                            .frame(width: 22)
                        Text(slice.category.label).foregroundStyle(Theme.ink)
                        Spacer()
                        Text(inr(slice.total)).font(.body.monospacedDigit()).foregroundStyle(Theme.ink)
                        Text(total > 0 ? "\(Int((slice.total / total * 100).rounded()))%" : "")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.ink3)
                            .frame(width: 36, alignment: .trailing)
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var monthly: some View {
        let months = SpendAnalyzer.monthly(txns, months: 6, now: .now)
        return GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text("Last 6 months").font(.subheadline).foregroundStyle(Theme.ink2)
                Chart(months) { month in
                    BarMark(x: .value("Month", month.start, unit: .month), y: .value("Spent", month.total))
                        .foregroundStyle(Theme.accent.gradient)
                        .cornerRadius(6)
                        .accessibilityLabel(month.start.formatted(.dateTime.month(.wide).year()))
                        .accessibilityValue(inr(month.total))
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .month)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated))
                    }
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel { if let v = value.as(Double.self) { Text(short(v)) } }
                    }
                }
                .frame(height: 170)
            }
        }
    }

    private func limitPanel(card: Card, limit: Double) -> some View {
        let used = SpendAnalyzer.currentCycleSpend(store.transactions, card: card, now: .now)
        let fraction = min(1, max(0, used / limit))
        return GlassPanel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Limit used this cycle").font(.subheadline).foregroundStyle(Theme.ink2)
                    Spacer()
                    Text("\(Int((fraction * 100).rounded()))%").font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(fraction > 0.8 ? Theme.due : Theme.ink)
                }
                ProgressView(value: fraction)
                    .tint(fraction > 0.8 ? Theme.due : Theme.accent)
                Text("\(inr(used)) of \(inr(limit))").font(.caption).foregroundStyle(Theme.ink3)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Limit used this cycle")
            .accessibilityValue("\(Int((fraction * 100).rounded())) percent, \(inr(used)) of \(inr(limit))")
        }
    }

    private var merchants: some View {
        let names = Dictionary(txns.map { ($0.id, store.merchant($0)) }, uniquingKeysWith: { a, _ in a })
        let top = SpendAnalyzer.topMerchants(txns, merchant: { names[$0.id] ?? "Unknown" }, in: range)
        return GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                Text("Top merchants").font(.subheadline).foregroundStyle(Theme.ink2)
                ForEach(top) { m in
                    HStack {
                        Text(m.name).foregroundStyle(Theme.ink)
                        Text("\u{00D7}\(m.count)").font(.caption).foregroundStyle(Theme.ink3)
                        Spacer()
                        Text(inr(m.total)).font(.body.monospacedDigit()).foregroundStyle(Theme.ink)
                    }
                    .font(.subheadline)
                }
                if top.isEmpty { Text("Nothing in this period.").font(.subheadline).foregroundStyle(Theme.ink3) }
            }
        }
    }

    private var recent: some View {
        GlassPanel(padding: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Recent")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
                    .padding(12)
                ForEach(txns.prefix(30)) { txn in
                    TransactionRow(txn: txn, cardName: cardID == nil ? cards.card(id: txn.cardID)?.displayName : nil)
                    Divider().overlay(Theme.separator)
                }
            }
        }
    }
}

/// One transaction; long-press to recategorise or delete.
struct TransactionRow: View {
    let txn: Transaction
    var cardName: String?
    @Environment(TransactionStore.self) private var store

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: txn.category.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(txn.category.color.gradient, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.merchant(txn))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text([txn.date.formatted(.dateTime.day().month(.abbreviated)), txn.category.label, cardName].compactMap { $0 }.joined(separator: " \u{00B7} "))
                    .font(.caption)
                    .foregroundStyle(Theme.ink3)
                    .lineLimit(1)
            }
            Spacer()
            Text(inr(txn.amount))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(txn.amount < 0 ? Theme.positive : Theme.ink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .contentShape(.rect)
        .contextMenu {
            Menu("Category") {
                ForEach(SpendCategory.allCases) { category in
                    Button(category.label, systemImage: category.symbol) { store.setCategory(category, for: txn.id) }
                }
            }
            Button("Delete", systemImage: "trash", role: .destructive) { store.delete(txn.id) }
        }
    }
}

/// "₹1,23,456" in Indian grouping; negatives shown as "−₹500".
func inr(_ value: Double) -> String {
    let formatted = abs(value).formatted(.currency(code: "INR").precision(.fractionLength(value.rounded() == value ? 0 : 2)).locale(Locale(identifier: "en_IN")))
    return value < 0 ? "\u{2212}\(formatted)" : formatted
}

/// "1.2L", "45K" for chart axes.
func short(_ value: Double) -> String {
    switch value {
    case 1_00_000...: String(format: "%.1fL", value / 1_00_000)
    case 1_000...: String(format: "%.0fK", value / 1_000)
    default: String(format: "%.0f", value)
    }
}
