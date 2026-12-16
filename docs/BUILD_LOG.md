# Build log

What was built, the commands that ran, and why. Newest first.

## Phase 2: your cards, encrypted (2026-12-16)

- `Core/Security/CryptoService.swift`: AES-256-GCM via CryptoKit. A random 256-bit data key is created once and kept in the Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`). GCM also detects tampering.
- `Models/Card.swift`: plain fields (issuer, network, last 4, expiry, design, billing days) so the wallet can draw cards without decrypting; `CardSecrets` (number, CVV, PIN, name, extra fields) sealed as one blob.
- `Models/CardStore.swift`: JSON file in Application Support, written with `.completeFileProtectionUnlessOpen`. A plain file because Firestore replaces it in phase 3.
- Screens: `CardFormView` (catalog or other card, live preview, checksum hint, extra fields), `CardDetailView` (full number, flip for CVV, tap-to-copy local-only for 60 s, edit, delete), wallet stack and All cards on real cards.
- Tests: crypto round-trip, wrong key fails, tampered box rejected, saved file holds no plaintext number or PIN, edit and delete.
- Commands: `git commit`, `git push`; CI run 49863555173 green.

## Phase 1: app lock

- `AppLock`: first-run 6-digit PIN, Face ID via `LAContext.evaluatePolicy`, back-off after 5 wrong tries (30 s, 1 min, 5 min, 15 min), auto-lock on background, privacy cover in the app switcher.
- PIN stored only as salted PBKDF2-HMAC-SHA256 (210,000 rounds) in the Keychain.
- CI run 49861843613 green, 10 tests.

## Phase 0: setup

- XcodeGen `project.yml`, SwiftUI app with four tabs, card art, `cards.json` for 11 cards.
- CI: `macos-26` jobs stayed queued with no runner; a check workflow showed `macos-15` starts at once and ships Xcode 26.2, so CI uses `macos-15` + `sudo xcode-select -s /Applications/Xcode_26.2.app`.
- CI run 49859496536 green, 5 tests.
