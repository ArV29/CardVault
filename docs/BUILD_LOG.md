# Build log

What was built, the commands that ran, and why. Newest first.

## Phase 11: polish

- **Diagnostics** (`Core/DebugLog.swift`, `Features/Settings/DiagnosticsView.swift`): last 500 events in
  `vault/debug-log.json`, written at most once a second. Logged: launch, wrong PIN count, vault open,
  sign-out, sync failures, Gmail runs and their summary. Never numbers, merchants or secrets.
  Settings → About → Diagnostics, with a filter, Copy and Clear.
- **VoiceOver**: card art reads "Bank Card, Visa card, ending 1 2 3 4, expires 08/29"; donut slices and
  monthly bars read their category or month and amount; limit panel, legend rows, Pay rows and Total due
  read as single elements.
- **UI tests** (`CardVaultUITests`): fresh vault → PIN twice → skip sign-in → all tabs; add an "Other card"
  by hand and check it appears; wrong PIN rejected, right PIN unlocks after relaunch. The app wipes itself
  only when launched with `-uiTestingReset` **on the simulator** (`#if targetEnvironment(simulator)`).
  Stores are now created in `CardVaultApp.init` after that reset.
- CI also runs `node bridge/test.js`.
- Getting UI tests green took three CI runs:
  1. All 3 failed after the PIN: tests were built with `CODE_SIGNING_ALLOWED=NO`, and an unsigned simulator
     app can't use the Keychain, so the PIN never saved. Test builds are now ad-hoc signed
     (`CODE_SIGN_IDENTITY=-`); the iPhone build stays unsigned for Sideloadly. LockView now shows an
     error if the PIN can't be saved instead of silently ignoring it.
  2. Add-card test: "Add card" matched two buttons (toolbar and empty state); fixed with `.firstMatch`.
     CI now keeps the full test trace, and uploads the result bundle when tests fail.
  3. Green: 67 unit tests + 3 UI tests (run 49883535596).
- README: keeping Sideloadly's 7-day signature refreshed, and what survives if it lapses.

## Phases 6 and 7: statements and transactions from Gmail

**Bridge (`bridge/Code.gs`)**: a Google Apps Script web app the user deploys in their own account.
`setup()` makes a random secret and stores it in Script Properties. `doPost` checks the secret and
runs one of `ping`, `transactions`, `statements`. `parseAlert` is a set of plain regexes (amount after
INR/Rs./₹, last 4 after "ending"/XX, merchant after "at"/"Info:"/"Merchant Name:", credit words) that
skips OTPs, offers and statement emails. `node bridge/test.js`: 13 checks across HDFC, ICICI, SBI, Axis,
HSBC, Amex and IDFC formats.

**App**
- `Core/Gmail/GmailBridge.swift`: config in the Keychain (only `https://script.google.com/macros/s/…/exec`
  URLs accepted), POST client (follows Apps Script's redirect), `GmailMatcher` (last 4, bank breaks ties).
- `Core/Gmail/GmailSync.swift`: pulls alerts and statements past a time cursor, runs on launch at most hourly.
  A locked PDF holds the statement cursor back so it's retried after you add the password.
- `Core/Gmail/StatementPDF.swift` (PDFKit unlock + text) and `StatementText.swift` (total, minimum,
  due date, statement date; handles "Label: value" and table layouts by pairing runs of labels with
  runs of values).
- `TransactionStore.importAlerts`: key `gmail:<message id>`, also skips a twin of a CSV row.
- `Card.statement`, `Card.amountDue`, `CardSecrets.statementPassword`.
- UI: Settings → Gmail page, statement password on the card form, Wallet total due, Pay list amounts,
  Pay sheet "Due" / "Min" chips with the amount prefilled, "Pull from Gmail" in Spends.

Tests: `GmailTests.swift` (statement layouts, credit balance, response decoding, URL check, matcher,
import de-duplication, amount due after payment).

## Phase 10: card benefits (2026-12-16)

- `Models/Benefit.swift`, `Models/BenefitStore.swift`, `Cloud/FirestoreBenefitSync.swift`: benefits per card with kind, title, detail, source link, as-of date and origin; synced to `users/{uid}/benefits`.
- `Core/Benefits/PageText.swift`: strips scripts, styles, nav and footer from the product page, keeps lines with benefit keywords (and the next line when it has a number), within 9,000 characters for the on-device model.
- `Core/Benefits/BenefitExtractor.swift`: `LanguageModelSession` from Apple's Foundation Models with a `@Generable` `BenefitDraftList`, so the model returns typed benefits instead of free text. Runs on the iPhone only.
- Perks tab on your own cards, `BenefitRefreshView` to review suggestions, `BenefitEditView` for your own.
- A test caught that the "next line" rule kept unrelated lines; tightened before the build. Run 49874289426 green.

## Phase 8: spend analyzer (2026-12-16)

- `Models/Transaction.swift`: card id, date, amount (spends positive, refunds and payments negative), category, merchant sealed with the data key, source, de-dupe key. 13 categories with symbol and colour.
- `Core/Spends/Categorizer.swift`: keyword rules (Swiggy is Food, BPCL is Fuel, Uber is Travel, and so on); you can override any transaction by long-pressing it.
- `Core/Spends/StatementCSV.swift`: RFC 4180 CSV reader; finds Date, Description and either Debit/Credit or Amount (+ Dr/Cr) columns; 14 date formats.
- `Core/Spends/SpendAnalyzer.swift`: by category, monthly with empty months, top merchants with normalised names, limit used since the last statement date.
- `Models/TransactionStore.swift` + `Cloud/FirestoreTransactionSync.swift`: local file plus `users/{uid}/transactions`, batched in 400s.
- Spends tab: Swift Charts `SectorMark` donut with `chartAngleSelection`, `BarMark` months, limit bar, top merchants, recent list.
- First CI run failed: `missing argument for parameter 'from'` because the new `Transaction` model hid SwiftUI's `Transaction`; now `SwiftUI.Transaction()`. Run 49872759780 green.

## Phase 9: bill payments and due reminders (2026-12-16)

- `Core/Payments/PaymentLinks.swift`: NPCI intent `upi://pay?pa=&pn=&am=&cu=INR&tn=`, app schemes `tez://upi/pay`, `phonepe://pay`, `paytmmp://pay`; bank pay pages for SBI (BillDesk), ICICI, IndusInd (BillDesk) and HDFC.
- `Core/Payments/UPITemplates.swift`: bill-payment UPI IDs. Checked on the banks' own pages: ICICI `ccpay.<mobile><last4>@icici`, AU `AUCC.<mobile><last4>@AUBANK`, IDFC `<16 digits>.cc@idfcbank`, Amex `AEBC<15 digits>@SC`. Axis `CC.91<mobile><last4>@axisbank` from RedeemApp/cc-billpay-upi-id, marked unconfirmed. That repo's ICICI and AU formats were out of date; SBI left out (reported not working).
- `Core/Payments/DueDates.swift`: next and previous due date (day 31 clamps to month end), days left, paid this cycle.
- `Core/Payments/DueReminders.swift`: local notifications 5 days and 1 day before, 9 AM, rescheduled whenever cards change.
- Pay tab and `PaySheet`: amount, installed UPI apps only (`canOpenURL`), bank page in `SFSafariViewController`, copy number, and "Did the payment go through?" on return because UPI apps don't report results to iOS apps.
- CI run 49869490381 green, 42 tests.

## Phase 3: Google sign-in and Firestore sync (2026-12-16)

- Packages: firebase-ios-sdk 13.3 (FirebaseAuth, FirebaseFirestore), GoogleSignIn-iOS 10.1.
- Config: CI writes `GoogleService-Info.plist` from the `GOOGLE_SERVICE_INFO_PLIST` secret, `scripts/firebase-config.sh` puts `REVERSED_CLIENT_ID` into `Config/Secrets.xcconfig` for the Google URL scheme. No secret means a local-only build.
- `Cloud/CloudAccount.swift`: Google sign-in to Firebase Auth, profile at `users/{uid}`, vault setup or unlock, sync start, sign-out wipes the phone.
- `Core/Security/VaultKey.swift`: data key wrapped with PBKDF2 (600,000 rounds) + AES-GCM; `keyID` fingerprint avoids asking again on the same phone.
- `Cloud/FirestoreCardSync.swift`: snapshot listener on `users/{uid}/cards` with offline cache; first sync uploads local-only cards.
- `firebase/firestore.rules`: only `request.auth.uid == uid` can read or write `users/{uid}/**`.
- CI: run 49866448129 green without the secret (4.4 min), run 49867448441 green with it (3.4 min with the package cache), 27 tests.

## Phases 4 and 5: card designs and scanning (2026-12-16)

- `Models/IssuerDesigns.swift`: default colours for 18 more Indian issuers, matched on the bank name; `CardDesign.custom(from:to:pattern:)` picks dark or light text by luminance.
- Card form: Design section with bank design, 8 presets, or two `ColorPicker`s plus a pattern.
- `Core/CardTextParser.swift`: finds a Luhn-valid 13 to 19 digit number (also across two OCR lines, O read as 0), the latest MM/YY or MM/YYYY, and a capitalised 2 to 4 word name that isn't bank wording.
- `Features/Scan`: live camera with VisionKit `DataScannerViewController`, or a photo through `PhotosPicker` and Vision `RecognizeTextRequest`. All on the phone.
- First CI run failed: `error: cannot parse regular expression: lookbehind is not currently supported`. Replaced `(?<!\d)` with `(?:^|\D)`; run 49865040007 green, 23 tests.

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
