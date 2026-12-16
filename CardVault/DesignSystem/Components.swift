import SwiftUI

/// Slowly drifting colour field behind every screen, like the prototype.
struct AmbientBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var drift = false

    var body: some View {
        ZStack {
            Theme.background
            Circle()
                .fill(Theme.ambientViolet.opacity(0.55))
                .frame(width: 320, height: 320)
                .offset(x: drift ? -40 : -110, y: drift ? -220 : -300)
            Circle()
                .fill(Theme.ambientTeal.opacity(0.35))
                .frame(width: 260, height: 260)
                .offset(x: drift ? 150 : 110, y: drift ? 20 : -40)
            Circle()
                .fill(Theme.ambientOrange.opacity(0.22))
                .frame(width: 240, height: 240)
                .offset(x: drift ? -60 : -20, y: drift ? 320 : 260)
        }
        .blur(radius: 60)
        .opacity(colorScheme == .dark ? 0.9 : 0.55)
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 22).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
    }
}

/// A rounded Liquid Glass panel.
struct GlassPanel<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .glassEffect(.regular, in: .rect(cornerRadius: Theme.panelRadius))
    }
}

/// Placeholder shown on screens whose feature arrives in a later build phase.
struct ComingSoonPanel: View {
    let symbol: String
    let title: String
    let detail: String
    let phase: Int

    var body: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text(title)
                    .font(.sectionTitle)
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
                Text("Arrives in build phase \(phase)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .glassEffect(.regular.tint(Theme.accent.opacity(0.25)), in: .capsule)
            }
        }
    }
}

/// Large screen title used at the top of each tab.
struct ScreenHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.screenTitle)
                .foregroundStyle(Theme.ink)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
