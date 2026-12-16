import Foundation
import Testing
@testable import CardVault

struct PINHasherTests {
    @Test func verifiesTheRightPINOnly() {
        let record = PINHasher.makeRecord(pin: "246810", rounds: 1_000)
        #expect(PINHasher.verify(pin: "246810", against: record))
        #expect(!PINHasher.verify(pin: "246811", against: record))
    }

    @Test func saltMakesEachRecordDifferent() {
        let a = PINHasher.makeRecord(pin: "123456", rounds: 1_000)
        let b = PINHasher.makeRecord(pin: "123456", rounds: 1_000)
        #expect(a.salt != b.salt)
        #expect(a.hash != b.hash)
    }

    @Test func derivationIsDeterministic() {
        let salt = Data(repeating: 7, count: 16)
        #expect(PINHasher.derive(pin: "000000", salt: salt, rounds: 1_000) == PINHasher.derive(pin: "000000", salt: salt, rounds: 1_000))
        #expect(PINHasher.derive(pin: "000000", salt: salt, rounds: 1_000).count == 32)
    }

    @Test func wellFormedPINs() {
        #expect(PINHasher.isWellFormed("012345"))
        #expect(!PINHasher.isWellFormed("12345"))
        #expect(!PINHasher.isWellFormed("12a456"))
    }

    @Test func backoffGrows() {
        #expect(AppLock.backoff(afterFailures: 4) == 0)
        #expect(AppLock.backoff(afterFailures: 5) == 30)
        #expect(AppLock.backoff(afterFailures: 7) == 300)
        #expect(AppLock.backoff(afterFailures: 12) == 900)
    }
}
