import SwiftUI

/// Six dots plus a glass number pad. Calls `onComplete` when six digits are entered.
struct PINPad: View {
    @Binding var entry: String
    var shake: Int = 0
    var disabled = false
    var biometrySymbol: String?
    var onBiometrics: (() -> Void)?
    let onComplete: (String) -> Void

    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9"]

    var body: some View {
        VStack(spacing: 34) {
            HStack(spacing: 18) {
                ForEach(0..<PINHasher.pinLength, id: \.self) { i in
                    Circle()
                        .fill(i < entry.count ? Theme.ink : .clear)
                        .overlay { Circle().strokeBorder(Theme.ink.opacity(0.6), lineWidth: 1.5) }
                        .frame(width: 14, height: 14)
                        .scaleEffect(i < entry.count ? 1.1 : 1)
                        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: entry.count)
                }
            }
            .keyframeAnimator(initialValue: 0.0, trigger: shake) { content, x in
                content.offset(x: x)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(-14.0, duration: 0.06)
                    LinearKeyframe(12.0, duration: 0.06)
                    LinearKeyframe(-9.0, duration: 0.06)
                    LinearKeyframe(6.0, duration: 0.06)
                    LinearKeyframe(-3.0, duration: 0.06)
                    LinearKeyframe(0.0, duration: 0.06)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("\(entry.count) of \(PINHasher.pinLength) digits entered")

            Grid(horizontalSpacing: 26, verticalSpacing: 18) {
                ForEach(0..<3) { row in
                    GridRow {
                        ForEach(0..<3) { col in
                            digit(keys[row * 3 + col])
                        }
                    }
                }
                GridRow {
                    if let biometrySymbol, let onBiometrics {
                        Button(action: onBiometrics) {
                            Image(systemName: biometrySymbol)
                                .font(.system(size: 28, weight: .regular))
                                .frame(width: 78, height: 78)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Unlock with biometrics")
                    } else {
                        Color.clear.frame(width: 78, height: 78)
                    }
                    digit("0")
                    Button {
                        if !entry.isEmpty { entry.removeLast() }
                    } label: {
                        Image(systemName: "delete.left")
                            .font(.system(size: 24, weight: .regular))
                            .frame(width: 78, height: 78)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete")
                    .opacity(entry.isEmpty ? 0.3 : 1)
                }
            }
            .foregroundStyle(Theme.ink)
            .disabled(disabled)
            .opacity(disabled ? 0.4 : 1)
        }
        .sensoryFeedback(.selection, trigger: entry)
    }

    private func digit(_ d: String) -> some View {
        Button {
            guard entry.count < PINHasher.pinLength else { return }
            entry.append(d)
            if entry.count == PINHasher.pinLength {
                let pin = entry
                onComplete(pin)
            }
        } label: {
            Text(d)
                .font(.system(size: 32, weight: .regular, design: .rounded))
                .frame(width: 78, height: 78)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
    }
}
