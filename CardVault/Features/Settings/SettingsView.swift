import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppLock.self) private var lock
    @Environment(CloudAccount.self) private var account
    @State private var confirmSignOut = false
    @State private var reminders = DueReminders.isEnabled
    @Environment(CardStore.self) private var store
    @Environment(GmailSync.self) private var gmail

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        @Bindable var lock = lock
        NavigationStack {
            List {
                Section {
                    if let name = lock.biometryName {
                        Toggle(isOn: $lock.useBiometrics) {
                            Label("Unlock with \(name)", systemImage: name == "Touch ID" ? "touchid" : "faceid")
                        }
                    } else {
                        Label("Face ID isn't set up on this iPhone", systemImage: "faceid")
                            .foregroundStyle(Theme.ink2)
                    }
                    Picker(selection: $lock.autoLock) {
                        ForEach(AutoLock.allCases) { Text($0.label).tag($0) }
                    } label: {
                        Label("Auto-lock", systemImage: "timer")
                    }
                    NavigationLink {
                        ChangePINView()
                    } label: {
                        Label("Change PIN", systemImage: "lock.rotation")
                    }
                    Button {
                        dismiss()
                        lock.lock()
                    } label: {
                        Label("Lock now", systemImage: "lock.fill")
                    }
                } header: {
                    Text("Security")
                } footer: {
                    Text("Your PIN is never stored, only a salted hash of it, kept in this iPhone's Keychain.")
                }
                Section {
                    Toggle(isOn: $reminders) {
                        Label("Due reminders (5 days and 1 day before)", systemImage: "bell.badge")
                    }
                    .onChange(of: reminders) { _, on in
                        DueReminders.isEnabled = on
                        Task {
                            if on { _ = await DueReminders.requestPermission() }
                            await DueReminders.reschedule(for: store.cards)
                        }
                    }
                } header: {
                    Text("Bills")
                }
                Section {
                    switch account.state {
                    case .unavailable:
                        Label("Cloud sync isn't set up in this build", systemImage: "icloud.slash")
                            .foregroundStyle(Theme.ink2)
                    case .ready:
                        LabeledContent {
                            Text(account.email ?? "")
                        } label: {
                            Label(account.displayName ?? "Google account", systemImage: "person.crop.circle.fill")
                        }
                        Label(account.syncStatus.label, systemImage: "arrow.triangle.2.circlepath.icloud")
                            .foregroundStyle(Theme.ink2)
                        Button("Sync now", systemImage: "arrow.clockwise") { account.syncNow() }
                        Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            confirmSignOut = true
                        }
                    default:
                        Button("Sign in with Google", systemImage: "person.crop.circle.badge.plus") {
                            dismiss()
                            account.skippedSignIn = false
                        }
                    }
                    NavigationLink {
                        GmailBridgeView()
                    } label: {
                        LabeledContent {
                            Text(gmail.isConfigured ? "Connected" : "Not set up")
                        } label: {
                            Label("Gmail statements and alerts", systemImage: "envelope")
                        }
                    }
                } header: {
                    Text("Account and sync")
                } footer: {
                    Text("Cards sync to Firestore under your account only. Secrets are encrypted on this iPhone first.")
                }
                Section("About") {
                    LabeledContent("Version", value: version)
                    LabeledContent("Build phase", value: "11, polish")
                    NavigationLink {
                        DiagnosticsView()
                    } label: {
                        Label("Diagnostics", systemImage: "stethoscope")
                    }
                }
            }
            .navigationTitle("Settings")
            .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) {
                    account.signOut()
                    dismiss()
                }
            } message: {
                Text("Your cards stay in your account and are removed from this iPhone. Signing in again needs your vault passphrase.")
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
