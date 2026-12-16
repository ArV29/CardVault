import XCTest

/// Drives the real app in the simulator: first-run PIN, sign-in skip, tabs, adding a card, wrong PIN.
final class CardVaultUITests: XCTestCase {
    private let pin = "135790"

    @MainActor
    private func launch(fresh: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = fresh ? ["-uiTestingReset"] : []
        app.launch()
        return app
    }

    @MainActor
    private func type(pin: String, in app: XCUIApplication) {
        for digit in pin {
            let key = app.buttons[String(digit)]
            XCTAssertTrue(key.waitForExistence(timeout: 5), "PIN key \(digit) missing")
            key.tap()
        }
    }

    /// Fresh install: set the PIN twice, then skip Google sign-in if it's offered.
    @MainActor
    private func setUpNewVault(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["Create a 6-digit PIN"].waitForExistence(timeout: 10))
        type(pin: pin, in: app)
        XCTAssertTrue(app.staticTexts["Enter it again"].waitForExistence(timeout: 5))
        type(pin: pin, in: app)
        skipSignInIfShown(app)
    }

    @MainActor
    private func skipSignInIfShown(_ app: XCUIApplication) {
        let skip = app.buttons["Not now, keep cards on this iPhone only"]
        if skip.waitForExistence(timeout: 5) { skip.tap() }
    }

    /// Waits for an element; on failure prints the screen's element tree to the log, so CI shows what was there.
    @MainActor
    private func require(_ element: XCUIElement, _ what: String, in app: XCUIApplication, timeout: TimeInterval = 5) {
        if !element.waitForExistence(timeout: timeout) {
            print("---- \(what) not found. Screen:\n\(app.debugDescription)")
            XCTFail("\(what) not found")
        }
    }

    @MainActor
    private func scrollUntilVisible(_ element: XCUIElement, in app: XCUIApplication) {
        var tries = 0
        while !(element.exists && element.isHittable) && tries < 6 {
            app.swipeUp()
            tries += 1
        }
    }

    @MainActor
    func testFirstRunShowsEmptyWalletAndAllTabs() {
        continueAfterFailure = false
        let app = launch(fresh: true)
        setUpNewVault(app)

        XCTAssertTrue(app.staticTexts["Add your first card"].waitForExistence(timeout: 10))
        for tab in ["Spends", "Pay", "Perks", "Wallet"] {
            let button = app.tabBars.buttons[tab]
            XCTAssertTrue(button.waitForExistence(timeout: 5), "\(tab) tab missing")
            button.tap()
        }
        XCTAssertTrue(app.staticTexts["Add your first card"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAddCardByHand() {
        continueAfterFailure = false
        let app = launch(fresh: true)
        setUpNewVault(app)

        let add = app.buttons["Add card"].firstMatch   // toolbar and empty-state buttons share the label
        require(add, "Add card button", in: app, timeout: 10)
        add.tap()

        let picker = app.buttons["cardPicker"]
        require(picker, "Card picker", in: app)
        picker.tap()
        let other = app.buttons["Other card"]
        require(other, "Other card menu item", in: app)
        other.tap()

        let bank = app.textFields["Bank, e.g. HDFC"]
        require(bank, "Bank field", in: app)
        bank.tap()
        bank.typeText("Test Bank")

        let number = app.textFields["Card number"]
        scrollUntilVisible(number, in: app)
        require(number, "Card number field", in: app)
        number.tap()
        number.typeText("4111111111111111")

        let save = app.navigationBars.buttons["Save"]
        require(save, "Save button", in: app)
        save.tap()

        require(app.staticTexts["1 card"], "Wallet subtitle '1 card'", in: app, timeout: 10)
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "ending 1 1 1 1")).firstMatch
        require(card, "Card art reading out its last four digits", in: app)
    }

    @MainActor
    func testWrongPINIsRejectedThenRightPINUnlocks() {
        continueAfterFailure = false
        var app = launch(fresh: true)
        setUpNewVault(app)
        XCTAssertTrue(app.tabBars.buttons["Wallet"].waitForExistence(timeout: 10))
        app.terminate()

        app = launch(fresh: false)
        XCTAssertTrue(app.staticTexts["Enter your PIN"].waitForExistence(timeout: 10))
        type(pin: "000000", in: app)
        let warning = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Wrong PIN")).firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 5))

        // The pad clears itself shortly after a wrong PIN.
        sleep(1)
        type(pin: pin, in: app)
        XCTAssertTrue(app.tabBars.buttons["Wallet"].waitForExistence(timeout: 10))
    }
}
