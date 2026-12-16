# CardVault

A personal credit card manager for iPhone (iOS 26+), built with SwiftUI and Liquid Glass.
Built without a Mac and without a paid Apple Developer account: GitHub Actions compiles the app,
and Sideloadly installs it on your iPhone with a free Apple ID.

## Status

All planned phases are in: PIN + Face ID vault, card wallet with custom designs, scanning, Firebase sync
with Google sign-in, bill payments over UPI, spend analytics, benefits, Gmail alerts and statements,
diagnostics and UI tests. See `docs/BUILD_LOG.md` for what each phase added.

## Repository layout

| Path | What it is |
| --- | --- |
| `project.yml` | XcodeGen spec. The `.xcodeproj` is generated in CI and never committed. |
| `CardVault/` | App sources: `App`, `DesignSystem`, `Models`, `Core`, `Features`, `Resources`. |
| `CardVault/Resources/cards.json` | Card catalog: designs, product links, benefits. |
| `CardVaultTests/` | Unit tests (Swift Testing). |
| `CardVaultUITests/` | UI tests (XCTest) that drive the app in the simulator from an empty vault. |
| `.github/workflows/ios.yml` | Builds, tests and packages `CardVault-unsigned.ipa`. |
| `bridge/` | Google Apps Script Gmail bridge, with Node tests. See `bridge/README.md`. |

## One-time setup on Windows

1. Install **Git for Windows** and **VS Code** (optional: the Swift extension for syntax highlighting).
2. Install **Apple Devices** from the Microsoft Store (or iTunes from apple.com, not the Store build) so Windows can talk to the iPhone.
3. Install **Sideloadly** from https://sideloadly.io.
4. On the iPhone: Settings → Privacy & Security → **Developer Mode** → On, then restart.
   (The toggle appears after the iPhone has been connected to a computer once, or after the first sideload attempt.)

## Getting a build onto the iPhone

1. Push to `main` (or run the **iOS build** workflow by hand from the Actions tab).
2. When the run is green, open it and download the **CardVault-unsigned-ipa** artifact. Unzip it to get `CardVault-unsigned.ipa`.
3. Plug in the iPhone, open Sideloadly, drag the `.ipa` in, enter your Apple ID, press **Start**.
4. On the iPhone: Settings → General → VPN & Device Management → your Apple ID → **Trust**.
5. A free Apple ID signature lasts **7 days**. See below to keep it refreshed.

## Keeping the 7-day signature alive

A free Apple ID signs apps for 7 days. After that the app won't open until it's signed again; nothing in it is lost.

**Automatic (recommended)**
1. In Sideloadly, open **Advanced options** before pressing Start and tick **Enable automatic refresh**
   (Sideloadly keeps your Apple ID session for this). Install once more so the refresh is registered.
2. Leave Sideloadly's daemon running: right-click its tray icon and keep **Run at startup** on.
3. Keep the iPhone and PC on the same Wi-Fi, and turn on **Show this iPhone when on Wi-Fi** in Apple Devices
   (or iTunes) once while the phone is plugged in. Sideloadly then re-signs every few days without a cable.

**If it lapses**
- The app shows "Unable to verify" or just closes. Plug in the phone and install the same `.ipa` again with
  Sideloadly using the **same Apple ID**. Your cards, PIN and settings stay, because the bundle ID doesn't change.
- Installing with a **different** Apple ID changes the app's identity: the Keychain (PIN and data key) won't carry
  over. Your cards come back from Firestore after signing in and entering your vault passphrase.

**Limits of a free Apple ID**: at most 3 sideloaded apps at once, and 10 app IDs per 7 days. Re-installing
CardVault reuses its app ID, so routine refreshes don't use these up.

## Building on a Mac

The cloud build stays the default, but the project opens in Xcode as-is:

1. Install **Xcode 26** from the Mac App Store and open it once to finish setup.
2. `brew install xcodegen`. Put `GoogleService-Info.plist` in `CardVault/` (from the Firebase console; git-ignored), then run `./scripts/firebase-config.sh` and `xcodegen generate` (re-run generate whenever files are added or `project.yml` changes).
3. Open `CardVault.xcodeproj`, pick a simulator, and press Run. Tests: Product → Test.
4. To run on your iPhone: Xcode → Settings → Accounts → add your Apple ID (free). Select the CardVault target → Signing & Capabilities → Team: your Personal Team. Plug in the iPhone and press Run. Free signing still lasts 7 days, but re-installing from Xcode takes one click.

## Firebase (phase 3)

- Project `cardvault-715fb`: Authentication with Google, Cloud Firestore in asia-south1, iOS app `dev.cardvault.app`.
- CI reads the config from the `GOOGLE_SERVICE_INFO_PLIST` repository secret (the plist's text, or its base64).
- Security rules live in `firebase/firestore.rules`: paste them into Firestore → Rules and Publish.

## Secrets

`GoogleService-Info.plist`, `.clasp.json` and `.env` are git-ignored. Never commit them.
