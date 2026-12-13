import XCTest

@MainActor
final class TVReleaseReadinessUITests: XCTestCase {
    func testPrivacyIsReachableWithRemoteAndMenuReturnsToLauncher() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-feature.audioEnabled", "NO"]
        app.launch()
        let memory = app.buttons["tv-mode-memory"]
        XCTAssertTrue(memory.waitForExistence(timeout: 15))
        snapshot(app, "Release-TV-01-Launcher")
        let privacy = app.buttons["tv-privacy"]
        XCTAssertTrue(privacy.exists)
        try focus(privacy, in: app)
        XCTAssertTrue(privacy.hasFocus)
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(app.staticTexts["Learning stays close to home"].waitForExistence(timeout: 5))
        snapshot(app, "Release-TV-02-Privacy")
        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(memory.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Learning stays close to home"].waitForNonExistence(timeout: 5))
        let focus = expectation(for: NSPredicate(format: "hasFocus == true"), evaluatedWith: privacy)
        wait(for: [focus], timeout: 5)
        snapshot(app, "Release-TV-03-Return-To-Launcher")
    }

    func testAudioPreferenceSurvivesRelaunch() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let audio = app.buttons["tv-audio"]
        XCTAssertTrue(audio.waitForExistence(timeout: 15))
        let originalLabel = audio.label
        try focus(audio, in: app)
        XCUIRemote.shared.press(.select)
        let changed = expectation(for: NSPredicate(format: "label != %@", originalLabel), evaluatedWith: audio)
        wait(for: [changed], timeout: 5)
        let chosenLabel = audio.label
        app.terminate()
        app.launch()
        XCTAssertTrue(audio.waitForExistence(timeout: 15))
        XCTAssertEqual(audio.label, chosenLabel)
        snapshot(app, "Release-TV-Audio-Preference")
        try focus(audio, in: app)
        XCUIRemote.shared.press(.select)
        XCTAssertEqual(audio.label, originalLabel)
    }

    private func focus(_ target: XCUIElement, in app: XCUIApplication) throws {
        for _ in 0..<12 where !target.hasFocus {
            let focused = try XCTUnwrap(app.buttons.allElementsBoundByIndex.first { $0.hasFocus })
            let dx = target.frame.midX - focused.frame.midX
            let dy = target.frame.midY - focused.frame.midY
            if abs(dx) > max(target.frame.width, focused.frame.width) / 2 {
                XCUIRemote.shared.press(dx > 0 ? .right : .left)
                if focused.hasFocus { XCUIRemote.shared.press(dy > 0 ? .down : .up) }
            } else {
                XCUIRemote.shared.press(dy > 0 ? .down : .up)
                if focused.hasFocus { XCUIRemote.shared.press(dx > 0 ? .right : .left) }
            }
        }
        XCTAssertTrue(target.hasFocus)
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
