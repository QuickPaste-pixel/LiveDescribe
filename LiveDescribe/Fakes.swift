#if DEBUG
import QuartzCore
import simd
import UIKit

// Stand-ins for the camera, the internet and the voice. The simulator has no camera,
// and tests must not spend credit. They are not part of the app that is installed.

final class FakeCamera: FrameSource {
    func start() async throws {}
    func stop() {}
    @MainActor var brightness: [Int] = []
    func capture(detailed: Bool) async throws -> Frame {
        Frame(jpeg: Data([0xFF, 0xD8, 0xFF]), capturedAt: CACurrentMediaTime(), brightness: await brightness)
    }
}

final class FakeDescriber: Describer {
    private var number = 0

    func describe(_ jpeg: Data, model: String, instructions: String, previous: [String]) async throws -> Priced<Reply> {
        try await Task.sleep(for: .seconds(0.3))
        number += 1
        return Priced(value: .description("Test description \(number)."), cost: 0.0002)
    }

    func answer(_ question: String, about jpeg: Data, model: String) async throws -> Priced<String> {
        Priced(value: question == OpenRouter.readTextQuestion ? "Test sign." : "Answer to: \(question)", cost: 0.0003)
    }
}

final class FakeVoice: Voice {
    func speak(_ text: String, secondsBeforeEnd: TimeInterval, onNearEnd: @escaping @MainActor () -> Void) async {
        try? await Task.sleep(for: .seconds(0.5))
        onNearEnd()
        try? await Task.sleep(for: .seconds(0.5))
    }
    func stop() {}
    func releaseAudio() {}
}

/// A phone that turns when a test says so.
final class FakeMotion: MotionSource {
    var direction: SIMD3<Double>?
    private(set) var onEvent: (@MainActor (TurnDetector.Event) -> Void)?
    func setReference(_ direction: SIMD3<Double>?) {}
    func start(angle: @escaping @MainActor () -> Double, onEvent: @escaping @MainActor (TurnDetector.Event) -> Void) {
        self.onEvent = onEvent
    }
    func stop() { onEvent = nil }
}

final class FakeListener: Listener {
    var question = "Is the door open?"
    private let seconds: Double
    init(seconds: Double = 0.5) { self.seconds = seconds }
    func listen() async throws -> String {
        try await Task.sleep(for: .seconds(seconds))
        return question
    }
    func finish() {}
    func cancel() {}
}

final class FakeCues: CuePlayer {
    private(set) var played: [Cue] = []
    func play(_ cue: Cue) { played.append(cue) }
}

final class MemoryKeyStore: KeyStore {
    private var key: String?
    func read() -> String? { key }
    func save(_ key: String) -> Bool {
        self.key = key.isEmpty ? nil : key
        return true
    }
}

extension Services {
    static func fakes() -> Services {
        let name = "fakes"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return Services(settings: AppSettings(defaults: defaults), defaults: defaults, keys: MemoryKeyStore(),
                        parts: DescriptionEngine.Parts(
                            camera: FakeCamera(), describer: FakeDescriber(), voice: FakeVoice(), motion: FakeMotion(),
                            listener: FakeListener(seconds: 4), cues: FakeCues()),
                        spending: { Spending(today: 0.05, month: 1.5) })
    }
}
#endif
