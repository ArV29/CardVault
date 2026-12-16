import Foundation
import LocalAuthentication
import SwiftUI

/// How long the app may sit in the background before it asks for Face ID or the PIN again.
enum AutoLock: Int, CaseIterable, Identifiable, Sendable {
    case immediately = 0
    case oneMinute = 60
    case fiveMinutes = 300

    var id: Int { rawValue }
    var label: String {
        switch self {
        case .immediately: "Immediately"
        case .oneMinute: "After 1 minute"
        case .fiveMinutes: "After 5 minutes"
        }
    }
}

/// Owns the lock state: first-run PIN setup, Face ID, PIN entry with back-off, and auto-lock.
@MainActor
@Observable
final class AppLock {
    enum State: Equatable {
        case needsSetup
        case locked
        case unlocked
    }

    private enum Key {
        static let pin = "lock.pin"
        static let failures = "lock.failures"
        static let lockedUntil = "lock.lockedUntil"
        static let biometrics = "lock.biometrics"
        static let autoLock = "lock.autoLock"
    }

    private(set) var state: State
    private(set) var failedAttempts: Int
    private(set) var lockedUntil: Date?
    private var backgroundedAt: Date?
    private let defaults: UserDefaults

    var useBiometrics: Bool {
        didSet { defaults.set(useBiometrics, forKey: Key.biometrics) }
    }
    var autoLock: AutoLock {
        didSet { defaults.set(autoLock.rawValue, forKey: Key.autoLock) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let hasPIN = (try? Keychain.read(Key.pin)) != nil
        state = hasPIN ? .locked : .needsSetup
        failedAttempts = defaults.integer(forKey: Key.failures)
        lockedUntil = defaults.object(forKey: Key.lockedUntil) as? Date
        useBiometrics = defaults.object(forKey: Key.biometrics) as? Bool ?? true
        autoLock = AutoLock(rawValue: defaults.integer(forKey: Key.autoLock)) ?? .immediately
    }

    // MARK: Biometrics

    /// "Face ID", "Touch ID", or nil when the phone has no enrolled biometrics.
    var biometryName: String? {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return nil }
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return nil
        }
    }

    var canUseBiometrics: Bool { useBiometrics && biometryName != nil && state == .locked }

    func unlockWithBiometrics() async {
        guard canUseBiometrics else { return }
        let context = LAContext()
        context.localizedFallbackTitle = "Use PIN"
        do {
            let ok = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "Unlock your cards"
            )
            if ok { didUnlock() }
        } catch {
            // Cancelled or failed: the PIN pad stays up.
        }
    }

    // MARK: PIN

    func setPIN(_ pin: String) throws {
        precondition(PINHasher.isWellFormed(pin))
        let record = PINHasher.makeRecord(pin: pin)
        try Keychain.write(try JSONEncoder().encode(record), for: Key.pin)
        didUnlock()
    }

    func verifyCurrentPIN(_ pin: String) -> Bool {
        guard let data = try? Keychain.read(Key.pin),
              let record = try? JSONDecoder().decode(PINRecord.self, from: data) else { return false }
        return PINHasher.verify(pin: pin, against: record)
    }

    /// Seconds left before another PIN try is allowed, or 0.
    func waitRemaining(at now: Date = .now) -> Int {
        guard let lockedUntil, lockedUntil > now else { return 0 }
        return Int(lockedUntil.timeIntervalSince(now).rounded(.up))
    }

    /// Returns true when the PIN matched.
    @discardableResult
    func unlock(with pin: String) -> Bool {
        guard waitRemaining() == 0 else { return false }
        if verifyCurrentPIN(pin) {
            didUnlock()
            return true
        }
        failedAttempts += 1
        defaults.set(failedAttempts, forKey: Key.failures)
        debugLog(.lock, "Wrong PIN (\(failedAttempts) in a row)")
        let delay = Self.backoff(afterFailures: failedAttempts)
        if delay > 0 {
            lockedUntil = Date.now.addingTimeInterval(delay)
            defaults.set(lockedUntil, forKey: Key.lockedUntil)
        }
        return false
    }

    /// No wait for the first 4 misses, then 30 s, 1 min, 5 min, then 15 min each time.
    nonisolated static func backoff(afterFailures count: Int) -> TimeInterval {
        switch count {
        case ..<5: 0
        case 5: 30
        case 6: 60
        case 7: 300
        default: 900
        }
    }

    func lock() {
        if state == .unlocked { state = .locked }
    }

    private func didUnlock() {
        failedAttempts = 0
        lockedUntil = nil
        defaults.removeObject(forKey: Key.failures)
        defaults.removeObject(forKey: Key.lockedUntil)
        state = .unlocked
    }

    // MARK: Scene changes

    func sceneChanged(to phase: ScenePhase) {
        switch phase {
        case .background:
            backgroundedAt = .now
            if autoLock == .immediately { lock() }
        case .active:
            if let backgroundedAt, Date.now.timeIntervalSince(backgroundedAt) >= Double(autoLock.rawValue) {
                lock()
            }
            backgroundedAt = nil
        default:
            break
        }
    }
}
