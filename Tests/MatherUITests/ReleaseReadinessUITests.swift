import XCTest

@MainActor
final class ReleaseReadinessUITests: XCTestCase {
    func testParentPrivacyCreditsAndResetConfirmation() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-feature.audioEnabled", "NO", "-feature.hapticsEnabled", "NO",
                               "-feature.testModeEnabled", "NO", "-feature.skipProfilePicker", "YES"]
        app.launch()
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.staticTexts["Mather"].waitForExistence(timeout: 10))
        snapshot(app, "Release-01-Home")
        let settings = app.buttons["Settings"]
        reveal(settings, in: app)
        settings.tap()
        let unlock = app.buttons["parent-unlock-hold-button"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        snapshot(app, "Release-02-Parent-Unlock")
        unlock.press(forDuration: 1.1)
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 5))
        snapshot(app, "Release-03-Settings")

        let reset = app.buttons["settings-clear-history"]
        reveal(reset, in: app)
        reset.tap()
        let confirmation = app.alerts["Clear this child's learning data?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        snapshot(app, "Release-04-Reset-Confirmation")
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))

        let privacy = app.buttons["settings-privacy"]
        reveal(privacy, in: app)
        privacy.tap()
        XCTAssertTrue(app.staticTexts["Learning stays close to home"].waitForExistence(timeout: 5))
        snapshot(app, "Release-05-Privacy")
        let credits = app.buttons["privacy-artwork-credits"]
        reveal(credits, in: app)
        XCTAssertTrue(app.staticTexts["app-version"].exists)
        credits.tap()
        XCTAssertTrue(app.navigationBars["Artwork credits"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Project-owned' OR label CONTAINS 'NASA'")).firstMatch.exists)
        snapshot(app, "Release-06-Artwork-Credits")
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
