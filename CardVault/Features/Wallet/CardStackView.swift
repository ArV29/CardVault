import SwiftUI

/// The 3D wallet stack from the prototype: the front card sits on top, three more peek out
/// behind it, smaller and darker. Swipe the front card sideways to send it to the back,
/// tap it to open, long-press for quick actions, or tap a dot to jump to a card.
struct CardStackView: View {
    let cards: [Card]
    let zoom: Namespace.ID
    let open: (Card) -> Void

    @State private var order: [Card.ID] = []
    @State private var drag: CGSize = .zero
    @State private var isFlying = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Per depth: vertical lift, scale and dimming, matching the prototype's layoutStack().
    private static let lift: [CGFloat] = [0, -26, -48, -64]
    private static let scale: [CGFloat] = [1, 0.93, 0.86, 0.8]
    private static let dim: [Double] = [0, 0.22, 0.38, 0.5]
    private static let settle = Animation.spring(response: 0.42, dampingFraction: 0.64)

    private var front: Card? {
        order.first.flatMap { id in cards.first { $0.id == id } }
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .top) {
                ForEach(cards) { card in
                    slot(for: card)
                }
            }
            .padding(.top, 64)
            .frame(maxWidth: .infinity)

            dots

            Text("Swipe to cycle \u{00B7} tap to open \u{00B7} hold for actions")
                .font(.caption)
                .foregroundStyle(Theme.ink3)
                .frame(maxWidth: .infinity)

            if let front {
                FocusPanel(card: front) { open(front) }
            }
        }
        .onAppear(perform: syncOrder)
        .onChange(of: cards.map(\.id)) { syncOrder() }
        .sensoryFeedback(.impact(weight: .light), trigger: order)
    }

    @ViewBuilder
    private func slot(for card: Card) -> some View {
        let index = order.firstIndex(of: card.id) ?? cards.count
        let depth = min(index, 3)
        let isFront = index == 0

        CardArtView(card: card)
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cardRadius)
                    .fill(.black.opacity(Self.dim[depth]))
                    .allowsHitTesting(false)
            }
            .matchedTransitionSource(id: card.id, in: zoom)
            .scaleEffect(Self.scale[depth], anchor: .top)
            .offset(y: Self.lift[depth])
            .offset(isFront ? drag : .zero)
            .rotationEffect(.degrees(isFront ? Double(drag.width) * 0.05 : 0))
            .opacity(index > 2 ? 0 : 1)
            .zIndex(Double(cards.count - index))
            .allowsHitTesting(isFront)
            .accessibilityHidden(!isFront)
            .onTapGesture { if isFront { open(card) } }
            .simultaneousGesture(swipe)
            .contextMenu {
                Button("Open card", systemImage: "creditcard") { open(card) }
                Button("Move to back", systemImage: "square.3.layers.3d.down.backward") {
                    withAnimation(Self.settle) { sendToBack(card.id) }
                }
            }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !isFlying else { return }
                // Only follow sideways drags so vertical drags still scroll the page.
                let t = value.translation
                guard abs(t.width) > abs(t.height) else { return }
                drag = CGSize(width: t.width, height: t.height * 0.2)
            }
            .onEnded { value in
                guard !isFlying else { return }
                let dx = value.translation.width
                let predicted = value.predictedEndTranslation.width
                if abs(dx) > 90 || abs(predicted) > 260 {
                    flyOff(direction: (predicted == 0 ? dx : predicted) > 0 ? 1 : -1)
                } else {
                    withAnimation(Self.settle) { drag = .zero }
                }
            }
    }

    private func flyOff(direction: CGFloat) {
        guard let first = order.first else { return }
        if reduceMotion {
            drag = .zero
            withAnimation(.easeInOut(duration: 0.2)) { sendToBack(first) }
            return
        }
        isFlying = true
        withAnimation(.easeIn(duration: 0.26)) {
            drag = CGSize(width: direction * 460, height: -20)
        } completion: {
            var noAnimation = SwiftUI.Transaction()
            noAnimation.disablesAnimations = true
            withTransaction(noAnimation) { drag = .zero }
            withAnimation(Self.settle) { sendToBack(first) }
            isFlying = false
        }
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(cards) { card in
                let on = card.id == order.first
                Button {
                    withAnimation(Self.settle) { bringToFront(card.id) }
                } label: {
                    Capsule()
                        .fill(on ? Theme.ink : Theme.ink3.opacity(0.5))
                        .frame(width: on ? 22 : 6, height: 6)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show \(card.displayName)")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func syncOrder() {
        let ids = cards.map(\.id)
        order = order.filter(ids.contains) + ids.filter { !order.contains($0) }
    }

    private func sendToBack(_ id: Card.ID) {
        guard let i = order.firstIndex(of: id) else { return }
        order.append(order.remove(at: i))
    }

    private func bringToFront(_ id: Card.ID) {
        guard let i = order.firstIndex(of: id), i > 0 else { return }
        order = Array(order[i...] + order[..<i])
    }
}

/// Panel under the stack describing the front card, like the prototype's focus panel.
private struct FocusPanel: View {
    let card: Card
    @Environment(CatalogStore.self) private var catalog
    let open: () -> Void

    var body: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.displayName)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        Text(card.last4.isEmpty ? card.network.rawValue.capitalized : "\u{2022}\u{2022}\u{2022}\u{2022} \(card.last4) \u{00B7} \(card.network.rawValue.capitalized)")
                            .font(.subheadline)
                            .foregroundStyle(Theme.ink2)
                    }
                    Spacer()
                    Text(card.expiryText.map { "Exp \($0)" } ?? "")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.positive)
                }
                HStack {
                    Button("Details", action: open)
                        .buttonStyle(.glass)
                    if let url = catalog.cards.first(where: { $0.key == card.catalogKey })?.productURL {
                        Link(destination: url) {
                            Label("Product page", systemImage: "safari")
                        }
                        .buttonStyle(.glass)
                    }
                }
            }
        }
        .contentTransition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: card.id)
    }
}
