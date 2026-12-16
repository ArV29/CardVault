import SwiftUI

/// Home tab: the due summary, the 3D card stack from the prototype, and the focused card's panel.
struct WalletView: View {
    @Environment(CatalogStore.self) private var catalog
    @State private var showSettings = false
    @State private var path = NavigationPath()
    @Namespace private var zoom

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(title: "Wallet", subtitle: "\(catalog.cards.count) cards")

                    GlassPanel {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Total due")
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink2)
                            Text("\u{20B9}0")
                                .font(.amount(44))
                                .foregroundStyle(Theme.ink)
                            Text("Bills appear here once statements are imported.")
                                .font(.caption)
                                .foregroundStyle(Theme.ink3)
                        }
                    }

                    HStack {
                        Text("My cards")
                            .font(.sectionTitle)
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        NavigationLink(value: WalletRoute.allCards) {
                            Label("View all \(catalog.cards.count)", systemImage: "creditcard")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .capsule)
                    }
                    .padding(.top, 4)

                    if !catalog.cards.isEmpty {
                        CardStackView(cards: catalog.cards, zoom: zoom) { card in
                            path.append(card)
                        }
                    }

                    if let error = catalog.loadError {
                        Text("Catalog failed to load: \(error)")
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
                    Button("Add card", systemImage: "plus") {}
                        .disabled(true)
                }
            }
            .navigationDestination(for: CatalogCard.self) { card in
                CardPreviewView(card: card)
                    .navigationTransition(.zoom(sourceID: card.id, in: zoom))
            }
            .navigationDestination(for: WalletRoute.self) { route in
                switch route {
                case .allCards: AllCardsView()
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
        }
    }
}

enum WalletRoute: Hashable {
    case allCards
}

/// Every card in a scrolling list, the "View all" screen.
struct AllCardsView: View {
    @Environment(CatalogStore.self) private var catalog

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(catalog.cards) { card in
                    NavigationLink(value: card) {
                        CardArtView(card: card)
                    }
                    .buttonStyle(.plain)
                    .scrollTransition(.interactive, axis: .vertical) { content, phase in
                        content
                            .scaleEffect(phase.isIdentity ? 1 : 0.94)
                            .opacity(phase.isIdentity ? 1 : 0.75)
                    }
                }
            }
            .padding(Theme.screenPadding)
        }
        .background { AmbientBackground() }
        .navigationTitle("All cards")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Card detail preview: artwork, flip to the back, and the official product page.
struct CardPreviewView: View {
    let card: CatalogCard
    @State private var flipped = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ZStack {
                    CardArtView(card: card)
                        .opacity(flipped ? 0 : 1)
                    CardBackView(card: card)
                        .opacity(flipped ? 1 : 0)
                        .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                }
                .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .onTapGesture {
                    withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { flipped.toggle() }
                }
                .sensoryFeedback(.impact(weight: .light), trigger: flipped)

                Text("Tap the card to flip it")
                    .font(.caption)
                    .foregroundStyle(Theme.ink3)
                    .frame(maxWidth: .infinity)

                GlassPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        LabeledContent("Issuer", value: card.issuer)
                        LabeledContent("Card", value: card.variant)
                        LabeledContent("Network", value: card.network.rawValue.capitalized)
                        Link(destination: card.productURL) {
                            Label("Official product page", systemImage: "safari")
                                .font(.body.weight(.semibold))
                        }
                    }
                    .foregroundStyle(Theme.ink)
                }

                ComingSoonPanel(
                    symbol: "lock.shield",
                    title: "Your card details",
                    detail: "Number, CVV, PIN and extra fields are added after Face ID and encryption are in place.",
                    phase: 2
                )
            }
            .padding(Theme.screenPadding)
        }
        .background { AmbientBackground() }
        .navigationTitle(card.variant)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct CardBackView: View {
    let card: CatalogCard

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(hex: card.design.to), Color(hex: card.design.from)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(alignment: .leading, spacing: 14) {
                Rectangle()
                    .fill(.black.opacity(0.85))
                    .frame(height: 40)
                    .padding(.top, 22)
                HStack {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(.white.opacity(0.85))
                        .frame(height: 30)
                    Text("CVV \u{2022}\u{2022}\u{2022}")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(hex: card.design.ink))
                }
                .padding(.horizontal, 20)
            }
        }
        .aspectRatio(1.586, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }
}
