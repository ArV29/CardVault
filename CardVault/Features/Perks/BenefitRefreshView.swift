import SwiftUI

/// Reads the product page with the on-device model, then lets you keep, edit or drop each suggestion.
struct BenefitRefreshView: View {
    let card: Card
    let productURL: URL?

    @Environment(BenefitStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private struct Suggestion: Identifiable {
        let id = UUID()
        var keep = true
        var kind: Benefit.Kind
        var title: String
        var detail: String
    }

    @State private var urlText = ""
    @State private var working = false
    @State private var error: String?
    @State private var suggestions: [Suggestion] = []
    @State private var replaceExisting = true

    private var url: URL? {
        let t = urlText.trimmingCharacters(in: .whitespaces)
        return t.hasPrefix("https://") ? URL(string: t) : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Product page (https://\u{2026})", text: $urlText)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        Task { await run() }
                    } label: {
                        if working {
                            HStack { ProgressView(); Text("Reading the page on your iPhone\u{2026}") }
                        } else {
                            Label("Read benefits", systemImage: "sparkles")
                        }
                    }
                    .disabled(url == nil || working)
                } footer: {
                    Text(BenefitExtractor.availability.map { "Apple Intelligence isn't available on this iPhone right now (\($0)). Turn it on in Settings, or add benefits by hand." }
                         ?? "The page is downloaded and read by Apple's on-device model. Nothing is sent anywhere else. Check every line before saving: models can misread pages.")
                }

                if let error {
                    Section { Text(error).foregroundStyle(Theme.warning) }
                }

                if !suggestions.isEmpty {
                    Section("Found \(suggestions.count). Untick anything wrong, tap to edit.") {
                        ForEach($suggestions) { $s in
                            VStack(alignment: .leading, spacing: 6) {
                                Toggle(isOn: $s.keep) {
                                    Label(s.kind.label, systemImage: s.kind.symbol)
                                        .font(.caption)
                                        .foregroundStyle(Theme.ink2)
                                }
                                TextField("Title", text: $s.title)
                                    .font(.headline)
                                TextField("Details", text: $s.detail, axis: .vertical)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.ink2)
                            }
                            .opacity(s.keep ? 1 : 0.45)
                        }
                    }
                    Section {
                        Toggle("Replace benefits read from the page earlier", isOn: $replaceExisting)
                    } footer: {
                        Text("Benefits you added by hand are always kept.")
                    }
                }
            }
            .navigationTitle(card.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save \(suggestions.filter(\.keep).count)", action: save)
                        .disabled(!suggestions.contains(where: \.keep))
                }
            }
            .onAppear { urlText = productURL?.absoluteString ?? "" }
        }
    }

    private func run() async {
        guard let url else { return }
        working = true
        error = nil
        defer { working = false }
        do {
            let drafts = try await BenefitExtractor.extract(cardName: card.displayName, from: url)
            suggestions = drafts.map { Suggestion(kind: Benefit.Kind(loose: $0.kind), title: $0.title, detail: $0.detail) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save() {
        if replaceExisting {
            for old in store.benefits(for: card.id) where old.origin == .onDeviceAI {
                store.delete(old.id)
            }
        }
        let now = Date.now
        store.save(suggestions.filter(\.keep).map {
            Benefit(cardID: card.id, kind: $0.kind, title: $0.title, detail: $0.detail,
                    sourceURL: url, asOf: now, origin: .onDeviceAI)
        })
        dismiss()
    }
}
