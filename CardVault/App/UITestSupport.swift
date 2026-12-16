import Foundation

#if targetEnvironment(simulator)
/// Wipes the PIN, keys, settings and saved files so each UI test run starts like a fresh install.
enum UITestSupport {
    static func resetEverything() {
        Keychain.deleteAll()
        if let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "vault"))
    }
}
#endif
