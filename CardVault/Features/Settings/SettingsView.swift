import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Security") {
                    Label("Face ID lock: phase 1", systemImage: "faceid")
                    Label("App PIN: phase 1", systemImage: "lock")
                }
                Section("Account and sync") {
                    Label("Google sign-in: phase 3", systemImage: "person.crop.circle")
                    Label("Gmail connection: phase 3", systemImage: "envelope")
                }
                Section("About") {
                    LabeledContent("Version", value: version)
                    LabeledContent("Build phase", value: "0, project setup")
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
