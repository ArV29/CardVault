import SwiftUI

/// First screen after unlocking on a fresh install: sign in with Google so your cards sync.
struct SignInView: View {
    @Environment(CloudAccount.self) private var account

    var body: some View {
        ZStack {
            AmbientBackground()
            VStack(spacing: 22) {
                Spacer()
                Image(systemName: "creditcard.and.123")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 92, height: 92)
                    .glassEffect(.regular, in: .circle)
                VStack(spacing: 8) {
                    Text("CardVault")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(Theme.ink)
                    Text("Sign in to keep your cards in your own encrypted cloud vault and on every iPhone you use.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink2)
                        .multilineTextAlignment(.center)
                }
                Spacer()
                if let error = account.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Theme.due)
                        .multilineTextAlignment(.center)
                }
                Button {
                    Task { await account.signInWithGoogle() }
                } label: {
                    Label("Continue with Google", systemImage: "person.crop.circle.fill")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                Button("Not now, keep cards on this iPhone only") {
                    account.skippedSignIn = true
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.ink2)
                Text("Card numbers, CVVs and PINs are encrypted on the phone before they're uploaded. Google and Firebase only ever see the encrypted form.")
                    .font(.caption2)
                    .foregroundStyle(Theme.ink3)
                    .multilineTextAlignment(.center)
            }
            .padding(Theme.screenPadding)
            .padding(.bottom, 12)
        }
    }
}

/// A full-screen spinner while signing in or opening the vault.
struct WorkingView: View {
    let message: String

    var body: some View {
        ZStack {
            AmbientBackground()
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text(message)
                    .font(.headline)
                    .foregroundStyle(Theme.ink2)
            }
        }
    }
}
