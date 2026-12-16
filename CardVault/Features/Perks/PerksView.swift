import SwiftUI

/// Perks tab with the card carousel from the prototype.
struct PerksView: View {
    @Environment(CatalogStore.self) private var catalog
    @State private var selection: CatalogCard.ID?

    private var selected: CatalogCard? {
        catalog.cards.first { $0.id == selection } ?? catalog.cards.first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(title: "Perks", subtitle: "Benefits for each of your cards")
                        .padding(.horizontal, Theme.screenPadding)

                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 14) {
                            ForEach(catalog.cards) { card in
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

                    if let card = selected {
                        GlassPanel {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(card.displayName)
                                    .font(.sectionTitle)
                                    .foregroundStyle(Theme.ink)
                                Text("Benefits are filled from the official product page in build phase 10.")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.ink2)
                                Link(destination: card.productURL) {
                                    Label("Open official product page", systemImage: "safari")
                                        .font(.body.weight(.semibold))
                                }
                            }
                        }
                        .padding(.horizontal, Theme.screenPadding)
                    }
                }
                .padding(.vertical, Theme.screenPadding)
            }
            .background { AmbientBackground() }
        }
    }
}
