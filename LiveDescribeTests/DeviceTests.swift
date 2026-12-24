import XCTest
@testable import LiveDescribe

private final class Counter {
    var value = 0
}

final class KeychainTests: XCTestCase {
    func testKeychain() {
        let keys = KeychainKeyStore(account: "test")
        XCTAssertTrue(keys.save("first"))
        XCTAssertTrue(keys.save("second"))
        XCTAssertEqual(keys.read(), "second")
        XCTAssertTrue(keys.save(""))
        XCTAssertNil(keys.read())
    }
}

/// These use the real voice, which is very slow on a simulated iPhone, so GitHub runs them on their own.
final class VoiceTests: XCTestCase {
    @MainActor
    private var settings: AppSettings {
        let defaults = UserDefaults(suiteName: "voice-tests")!
        defaults.removePersistentDomain(forName: "voice-tests")
        return AppSettings(defaults: defaults)
    }

    @MainActor
    func testUsesTheChosenVoiceAndSpeed() throws {
        let voices = VoiceChoice.installed()
        print("English voices:", voices.map(\.name))
        XCTAssertEqual(Set(voices.map(\.id)).count, voices.count)
        let settings = self.settings
        let speaker = Speaker(settings: settings)
        XCTAssertEqual(speaker.makeUtterance("Hello").voice?.language, "en-US")

        let choice = try XCTUnwrap(voices.last)
        settings.voice = choice.id
        settings.speechRate = 0.8
        let utterance = speaker.makeUtterance("Hello")
        XCTAssertEqual(utterance.voice?.identifier, choice.id)
        XCTAssertEqual(utterance.rate, 0.8, accuracy: 0.001)

        let french = speaker.makeUtterance("Sortie de secours. Ne pas utiliser l'ascenseur en cas d'incendie.")
        XCTAssertEqual(french.voice?.language.prefix(2), "fr")

        settings.voice = "deleted.voice"
        XCTAssertEqual(speaker.makeUtterance("Hello").voice?.language, "en-US")
    }

    @MainActor
    func testVoiceAnnouncesTheEndOnceAndFinishes() async {
        let speaker = Speaker(settings: settings)
        let nearEnd = Counter()
        let done = expectation(description: "finished")
        Task {
            await speaker.speak("LiveDescribe is working.", secondsBeforeEnd: 0.5) { nearEnd.value += 1 }
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 90)
        XCTAssertEqual(nearEnd.value, 1)
    }

    @MainActor
    func testStoppingTheVoiceReturnsAtOnce() async {
        let speaker = Speaker(settings: settings)
        let done = expectation(description: "stopped")
        Task {
            await speaker.speak(String(repeating: "A long sentence. ", count: 50), secondsBeforeEnd: 0) {
                XCTFail("Stopped speech has no end")
            }
            done.fulfill()
        }
        try? await Task.sleep(for: .seconds(1))
        speaker.stop()
        await fulfillment(of: [done], timeout: 5)
    }
}
