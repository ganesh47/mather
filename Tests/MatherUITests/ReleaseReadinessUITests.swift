import XCTest

@MainActor
final class ReleaseReadinessUITests: XCTestCase {
    func testMakeBreakKeepsPlaceAcrossMutedRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-feature.audioEnabled", "NO", "-feature.testModeEnabled", "YES",
                               "-feature.skipProfilePicker", "YES", "-uiTest.clearQuestCheckpoints", "YES",
                               "-uiTest.disableContentRefresh", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].tap()
        reveal(app.buttons["start-session-button"], in: app)
        app.buttons["start-session-button"].tap()
        XCTAssertTrue(app.buttons["story-anchor-start-button"].waitForExistence(timeout: 6))
        app.buttons["Show prompt"].tap()
        XCTAssertTrue(app.alerts["Try this"].waitForExistence(timeout: 4))
        app.alerts["Try this"].buttons["OK"].tap()
        reveal(app.buttons["story-anchor-start-button"], in: app)
        app.buttons["story-anchor-start-button"].tap()
        reveal(app.buttons["concrete-add-one"], in: app)
        app.buttons["concrete-add-one"].tap()
        app.buttons["session-save-home"].tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 6))
        app.terminate()
        app.launchArguments = ["-feature.audioEnabled", "NO", "-feature.testModeEnabled", "YES",
                               "-feature.skipProfilePicker", "YES", "-uiTest.disableContentRefresh", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["session-continue"].waitForExistence(timeout: 4))
        snapshot(app, "Continue-Make-Break")
        app.buttons["session-continue"].tap()
        XCTAssertTrue(app.staticTexts["warm-count-label"].waitForExistence(timeout: 6))
        XCTAssertEqual(app.staticTexts["warm-count-label"].label, "1")
        XCTAssertTrue(app.buttons["Show prompt"].exists)
    }

    func testChallengeChoicesStayReachableWithLargerText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-feature.audioEnabled", "NO", "-uiTest.startRoute", "sumSprint",
                               "-uiTest.disableContentRefresh", "YES", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        var previousBottom = CGFloat.zero
        for name in ["Relaxed", "Standard", "Sprint"] {
            let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ":")).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 6))
            XCTAssertGreaterThanOrEqual(card.frame.minY, previousBottom)
            previousBottom = card.frame.maxY
            XCTAssertGreaterThanOrEqual(card.frame.height, 80)
            XCTAssertLessThanOrEqual(card.frame.maxX, app.frame.width)
        }
        let sprint = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sprint:'")).firstMatch
        reveal(sprint, in: app)
        snapshot(app, "Challenge-Larger-Text")
        sprint.tap()
        XCTAssertTrue(sprint.waitForNonExistence(timeout: 5))
    }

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
