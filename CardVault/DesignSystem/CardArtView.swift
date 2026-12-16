import SwiftUI

/// Original card artwork in each issuer's colours (no bank logos), at the real 85.6 x 54 mm ratio.
struct CardArtView: View {
    let face: CardFace
    var number: String?
    var holder: String?
    var expiry: String?

    init(face: CardFace, number: String? = nil, holder: String? = nil, expiry: String? = nil) {
        self.face = face
        self.number = number
        self.holder = holder
        self.expiry = expiry
    }

    init(card: CatalogCard) {
        self.init(face: card.face)
    }

    /// Your saved card, with its last four digits showing.
    init(card: Card, secrets: CardSecrets? = nil) {
        let number = secrets.map { CardNumber.formatted($0.number, network: card.network) }
            ?? (card.last4.isEmpty ? nil : "\u{2022}\u{2022}\u{2022}\u{2022}  \(card.last4)")
        let holder = secrets.flatMap { $0.holderName.isEmpty ? nil : $0.holderName }
        self.init(face: card.face, number: number, holder: holder ?? (card.nickname.isEmpty ? nil : card.nickname), expiry: card.expiryText)
    }

    private var card: CardFace { face }

    /// What VoiceOver says: "HDFC Regalia Gold, Visa card, ending 1234, expires 08/29".
    private var spokenLabel: String {
        var parts = ["\(card.issuer) \(card.variant), \(card.network.rawValue.capitalized) card"]
        let digits = CardNumber.digits(number ?? "")
        if digits.count >= 4 { parts.append("ending \(digits.suffix(4).map { String($0) }.joined(separator: " "))") }
        if let expiry { parts.append("expires \(expiry)") }
        return parts.joined(separator: ", ")
    }
    private var ink: Color { Color(hex: card.design.ink) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(hex: card.design.from), Color(hex: card.design.to)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            CardPatternView(pattern: card.design.pattern, ink: ink)
            LinearGradient(
                colors: [.white.opacity(0.22), .clear, .clear, .white.opacity(0.06)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            content
                .padding(20)
        }
        .aspectRatio(1.586, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .strokeBorder(.white.opacity(0.25), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.35), radius: 18, y: 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spokenLabel)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.issuer.uppercased())
                        .font(.system(size: 13, weight: .heavy))
                        .tracking(1.2)
                    Text(card.variant)
                        .font(.system(size: 17, weight: .semibold))
                }
                Spacer()
                Image(systemName: "wave.3.right")
                    .font(.system(size: 18, weight: .semibold))
                    .opacity(0.8)
            }
            Spacer(minLength: 8)
            ChipView()
            Spacer(minLength: 8)
            Text(number ?? "\u{2022}\u{2022}\u{2022}\u{2022}  \u{2022}\u{2022}\u{2022}\u{2022}  \u{2022}\u{2022}\u{2022}\u{2022}  \u{2022}\u{2022}\u{2022}\u{2022}")
                .font(.cardNumber)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 1) {
                    Text((holder ?? "Card holder").uppercased())
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    Text(expiry ?? "MM/YY")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .opacity(0.8)
                }
                Spacer()
                NetworkMark(network: card.network, ink: ink)
            }
            .padding(.top, 6)
        }
        .foregroundStyle(ink)
    }
}

struct ChipView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(LinearGradient(colors: [Color(hex: "#F6D88A"), Color(hex: "#C9A24B")], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 42, height: 32)
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(.black.opacity(0.2), lineWidth: 0.5)
            }
    }
}

/// Drawn network marks (text and shapes), not the networks' logo files.
struct NetworkMark: View {
    let network: CardNetwork
    let ink: Color

    var body: some View {
        switch network {
        case .visa:
            Text("VISA")
                .font(.system(size: 22, weight: .heavy))
                .italic()
        case .mastercard:
            HStack(spacing: -12) {
                Circle().fill(Color(hex: "#EB001B")).frame(width: 26, height: 26)
                Circle().fill(Color(hex: "#F79E1B")).frame(width: 26, height: 26).opacity(0.9)
            }
        case .rupay:
            Text("RuPay")
                .font(.system(size: 18, weight: .black))
                .italic()
        case .amex:
            Text("AMEX")
                .font(.system(size: 13, weight: .heavy))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(ink, lineWidth: 1.5) }
        case .diners:
            Text("Diners")
                .font(.system(size: 15, weight: .bold))
        }
    }
}

/// Subtle texture drawn over the card gradient.
struct CardPatternView: View {
    let pattern: CardPattern
    let ink: Color

    var body: some View {
        Canvas { context, size in
            let colour = GraphicsContext.Shading.color(ink.opacity(0.09))
            switch pattern {
            case .lines:
                var x: CGFloat = -size.height
                while x < size.width {
                    var path = Path()
                    path.move(to: CGPoint(x: x, y: size.height))
                    path.addLine(to: CGPoint(x: x + size.height, y: 0))
                    context.stroke(path, with: colour, lineWidth: 1)
                    x += 14
                }
            case .waves:
                for row in 0..<7 {
                    var path = Path()
                    let baseY = size.height * (0.3 + CGFloat(row) * 0.1)
                    path.move(to: CGPoint(x: 0, y: baseY))
                    var x: CGFloat = 0
                    while x <= size.width {
                        let y = baseY + sin(x / 28 + CGFloat(row)) * 10
                        path.addLine(to: CGPoint(x: x, y: y))
                        x += 4
                    }
                    context.stroke(path, with: colour, lineWidth: 1.2)
                }
            case .dots:
                var y: CGFloat = 8
                while y < size.height {
                    var x: CGFloat = 8
                    while x < size.width {
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2.4, height: 2.4)), with: colour)
                        x += 12
                    }
                    y += 12
                }
            case .hex:
                let r: CGFloat = 16
                let w = r * sqrt(3)
                var row = 0
                var y: CGFloat = 0
                while y < size.height + r {
                    var x: CGFloat = row % 2 == 0 ? 0 : w / 2
                    while x < size.width + w {
                        var path = Path()
                        for i in 0..<6 {
                            let angle = CGFloat(i) * .pi / 3 + .pi / 6
                            let point = CGPoint(x: x + r * cos(angle), y: y + r * sin(angle))
                            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                        }
                        path.closeSubpath()
                        context.stroke(path, with: colour, lineWidth: 1)
                        x += w
                    }
                    y += r * 1.5
                    row += 1
                }
            case .brushed:
                var y: CGFloat = 0
                var seed: UInt64 = 7
                while y < size.height {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    let alpha = 0.03 + Double(seed >> 59) / 400
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    context.stroke(path, with: .color(ink.opacity(alpha)), lineWidth: 0.6)
                    y += 2
                }
            }
        }
        .allowsHitTesting(false)
    }
}
