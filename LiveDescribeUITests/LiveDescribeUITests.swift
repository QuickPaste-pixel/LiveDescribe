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
        try app.performAccessibilityAudit(for: types)
    }

    func testDescribeThenReadModelSpeed() throws {
        app.buttons["Settings"].tap()
        let field = app.secureTextFields["OpenRouter key"]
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

        app.buttons["Model speeds"].tap()
        let row = text(startingWith: "Gemini 3.5 Flash Lite. Average")
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertTrue(row.label.contains("Fastest"), row.label)
        try audit(Self.insideLists)
    }

    func testAccessibilityAudit() throws {
        try audit()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.secureTextFields["OpenRouter key"].waitForExistence(timeout: 20))
        try audit(Self.insideLists)
    }
}
