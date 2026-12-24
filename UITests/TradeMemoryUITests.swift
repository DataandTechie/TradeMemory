import XCTest

/// Drives the real app against the mock server, starting from an empty device each time.
@MainActor
final class TradeMemoryUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = ["-resetForUITests", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    func testSignInOnboardingAndFieldReport() {
        signInAndOnboard()
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS 'code F09'")).firstMatch
        for _ in 0..<8 where !card.isHittable { app.swipeUp() }
        card.tap()
        app.buttons["Report how it went"].tap()

        let save = app.buttons["Save report"]
        XCTAssertFalse(save.isEnabled)
        app.buttons["Worked with modification"].tap()
        XCTAssertFalse(save.isEnabled, "A modification needs a note")
        let note = app.descendants(matching: .any)["reportNote"].firstMatch
        note.tap()
        note.typeText("Used a longer hose")
        save.tap()
        XCTAssertTrue(app.staticTexts["Used a longer hose"].firstMatch.waitForExistence(timeout: 5) || scrollTo("Used a longer hose"))
    }

    func testSearchNeverShowsAnotherCompany() {
        signInAndOnboard()
        app.tabBars.buttons["Search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("E21")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'water in the tub'")).firstMatch.waitForExistence(timeout: 5)
            || app.buttons.containing(NSPredicate(format: "label CONTAINS 'water in the tub'")).firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any).containing(NSPredicate(format: "label CONTAINS 'CONFIDENTIAL'")).firstMatch.exists)
    }

    func testMainScreensPassTheAccessibilityAudit() throws {
        signInAndOnboard()
        for tab in ["Home", "Search", "Capture", "Equipment", "Profile"] {
            app.tabBars.buttons[tab].tap()
            try app.performAccessibilityAudit()
        }
    }

    /// Saves App Store screenshots as test attachments. Run once per device size and language.
    func testCaptureScreenshots() {
        signInAndOnboard()
        attachScreenshot("1-home")
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Confirmed in the field'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Report how it went"].waitForExistence(timeout: 5))
        attachScreenshot("2-evidence")
        app.navigationBars.buttons.firstMatch.tap()
        for (index, tab) in ["Search", "Capture", "Equipment", "Profile"].enumerated() {
            app.tabBars.buttons[tab].tap()
            attachScreenshot("\(index + 3)-\(tab.lowercased())")
        }
    }

    private func signInAndOnboard() {
        let email = app.textFields["email"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        email.tap()
        email.typeText("tech@example.com")
        app.buttons["Send me a code"].tap()
        let code = app.textFields["code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        code.tap()
        code.typeText("000000")
        app.buttons["Continue"].tap()

        XCTAssertTrue(app.navigationBars["Your trade"].waitForExistence(timeout: 10))
        app.buttons["Continue"].tap()
        app.buttons["Continue"].tap()
        let name = app.textFields["displayName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Sam")
        app.buttons["Continue"].tap()
        turnOn("acceptSafety")
        turnOn("acceptContent")
        app.buttons["Agree and start"].tap()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 10))
    }

    private func turnOn(_ identifier: String) {
        let toggle = app.switches[identifier].firstMatch
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        // The label area does not flip a switch in a form, so tap the control at its trailing edge.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    private func scrollTo(_ text: String) -> Bool {
        for _ in 0..<8 {
            if app.descendants(matching: .any).containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.exists { return true }
            app.swipeUp()
        }
        return false
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
