import SwiftUI

/// Connects CardVault to the Gmail bridge script in your Google account, and runs a sync.
struct GmailBridgeView: View {
    @Environment(GmailSync.self) private var gmail
    @Environment(CardStore.self) private var cards
    @Environment(TransactionStore.self) private var transactions
    @Environment(\.openURL) private var openURL

    @State private var urlText = ""
    @State private var secret = ""
    @State private var testing = false
    @State private var message: (text: String, ok: Bool)?
    @State private var confirmDisconnect = false

    private var parsedURL: URL? { GmailBridgeConfig.isValidURL(urlText) }
    private var draft: GmailBridgeConfig? {
        guard let parsedURL, secret.trimmingCharacters(in: .whitespaces).count >= 16 else { return nil }
        return GmailBridgeConfig(url: parsedURL, secret: secret.trimmingCharacters(in: .whitespaces))
    }

    var body: some View {
        List {
            Section {
                TextField("https://script.google.com/macros/s/…/exec", text: $urlText, axis: .vertical)
                    .font(.system(.footnote, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                TextField("Secret from the script's log", text: $secret)
                    .font(.system(.footnote, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    Task { await saveAndTest() }
                } label: {
                    HStack {
                        Label("Save and test", systemImage: "checkmark.shield")
                        if testing { Spacer(); ProgressView() }
                    }
                }
                .disabled(draft == nil || testing)
                if let message {
                    Text(message.text)
                        .font(.footnote)
                        .foregroundStyle(message.ok ? Theme.positive : Theme.due)
                }
            } header: {
                Text("Bridge")
            } footer: {
                if !urlText.isEmpty && parsedURL == nil {
                    Text("Paste the Web app URL that ends in /exec.").foregroundStyle(Theme.warning)
                } else {
                    Text("The URL and secret stay in this iPhone's Keychain. The script runs in your own Google account and only returns parsed card alerts and statements.")
                }
            }

            if gmail.isConfigured {
                Section {
                    Button {
                        Task { await gmail.run(cards: cards, transactions: transactions) }
                    } label: {
                        HStack {
                            Label("Sync from Gmail now", systemImage: "arrow.down.circle")
                            if gmail.state == .running { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(gmail.state == .running)
                    statusRow
                    if let last = gmail.lastRun {
                        LabeledContent("Last sync", value: last.formatted(.relative(presentation: .named)))
                    }
                    Button("Fetch everything again", systemImage: "clock.arrow.circlepath") {
                        gmail.resetCursors()
                    }
                    Button("Disconnect Gmail", systemImage: "xmark.circle", role: .destructive) {
                        confirmDisconnect = true
                    }
                } header: {
                    Text("Sync")
                } footer: {
                    Text("Runs by itself when you open the app, at most once an hour. Alerts are matched to cards by their last 4 digits; emails already imported are skipped.")
                }
            }

            Section("Set it up (once, about 5 minutes)") {
                step(1, "Open script.google.com on a computer, signed in to the Gmail that gets your card emails. New project.")
                step(2, "Replace everything in Code.gs with bridge/Code.gs from the CardVault repo, then Save.")
                step(3, "Pick setup in the function menu and press Run. Allow the Gmail permission; Google warns that the app isn't verified because it's your own script: Advanced, then Go to project.")
                step(4, "Copy the secret printed in the Execution log into the field above.")
                step(5, "Deploy, New deployment, type Web app. Execute as: Me. Who has access: Anyone. Deploy, and copy the Web app URL above.")
                Button("Open script.google.com", systemImage: "safari") {
                    openURL(URL(string: "https://script.google.com/home/projects/create")!)
                }
            }
        }
        .navigationTitle("Gmail")
        .onAppear {
            if urlText.isEmpty, let config = gmail.config {
                urlText = config.url.absoluteString
                secret = config.secret
            }
        }
        .confirmationDialog("Disconnect Gmail?", isPresented: $confirmDisconnect, titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) {
                gmail.disconnect()
                urlText = ""
                secret = ""
                message = nil
            }
        } message: {
            Text("Imported transactions and statements stay. The script keeps running in your Google account until you delete its deployment.")
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        switch gmail.state {
        case .idle, .running:
            EmptyView()
        case .done(let report):
            Text(report.summary)
                .font(.footnote)
                .foregroundStyle(Theme.ink2)
        case .failed(let text):
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.due)
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.accent)
                .frame(width: 18)
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.ink)
        }
    }

    private func saveAndTest() async {
        guard let draft else { return }
        testing = true
        defer { testing = false }
        do {
            let email = try await gmail.test(draft)
            try gmail.save(draft)
            message = ("Connected to \(email).", true)
        } catch {
            message = (error.localizedDescription, false)
        }
    }
}
