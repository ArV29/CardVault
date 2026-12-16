import SwiftUI
import UniformTypeIdentifiers

/// Pick a CSV exported from netbanking, preview what was read, choose the card, import.
struct ImportCSVView: View {
    let defaultCardID: UUID?
    @Environment(CardStore.self) private var cards
    @Environment(TransactionStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var cardID: UUID?
    @State private var showPicker = true
    @State private var rows: [StatementCSV.Row] = []
    @State private var fileName = ""
    @State private var message: String?
    @State private var imported: Int?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Card", selection: $cardID) {
                        ForEach(cards.cards) { Text($0.displayName).tag(Optional($0.id)) }
                    }
                    Button(fileName.isEmpty ? "Choose a CSV file" : "Choose another file", systemImage: "doc.badge.plus") { showPicker = true }
                } footer: {
                    Text("Download the card statement as CSV (or Excel saved as CSV) from your bank's netbanking. Rows already imported are skipped.")
                }

                if let message {
                    Section { Text(message).foregroundStyle(Theme.warning) }
                }

                if !rows.isEmpty {
                    Section("\(rows.count) rows in \(fileName)") {
                        ForEach(Array(rows.prefix(50).enumerated()), id: \.offset) { _, row in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.merchant).font(.subheadline).lineLimit(1)
                                    Text(row.date.formatted(.dateTime.day().month().year()))
                                        .font(.caption).foregroundStyle(Theme.ink3)
                                }
                                Spacer()
                                Text(inr(row.amount))
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(row.amount < 0 ? Theme.positive : Theme.ink)
                            }
                        }
                        if rows.count > 50 { Text("and \(rows.count - 50) more\u{2026}").foregroundStyle(Theme.ink3) }
                    }
                }
            }
            .navigationTitle("Import CSV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        guard let cardID else { return }
                        do {
                            imported = try store.importRows(rows, cardID: cardID)
                        } catch {
                            message = "Couldn't import: \(error.localizedDescription)"
                        }
                    }
                    .disabled(rows.isEmpty || cardID == nil)
                }
            }
            .fileImporter(isPresented: $showPicker, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                load(result)
            }
            .alert("Imported \(imported ?? 0) transactions", isPresented: Binding(get: { imported != nil }, set: { if !$0 { imported = nil } })) {
                Button("Done") { dismiss() }
            } message: {
                Text(imported == 0 ? "Everything in this file was already imported." : "They're in Spends now, categorised automatically.")
            }
            .onAppear { cardID = defaultCardID ?? cards.cards.first?.id }
        }
    }

    private func load(_ result: Result<URL, Error>) {
        message = nil
        guard case .success(let url) = result else { return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            message = "Couldn't open the file."
            return
        }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        fileName = url.lastPathComponent
        do {
            rows = try StatementCSV.parse(text)
        } catch StatementCSV.Failure.noHeader {
            rows = []
            message = "Couldn't find the Date, Description and Amount columns in this file."
        } catch {
            rows = []
            message = "No transactions found in this file."
        }
    }
}
