#if DEBUG
import QuartzCore
import UIKit

// Stand-ins for the camera, the internet and the voice. The simulator has no camera,
// and tests must not spend credit. They are not part of the app that is installed.

final class FakeCamera: FrameSource {
    func start() async throws {}
    func stop() {}
    func capture() async throws -> Frame {
        Frame(jpeg: Data([0xFF, 0xD8, 0xFF]), capturedAt: CACurrentMediaTime())
    }
}

final class FakeDescriber: Describer {
    private var number = 0

    func describe(_ jpeg: Data, model: String, instructions: String, previous: [String]) async throws -> Reply {
        try await Task.sleep(for: .seconds(0.3))
        number += 1
        return .description("Test description \(number).")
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
        return Services(settings: AppSettings(defaults: defaults), defaults: defaults, keys: MemoryKeyStore(), camera: FakeCamera(), voice: FakeVoice(),
                        describer: FakeDescriber(), checkKey: {})
    }
}
#endif
