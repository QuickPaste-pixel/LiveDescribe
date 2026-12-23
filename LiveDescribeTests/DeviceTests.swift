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
    func testVoiceAnnouncesTheEndOnceAndFinishes() async {
        let speaker = Speaker()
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
        let speaker = Speaker()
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
