import SwiftUI

/// Check the current PIN, then set a new one twice.
struct ChangePINView: View {
    @Environment(AppLock.self) private var lock
    @Environment(\.dismiss) private var dismiss

    private enum Step { case current, new, confirm }

    @State private var step = Step.current
    @State private var entry = ""
    @State private var newPIN = ""
    @State private var message: String?
    @State private var shake = 0

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 6) {
                Text(title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Text(message ?? " ")
                    .font(.subheadline)
                    .foregroundStyle(Theme.due)
            }
            PINPad(entry: $entry, shake: shake, onComplete: submit)
        }
        .padding(Theme.screenPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { AmbientBackground() }
        .navigationTitle("Change PIN")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var title: String {
        switch step {
        case .current: "Enter your current PIN"
        case .new: "Enter a new PIN"
        case .confirm: "Enter the new PIN again"
        }
    }

    private func submit(_ pin: String) {
        message = nil
        switch step {
        case .current:
            if lock.verifyCurrentPIN(pin) { step = .new; entry = "" } else { fail("Wrong PIN") }
        case .new:
            newPIN = pin
            step = .confirm
            entry = ""
        case .confirm:
            if pin == newPIN {
                try? lock.setPIN(pin)
                dismiss()
            } else {
                step = .new
                fail("The PINs didn't match. Try again.")
            }
        }
    }

    private func fail(_ text: String) {
        message = text
        shake += 1
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            entry = ""
        }
    }
}
