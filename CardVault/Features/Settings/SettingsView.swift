import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppLock.self) private var lock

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
                Section("Account and sync") {
                    Label("Google sign-in: phase 3", systemImage: "person.crop.circle")
                    Label("Gmail connection: phase 6", systemImage: "envelope")
                }
                Section("About") {
                    LabeledContent("Version", value: version)
                    LabeledContent("Build phase", value: "1, app lock")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
