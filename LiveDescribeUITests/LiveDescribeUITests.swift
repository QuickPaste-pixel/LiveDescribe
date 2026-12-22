import XCTest

final class LiveDescribeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testButtonSpeaks() {
        let app = XCUIApplication()
        app.launch()

        let button = app.buttons["Speak test"]
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["status"].label, "Ready")
        button.tap()

        let finished = NSPredicate(format: "label == %@", "Finished speaking")
        let done = expectation(for: finished, evaluatedWith: app.staticTexts["status"])
        wait(for: [done], timeout: 60)
    }

    func testAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["Speak test"].waitForExistence(timeout: 30))
        try app.performAccessibilityAudit()
    }
}
