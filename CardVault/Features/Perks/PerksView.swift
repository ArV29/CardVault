import SwiftUI

/// Perks tab: swipe through your cards and see each one's benefits, with source and date.
struct PerksView: View {
    @Environment(CardStore.self) private var cards
    @Environment(CatalogStore.self) private var catalog
    @Environment(BenefitStore.self) private var benefits
    @State private var selection: Card.ID?
    @State private var editing: Benefit?
    @State private var refreshing: Card?

    private var selected: Card? {
        cards.cards.first { $0.id == selection } ?? cards.cards.first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(title: "Perks", subtitle: "Benefits for each of your cards")
                        .padding(.horizontal, Theme.screenPadding)

                    if cards.cards.isEmpty {
                        ComingSoonPanel(symbol: "sparkles", title: "Add a card first",
                                        detail: "Each card you add gets its own benefits page here.", phase: 10)
                            .padding(.horizontal, Theme.screenPadding)
                    } else {
                        carousel
                        if let card = selected {
                            actions(card)
                            list(card)
                        }
                    }
                }
                .padding(.vertical, Theme.screenPadding)
            }
            .background { AmbientBackground() }
            .sheet(item: $editing) { benefit in
                BenefitEditView(benefit: benefit)
            }
            .sheet(item: $refreshing) { card in
                BenefitRefreshView(card: card, productURL: productURL(for: card))
            }
        }
    }

    private func productURL(for card: Card) -> URL? {
        catalog.cards.first { $0.key == card.catalogKey }?.productURL
    }

    private var carousel: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 14) {
                ForEach(cards.cards) { card in
                    CardArtView(card: card)
                        .containerRelativeFrame(.horizontal) { width, _ in width * 0.82 }
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.9)
                                .opacity(phase.isIdentity ? 1 : 0.6)
                        }
                        .id(card.id)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, Theme.screenPadding, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $selection)
        .scrollIndicators(.hidden)
    }

    private func actions(_ card: Card) -> some View {
        HStack(spacing: 10) {
            Button {
                refreshing = card
            } label: {
                Label("Refresh from product page", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            Button {
                editing = Benefit(cardID: card.id, kind: .rewards, title: "", detail: "", sourceURL: productURL(for: card))
            } label: {
                Image(systemName: "plus").font(.headline).padding(6)
            }
            .buttonStyle(.glass)
            .accessibilityLabel("Add a benefit")
        }
        .padding(.horizontal, Theme.screenPadding)
    }

    private func list(_ card: Card) -> some View {
        let items = benefits.benefits(for: card.id)
        return VStack(alignment: .leading, spacing: 12) {
            if items.isEmpty {
                GlassPanel {
                    Text("No benefits saved for \(card.displayName) yet. Refresh from the official page, or add them yourself.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink2)
                }
            }
            ForEach(items) { benefit in
                Button { editing = benefit } label: { BenefitRow(benefit: benefit) }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Edit", systemImage: "pencil") { editing = benefit }
                        Button("Delete", systemImage: "trash", role: .destructive) { benefits.delete(benefit.id) }
                    }
            }
            if let url = productURL(for: card) {
                Link(destination: url) {
                    Label("Official product page", systemImage: "safari")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .padding(.horizontal, Theme.screenPadding)
        .animation(.snappy, value: card.id)
    }
}

struct BenefitRow: View {
    let benefit: Benefit

    var body: some View {
        GlassPanel {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: benefit.kind.symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 4) {
                    Text(benefit.title)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    if !benefit.detail.isEmpty {
                        Text(benefit.detail)
                            .font(.subheadline)
                            .foregroundStyle(Theme.ink2)
                    }
                    Text("\(benefit.kind.label) \u{00B7} as of \(benefit.asOf.formatted(.dateTime.day().month(.abbreviated).year()))\(benefit.origin == .onDeviceAI ? " \u{00B7} read from product page" : "")")
                        .font(.caption)
                        .foregroundStyle(Theme.ink3)
                }
            }
        }
    }
}

/// Add or edit one benefit by hand.
struct BenefitEditView: View {
    @State var benefit: Benefit
    @Environment(BenefitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var sourceText = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $benefit.kind) {
                    ForEach(Benefit.Kind.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                }
                TextField("Title, e.g. 8 lounge visits a year", text: $benefit.title)
                TextField("Details, limits and conditions", text: $benefit.detail, axis: .vertical)
                    .lineLimit(3...8)
                TextField("Source link (optional)", text: $sourceText)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                DatePicker("As of", selection: $benefit.asOf, displayedComponents: .date)
            }
            .navigationTitle(store.benefits.contains { $0.id == benefit.id } ? "Edit benefit" : "Add benefit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        benefit.sourceURL = sourceText.hasPrefix("https://") ? URL(string: sourceText) : nil
                        store.save([benefit])
                        dismiss()
                    }
                    .disabled(benefit.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { sourceText = benefit.sourceURL?.absoluteString ?? "" }
        }
    }
}
