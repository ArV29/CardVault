@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseFirestore
@preconcurrency import GoogleSignIn
import Foundation
import UIKit

/// Your Google account, your profile in Firestore, the vault passphrase, and card sync.
@MainActor
@Observable
final class CloudAccount {
    enum State: Equatable {
        /// No GoogleService-Info.plist in this build: local-only.
        case unavailable
        case signedOut
        case working(String)
        /// Signed in, first time ever: choose a vault passphrase.
        case needsVaultSetup
        /// Signed in on a phone that doesn't have your data key yet: enter the passphrase.
        case needsVaultUnlock
        case ready
    }

    struct Profile: Codable, Sendable {
        var email: String?
        var displayName: String?
        var createdAt: Date?
        var lastSeenAt: Date?
        var vault: WrappedVaultKey?
    }

    private(set) var state: State = .unavailable
    private(set) var email: String?
    private(set) var displayName: String?
    private(set) var syncStatus: SyncStatus = .off
    private(set) var errorMessage: String?

    /// "Not now" on the sign-in screen: use the app on this phone only.
    var skippedSignIn: Bool {
        didSet { UserDefaults.standard.set(skippedSignIn, forKey: "cloud.skipped") }
    }

    @ObservationIgnored private var profile: Profile?
    @ObservationIgnored private var cardSync: FirestoreCardSync?
    @ObservationIgnored private var authHandle: AuthStateDidChangeListenerHandle?
    @ObservationIgnored private weak var store: CardStore?
    @ObservationIgnored private weak var transactions: TransactionStore?
    @ObservationIgnored private var txnSync: FirestoreTransactionSync?
    @ObservationIgnored private weak var benefitStore: BenefitStore?
    @ObservationIgnored private var benefitSync: FirestoreBenefitSync?

    static var isConfigured: Bool {
        Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
    }

    /// Called once at launch.
    static func configureFirebase() {
        guard isConfigured, FirebaseApp.app() == nil else { return }
        FirebaseApp.configure()
        if let clientID = FirebaseApp.app()?.options.clientID {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        }
    }

    init() {
        skippedSignIn = UserDefaults.standard.bool(forKey: "cloud.skipped")
    }

    func attach(store: CardStore, transactions: TransactionStore, benefits: BenefitStore) {
        self.store = store
        self.transactions = transactions
        self.benefitStore = benefits
        guard Self.isConfigured, authHandle == nil else { return }
        state = .signedOut
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let uid = user?.uid
            let email = user?.email
            let name = user?.displayName
            MainActor.assumeIsolated {
                self?.authChanged(uid: uid, email: email, name: name)
            }
        }
    }

    // MARK: Sign in and out

    func signInWithGoogle() async {
        errorMessage = nil
        guard let presenter = Self.topViewController() else { return }
        do {
            state = .working("Signing in\u{2026}")
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            guard let idToken = result.user.idToken?.tokenString else {
                throw URLError(.userAuthenticationRequired)
            }
            let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: result.user.accessToken.tokenString)
            _ = try await Auth.auth().signIn(with: credential)
            // authChanged picks it up from here.
        } catch {
            state = .signedOut
            if let signInError = error as? GIDSignInError, signInError.code == .canceled { return }
            errorMessage = error.localizedDescription
            debugLog(.error, "Google sign-in failed: \(error.localizedDescription)")
        }
    }

    func handle(url: URL) {
        _ = GIDSignIn.sharedInstance.handle(url)
    }

    /// Signs out and removes your cards and data key from this iPhone. They stay in your account.
    func signOut() {
        cardSync?.stop()
        cardSync = nil
        store?.sync = nil
        txnSync?.stop()
        txnSync = nil
        transactions?.sync = nil
        transactions?.wipe()
        benefitSync?.stop()
        benefitSync = nil
        benefitStore?.sync = nil
        benefitStore?.wipe()
        try? Auth.auth().signOut()
        GIDSignIn.sharedInstance.signOut()
        store?.wipe()
        profile = nil
        skippedSignIn = false
        syncStatus = .off
        state = .signedOut
        debugLog(.sync, "Signed out; local data wiped")
    }

    private func authChanged(uid: String?, email: String?, name: String?) {
        self.email = email
        displayName = name
        guard let uid else {
            if state != .unavailable { state = .signedOut }
            return
        }
        Task { await loadProfile(uid: uid) }
    }

    // MARK: Profile and vault

    private var uid: String? { Auth.auth().currentUser?.uid }

    private func profileRef(_ uid: String) -> DocumentReference {
        Firestore.firestore().collection("users").document(uid)
    }

    private func loadProfile(uid: String) async {
        state = .working("Opening your vault\u{2026}")
        do {
            let snapshot = try await profileRef(uid).getDocument()
            var profile = (try? snapshot.data(as: Profile.self)) ?? Profile(createdAt: .now)
            profile.email = email
            profile.displayName = displayName
            profile.lastSeenAt = .now
            self.profile = profile
            try profileRef(uid).setData(from: profile, merge: true)

            guard let vault = profile.vault else {
                state = .needsVaultSetup
                return
            }
            if store?.crypto?.keyID == vault.keyID {
                startSync(uid: uid)
            } else {
                state = .needsVaultUnlock
            }
        } catch {
            errorMessage = "Couldn't reach Firestore: \(error.localizedDescription)"
            debugLog(.error, errorMessage ?? "")
            state = .signedOut
        }
    }

    /// First sign-in: protect this phone's data key with a passphrase and store only the wrapped key.
    func createVault(passphrase: String) async {
        guard let uid, let keyData = store?.crypto?.keyData else { return }
        errorMessage = nil
        state = .working("Securing your vault\u{2026}")
        do {
            let wrapped = try await Task.detached { try VaultKey.wrap(keyData, passphrase: passphrase) }.value
            profile?.vault = wrapped
            if let profile { try profileRef(uid).setData(from: profile, merge: true) }
            startSync(uid: uid)
        } catch {
            errorMessage = error.localizedDescription
            debugLog(.error, "Vault setup failed: \(error.localizedDescription)")
            state = .needsVaultSetup
        }
    }

    /// New phone: unwrap the data key with your passphrase, re-encrypt any local cards with it, then sync.
    func unlockVault(passphrase: String) async {
        guard let uid, let wrapped = profile?.vault, let store else { return }
        errorMessage = nil
        state = .working("Unlocking your vault\u{2026}")
        do {
            let keyData = try await Task.detached { try VaultKey.unwrap(wrapped, passphrase: passphrase) }.value
            let old = store.crypto
            let new = try CryptoService.install(keyData: keyData)
            try store.adopt(new)
            if let old { try transactions?.adopt(old: old, new: new) }
            startSync(uid: uid)
        } catch VaultKey.Failure.wrongPassphrase {
            errorMessage = "That passphrase didn't open your vault."
            debugLog(.sync, "Vault unlock: wrong passphrase")
            state = .needsVaultUnlock
        } catch {
            errorMessage = error.localizedDescription
            debugLog(.error, "Vault unlock failed: \(error.localizedDescription)")
            state = .needsVaultUnlock
        }
    }

    private func startSync(uid: String) {
        guard let store else { return }
        let sync = FirestoreCardSync(uid: uid, store: store)
        sync.onStatus = { [weak self] status in
            self?.syncStatus = status
            if case .failed(let message) = status { debugLog(.error, "Card sync: \(message)") }
        }
        store.sync = sync
        cardSync = sync
        sync.start()
        if let transactions {
            let tSync = FirestoreTransactionSync(uid: uid, store: transactions)
            transactions.sync = tSync
            txnSync = tSync
            tSync.start()
        }
        if let benefitStore {
            let bSync = FirestoreBenefitSync(uid: uid, store: benefitStore)
            benefitStore.sync = bSync
            benefitSync = bSync
            bSync.start()
        }
        state = .ready
        debugLog(.sync, "Vault open; syncing cards, transactions and benefits")
    }

    /// Pushes every local card again (the listener already keeps things in step; this is the manual nudge).
    func syncNow() {
        guard let store, let cardSync else { return }
        syncStatus = .uploading
        cardSync.upsert(store.cards)
        cardSync.start()
    }

    // MARK: Helpers

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
