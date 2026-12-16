import SwiftUI

/// Create your vault passphrase (first sign-in) or enter it (new iPhone).
struct VaultPassphraseView: View {
    enum Mode { case create, unlock }
    let mode: Mode

    @Environment(CloudAccount.self) private var account
    @State private var passphrase = ""
    @State private var confirm = ""
    @State private var understood = false
    @FocusState private var focused: Bool

    private var canSubmit: Bool {
        switch mode {
        case .create:
            passphrase.count >= VaultKey.minimumPassphraseLength && passphrase == confirm && understood
        case .unlock:
            !passphrase.isEmpty
        }
    }

    var body: some View {
        ZStack {
            AmbientBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: mode == .create ? "key.horizontal.fill" : "lock.open.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 72, height: 72)
                        .glassEffect(.regular, in: .circle)
                        .padding(.top, 40)
                    Text(mode == .create ? "Create your vault passphrase" : "Enter your vault passphrase")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.ink)
                    Text(mode == .create
                         ? "It locks the key that encrypts your cards in the cloud. You'll need it once on each new iPhone. It's different from your 6-digit app PIN."
                         : "Your cards are in your account. Enter the passphrase you chose on your first iPhone to decrypt them here.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink2)

                    GlassPanel {
                        VStack(spacing: 12) {
                            SecureField("Passphrase (at least \(VaultKey.minimumPassphraseLength) characters)", text: $passphrase)
                                .textContentType(mode == .create ? .newPassword : .password)
                                .focused($focused)
                            if mode == .create {
                                Divider().overlay(Theme.separator)
                                SecureField("Type it again", text: $confirm)
                                    .textContentType(.newPassword)
                            }
                        }
                    }

                    if mode == .create {
                        Toggle(isOn: $understood) {
                            Text("I understand nobody can recover this passphrase. If I forget it, cards in the cloud can't be decrypted on a new phone.")
                                .font(.footnote)
                                .foregroundStyle(Theme.ink2)
                        }
                        if !confirm.isEmpty && confirm != passphrase {
                            Text("The two passphrases don't match.")
                                .font(.footnote)
                                .foregroundStyle(Theme.warning)
                        }
                    }

                    if let error = account.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(Theme.due)
                    }

                    Button {
                        Task {
                            if mode == .create {
                                await account.createVault(passphrase: passphrase)
                            } else {
                                await account.unlockVault(passphrase: passphrase)
                            }
                        }
                    } label: {
                        Text(mode == .create ? "Create vault" : "Unlock vault")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(!canSubmit)

                    Button("Use a different Google account") { account.signOut() }
                        .font(.footnote.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .padding(Theme.screenPadding)
            }
        }
        .onAppear { focused = true }
    }
}
