# CardVault

A personal credit card manager for iPhone (iOS 26+), built with SwiftUI and Liquid Glass.
Built without a Mac and without a paid Apple Developer account: GitHub Actions compiles the app,
and Sideloadly installs it on your iPhone with a free Apple ID.

## Status

Phase 0: project skeleton, theme, card art for the 11 catalog cards, Wallet / Spends / Pay / Perks tabs.
Later phases (vault + Face ID, Firebase sync, Google sign-in, Gmail bridge, scanning, analytics, payments)
follow the plan in the project doc.

## Repository layout

| Path | What it is |
| --- | --- |
| `project.yml` | XcodeGen spec. The `.xcodeproj` is generated in CI and never committed. |
| `CardVault/` | App sources: `App`, `DesignSystem`, `Models`, `Core`, `Features`, `Resources`. |
| `CardVault/Resources/cards.json` | Card catalog: designs, product links, benefits. |
| `CardVaultTests/` | Unit tests (Swift Testing). |
| `.github/workflows/ios.yml` | Builds, tests and packages `CardVault-unsigned.ipa`. |
| `bridge/` | Google Apps Script Gmail bridge (phase 6). |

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
5. A free Apple ID signature lasts **7 days**. Re-run Sideloadly before it expires (Sideloadly can auto-refresh when the PC and phone share Wi-Fi). Data in the app is kept across re-signs.

## Secrets

`GoogleService-Info.plist`, `.clasp.json` and `.env` are git-ignored. Never commit them.
