import XCTest
@testable import LiveDescribe

@MainActor
final class AppSettingsTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "settings-tests")!
        defaults.removePersistentDomain(forName: "settings-tests")
    }

    func testStartsWithTheOriginals() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.instructions, OpenRouter.originalPrompt)
        XCTAssertEqual(settings.speechRate, 0.5)
        XCTAssertEqual(settings.voice, "")
        XCTAssertEqual(settings.turnAngle, 30)
        XCTAssertTrue(settings.saveWhenStill)
    }

    func testChangesAreKept() {
        let settings = AppSettings(defaults: defaults)
        settings.prompt = "Only people."
        settings.speechRate = 0.7
        settings.voice = "some.voice"
        settings.turnAngle = 0
        settings.saveWhenStill = false
        let reopened = AppSettings(defaults: defaults)
        XCTAssertEqual(reopened.instructions, "Only people.")
        XCTAssertEqual(reopened.speechRate, 0.7)
        XCTAssertEqual(reopened.voice, "some.voice")
        XCTAssertEqual(reopened.turnAngle, 0)
        XCTAssertFalse(reopened.saveWhenStill)
    }

    func testAnEmptyOrRestoredPromptIsTheOriginal() {
        let settings = AppSettings(defaults: defaults)
        for text in [" \n", OpenRouter.originalPrompt] {
            settings.prompt = "Only people."
            settings.prompt = text
            XCTAssertEqual(settings.instructions, OpenRouter.originalPrompt)
            XCTAssertEqual(AppSettings(defaults: defaults).prompt, OpenRouter.originalPrompt)
        }
    }
}
