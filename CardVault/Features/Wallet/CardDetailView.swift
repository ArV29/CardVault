import SwiftUI
import UIKit

/// One card, unlocked: full number on the art, flip for CVV, every field with tap-to-copy.
struct CardDetailView: View {
    let cardID: Card.ID
    @Environment(CardStore.self) private var store
    @Environment(CatalogStore.self) private var catalog
    @Environment(\.dismiss) private var dismiss

    @State private var secrets = CardSecrets()
    @State private var flipped = false
    @State private var copied: String?
    @State private var showEdit = false
    @State private var confirmDelete = false

    var body: some View {
        if let card = store.card(id: cardID) {
            content(card)
        } else {
            ContentUnavailableView("Card deleted", systemImage: "creditcard")
        }
    }

    private func content(_ card: Card) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ZStack {
                    CardArtView(card: card, secrets: secrets)
                        .opacity(flipped ? 0 : 1)
                    CardBackView(card: card, cvv: secrets.cvv)
                        .opacity(flipped ? 1 : 0)
                        .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                }
                .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .onTapGesture {
                    withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { flipped.toggle() }
                }
                .sensoryFeedback(.impact(weight: .light), trigger: flipped)

                Text("Tap the card to flip it. Tap any field to copy it.")
                    .font(.caption)
                    .foregroundStyle(Theme.ink3)
                    .frame(maxWidth: .infinity)

                GlassPanel(padding: 6) {
                    VStack(spacing: 0) {
                        row("Card number", CardNumber.formatted(secrets.number, network: card.network), copyValue: CardNumber.digits(secrets.number), mono: true)
                        Divider().overlay(Theme.separator)
                        HStack(spacing: 0) {
                            row("Expiry", card.expiryText ?? "", mono: true)
                            row("CVV", secrets.cvv, mono: true)
                            row("PIN", secrets.pin, mono: true)
                        }
                        Divider().overlay(Theme.separator)
                        row("Name on card", secrets.holderName)
                        ForEach(secrets.extras) { field in
                            Divider().overlay(Theme.separator)
                            row(field.label, field.value)
                        }
                    }
                }

                GlassPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        LabeledContent("Issuer", value: card.issuer)
                        LabeledContent("Network", value: card.network.rawValue.capitalized)
                        if let limit = card.creditLimit {
                            LabeledContent("Credit limit", value: limit.formatted(.currency(code: "INR").precision(.fractionLength(0))))
                        }
                        if let day = card.statementDay {
                            LabeledContent("Statement day", value: "\(day)")
                        }
                        if let day = card.dueDay {
                            LabeledContent("Due day", value: "\(day)")
                        }
                        if let url = catalog.cards.first(where: { $0.key == card.catalogKey })?.productURL {
                            Link(destination: url) {
                                Label("Official product page", systemImage: "safari")
                                    .font(.body.weight(.semibold))
                            }
                        }
                    }
                    .foregroundStyle(Theme.ink)
                }

                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Delete card", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glass)
                .tint(Theme.due)
            }
            .padding(Theme.screenPadding)
        }
        .background { AmbientBackground() }
        .navigationTitle(card.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Edit") { showEdit = true }
        }
        .overlay(alignment: .bottom) {
            if let copied {
                Label("\(copied) copied", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sensoryFeedback(.success, trigger: copied) { _, new in new != nil }
        .sheet(isPresented: $showEdit, onDismiss: { secrets = store.secrets(for: card) }) {
            CardFormView(editing: card)
        }
        .confirmationDialog("Delete \(card.displayName)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete card", role: .destructive) {
                try? store.delete(card.id)
                dismiss()
            }
        } message: {
            Text("Its number, CVV, PIN and extra fields are removed from this iPhone.")
        }
        .task(id: card) { secrets = store.secrets(for: card) }
    }

    private func row(_ label: String, _ value: String, copyValue: String? = nil, mono: Bool = false) -> some View {
        Button {
            copy(copyValue ?? value, label: label)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Theme.ink2)
                Text(value.isEmpty ? "\u{2014}" : value)
                    .font(mono ? .system(.body, design: .monospaced).weight(.medium) : .body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(value.isEmpty)
    }

    /// Copies for 60 seconds, on this iPhone only (not to other devices through Universal Clipboard).
    private func copy(_ value: String, label: String) {
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: value]],
            options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(60)]
        )
        withAnimation(.spring) { copied = label }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation(.easeOut) { if copied == label { copied = nil } }
        }
    }
}

struct CardBackView: View {
    let card: Card
    let cvv: String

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
                    Text("CVV \(cvv.isEmpty ? "\u{2014}" : cvv)")
                        .font(.system(size: 16, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(hex: card.design.ink))
                }
                .padding(.horizontal, 20)
            }
        }
        .aspectRatio(1.586, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }
}
