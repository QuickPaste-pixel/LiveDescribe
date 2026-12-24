import XCTest

final class LiveDescribeUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-fakes"]
        app.launch()
        XCTAssertTrue(app.buttons["Start describing"].waitForExistence(timeout: 60))
    }

    private func text(startingWith start: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// Text inside the standard lists is reported for these two even with Apple's own text styles.
    private static let insideLists = XCUIAccessibilityAuditType.all.subtracting([.dynamicType, .textClipped])

    /// Reports every problem on the screen, not only the first.
    private func audit(_ types: XCUIAccessibilityAuditType = .all) throws {
        continueAfterFailure = true
        defer { continueAfterFailure = false }
        let bar = app.navigationBars.firstMatch.frame
        try app.performAccessibilityAudit(for: types) { issue in
            // Text that has scrolled under the see-through title bar is faded on purpose.
            guard issue.auditType == .contrast, let frame = issue.element?.frame else { return false }
            print("Contrast:", issue.element?.label ?? "", frame, "title bar:", bar)
            return frame.minY < bar.maxY
        }
    }

    func testDescribeThenReadModelSpeed() throws {
        app.buttons["Settings"].tap()
        let field = app.secureTextFields["OpenRouter key"]
        // Lists only load what is near the screen.
        for _ in 0..<5 where !field.exists { app.swipeUp() }
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("test-key")
        app.buttons["Save and check key"].tap()
        XCTAssertTrue(text(startingWith: "The key works").waitForExistence(timeout: 20))
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["Start describing"].tap()
        XCTAssertTrue(app.staticTexts["Test description 2."].waitForExistence(timeout: 60))
        app.buttons["Stop"].tap()
        XCTAssertTrue(app.buttons["Start describing"].waitForExistence(timeout: 20))
        app.buttons["Ask a question"].tap()
        XCTAssertTrue(app.buttons["Send the question"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Answer to: Is the door open?"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Start describing"].waitForExistence(timeout: 20))
        XCTAssertTrue(text(startingWith: "This session cost").exists)
        app.buttons["Read text"].tap()
        XCTAssertTrue(app.staticTexts["Test sign."].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Start describing"].waitForExistence(timeout: 20))
        try audit()

        app.buttons["Speeds and cost"].tap()
        let row = text(startingWith: "Gemini 3.5 Flash Lite. Average")
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertTrue(row.label.contains("Fastest") && row.label.contains("Cost"), row.label)
        app.buttons["Check what my key has spent"].tap()
        XCTAssertTrue(text(startingWith: "This key has spent 5.0 cents today").waitForExistence(timeout: 20))
        try audit(Self.insideLists)
    }

    func testChangeAndRestoreThePrompt() throws {
        app.buttons["Settings"].tap()
        app.buttons["Prompt"].tap()
        let editor = app.textViews["Prompt text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 20))
        // A long prompt scrolls inside its box, which the audit reports as clipped.
        try audit(XCUIAccessibilityAuditType.all.subtracting(.textClipped))
        let original = try XCTUnwrap(editor.value as? String)
        XCTAssertTrue(original.hasPrefix("You are the eyes"), original)

        editor.tap()
        editor.typeText("Only people. ")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Prompt"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 20))
        XCTAssertTrue((editor.value as? String)?.contains("Only people.") == true)

        app.buttons["Restore the original prompt"].tap()
        let restore = app.buttons["Restore"]
        XCTAssertTrue(restore.waitForExistence(timeout: 20))
        restore.tap()
        XCTAssertTrue(app.buttons["Restore the original prompt"].waitForExistence(timeout: 20))
        XCTAssertEqual(editor.value as? String, original)
    }

    func testVoiceAndSpeed() throws {
        app.buttons["Settings"].tap()
        app.buttons["Voice and speed"].tap()
        let slider = app.sliders["Speed"]
        XCTAssertTrue(slider.waitForExistence(timeout: 20))
        XCTAssertEqual(slider.value as? String, "50 percent")
        try audit(Self.insideLists)
        slider.adjust(toNormalizedSliderPosition: 1)
        XCTAssertNotEqual(slider.value as? String, "50 percent")
        app.buttons["Play a sample"].tap()
    }

    func testAccessibilityAudit() throws {
        try audit()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Voice and speed"].waitForExistence(timeout: 20))
        try audit(Self.insideLists)
        app.swipeUp()
        // Check only when the list has stopped moving.
        Thread.sleep(forTimeInterval: 2)
        try audit(Self.insideLists)
    }
}
