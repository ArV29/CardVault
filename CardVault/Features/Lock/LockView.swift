import SwiftUI

/// Full-screen lock: first-run PIN setup, or Face ID with the PIN pad as fallback.
struct LockView: View {
    @Environment(AppLock.self) private var lock

    @State private var entry = ""
    @State private var firstPIN: String?
    @State private var message: String?
    @State private var shake = 0
    @State private var wait = 0

    private var isSetup: Bool { lock.state == .needsSetup }

    private var title: String {
        if isSetup { return firstPIN == nil ? "Create a 6-digit PIN" : "Enter it again" }
        return "Enter your PIN"
    }

    private var subtitle: String {
        if let message { return message }
        if wait > 0 { return "Too many tries. Try again in \(wait) s." }
        if isSetup { return "You'll use it when Face ID isn't available." }
        return lock.biometryName.map { "Or use \($0)" } ?? "Your cards are locked"
    }

    private var biometrySymbol: String? {
        guard !isSetup, lock.canUseBiometrics else { return nil }
        return lock.biometryName == "Touch ID" ? "touchid" : "faceid"
    }

    var body: some View {
        ZStack {
            AmbientBackground()
            VStack(spacing: 28) {
                Spacer(minLength: 20)
                Image(systemName: isSetup ? "lock.badge.plus" : "lock.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 76, height: 76)
                    .glassEffect(.regular, in: .circle)
                    .contentTransition(.symbolEffect(.replace))
                VStack(spacing: 6) {
                    Text(title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.ink)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(message == nil ? Theme.ink2 : Theme.due)
                        .multilineTextAlignment(.center)
                }
                .animation(.default, value: title)
                PINPad(
                    entry: $entry,
                    shake: shake,
                    disabled: wait > 0,
                    biometrySymbol: biometrySymbol,
                    onBiometrics: { Task { await lock.unlockWithBiometrics() } },
                    onComplete: submit
                )
                Spacer(minLength: 20)
            }
            .padding(Theme.screenPadding)
        }
        .task {
            if !isSetup { await lock.unlockWithBiometrics() }
        }
        .task(id: wait > 0) {
            // Count down the back-off timer.
            wait = lock.waitRemaining()
            while wait > 0 {
                try? await Task.sleep(for: .seconds(1))
                wait = lock.waitRemaining()
            }
        }
        .sensoryFeedback(.error, trigger: shake)
    }

    private func submit(_ pin: String) {
        message = nil
        if isSetup {
            if let firstPIN {
                if firstPIN == pin {
                    do {
                        try lock.setPIN(pin)
                    } catch {
                        self.firstPIN = nil
                        debugLog(.error, "Couldn't save the PIN: \(error)")
                        reject("Couldn't save your PIN in the Keychain. Try again.")
                    }
                } else {
                    self.firstPIN = nil
                    reject("The PINs didn't match. Start again.")
                }
            } else {
                firstPIN = pin
                entry = ""
            }
            return
        }
        if !lock.unlock(with: pin) {
            wait = lock.waitRemaining()
            let left = max(0, 5 - lock.failedAttempts)
            reject(wait > 0 ? nil : "Wrong PIN. \(left) more \(left == 1 ? "try" : "tries") before a wait.")
        }
    }

    private func reject(_ text: String?) {
        message = text
        shake += 1
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            entry = ""
        }
    }
}

/// Shown over the app while it's in the app switcher, so card details never appear in the snapshot.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Image(systemName: "lock.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Theme.ink2)
        }
        .ignoresSafeArea()
    }
}
