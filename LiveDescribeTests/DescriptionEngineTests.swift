import QuartzCore
import XCTest
@testable import LiveDescribe

private final class ScriptedDescriber: Describer {
    var script: [Result<Reply, Error>]
    var delay: TimeInterval = 0
    private(set) var previous: [[String]] = []
    private(set) var instructions: [String] = []

    init(_ script: [Result<Reply, Error>]) { self.script = script }

    func describe(_ jpeg: Data, model: String, instructions: String, previous: [String]) async throws -> Reply {
        self.previous.append(previous)
        self.instructions.append(instructions)
        if script.isEmpty { try await Task.sleep(for: .seconds(60)) }
        let next = script.removeFirst()
        if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
        return try next.get()
    }
}

/// Records what is spoken, and what had been asked by the time each sentence ended.
@MainActor
private final class RecordingVoice: Voice {
    var spoken: [String] = []
    var requestsAtEnd: [Int] = []
    var requests: () -> Int = { 0 }

    func speak(_ text: String, secondsBeforeEnd: TimeInterval, onNearEnd: @escaping @MainActor () -> Void) async {
        spoken.append(text)
        onNearEnd()
        try? await Task.sleep(for: .seconds(0.05))
        requestsAtEnd.append(requests())
    }
    func stop() {}
    func releaseAudio() {}
}

@MainActor
final class DescriptionEngineTests: XCTestCase {
    private var voice: RecordingVoice!
    private var speeds: SpeedLog!
    private var settings: AppSettings!

    override func setUp() async throws {
        let defaults = UserDefaults(suiteName: "engine-tests")!
        defaults.removePersistentDomain(forName: "engine-tests")
        voice = RecordingVoice()
        speeds = SpeedLog(defaults: defaults)
        settings = AppSettings(defaults: defaults)
        settings.model = "m"
    }

    private func makeEngine(_ describer: Describer, hasKey: Bool = true) -> DescriptionEngine {
        DescriptionEngine(camera: FakeCamera(), describer: describer, voice: voice, speeds: speeds, settings: settings,
                          hasKey: { hasKey }, wait: { _ in await Task.yield() })
    }

    private func until(_ condition: () -> Bool, line: UInt = #line) async {
        for _ in 0..<500 where !condition() { try? await Task.sleep(for: .seconds(0.01)) }
        XCTAssertTrue(condition(), "Timed out", line: line)
    }

    func testAsksForTheNextWhileSpeakingAndRemembers() async {
        let describer = ScriptedDescriber([.success(.description("One.")), .success(.description("Two."))])
        voice.requests = { describer.previous.count }
        let engine = makeEngine(describer)
        engine.start()
        await until { voice.requestsAtEnd.count == 2 }
        engine.stop()
        XCTAssertEqual(voice.spoken, ["One.", "Two."])
        XCTAssertEqual(voice.requestsAtEnd.first, 2, "The second picture must be asked about before the first sentence ends")
        XCTAssertEqual(describer.previous.prefix(2), [[], ["One."]])
        XCTAssertFalse(engine.isRunning)
    }

    func testUsesAChangedPromptFromTheNextPicture() async {
        let describer = ScriptedDescriber([.success(.description("One.")), .success(.description("Two."))])
        settings.prompt = "First prompt."
        voice.requests = { [settings] in
            settings!.prompt = "Second prompt."
            return 0
        }
        let engine = makeEngine(describer)
        engine.start()
        await until { describer.instructions.count == 3 }
        engine.stop()
        // The second picture was asked about before the prompt changed.
        XCTAssertEqual(describer.instructions, ["First prompt.", "First prompt.", "Second prompt."])
    }

    func testDoesNotRepeat() async {
        let describer = ScriptedDescriber([
            .success(.description("One.")), .success(.same), .success(.description("One.")), .success(.description("Two.")),
        ])
        let engine = makeEngine(describer)
        engine.start()
        await until { voice.spoken.count == 2 }
        engine.stop()
        XCTAssertEqual(voice.spoken, ["One.", "Two."])
    }

    func testRecordsTimeFromPictureToAnswer() async {
        let describer = ScriptedDescriber([.success(.description("One."))])
        describer.delay = 0.3
        let engine = makeEngine(describer)
        engine.start()
        await until { speeds.models["m"]?.count == 1 }
        engine.stop()
        let time = speeds.average(for: "m") ?? 0
        XCTAssertGreaterThanOrEqual(time, 0.29)
        XCTAssertLessThan(time, 3)
        XCTAssertEqual(speeds.models["m"]?.failures, 0, "Stopping is not a failure")
    }

    func testKeepsGoingAfterAShortProblemAndSaysItOnce() async {
        let describer = ScriptedDescriber([
            .failure(DescribeError.busy), .failure(DescribeError.busy), .success(.description("One.")),
        ])
        let engine = makeEngine(describer)
        engine.start()
        await until { voice.spoken.contains("One.") }
        engine.stop()
        XCTAssertEqual(voice.spoken, ["The model is busy. Trying again.", "One."])
        XCTAssertEqual(speeds.models["m"]?.failures, 2)
    }

    func testStopsWhenTheProblemCannotFixItself() async {
        let engine = makeEngine(ScriptedDescriber([.failure(DescribeError.noCredit)]))
        engine.start()
        await until { !engine.isRunning }
        XCTAssertEqual(voice.spoken, ["Your OpenRouter credit has run out."])
        XCTAssertEqual(engine.status, "Your OpenRouter credit has run out.")
    }

    func testNeedsAKey() async {
        let describer = ScriptedDescriber([])
        let engine = makeEngine(describer, hasKey: false)
        engine.start()
        await until { !engine.isRunning }
        XCTAssertEqual(voice.spoken, ["Add your OpenRouter key in Settings first."])
        XCTAssertTrue(describer.previous.isEmpty)
    }
}
