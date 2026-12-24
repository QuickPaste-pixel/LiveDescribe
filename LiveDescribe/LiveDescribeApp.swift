import SwiftUI

@main
struct LiveDescribeApp: App {
    @StateObject private var services = Services.make()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            ContentView(engine: services.engine, settings: services.settings, speeds: services.speeds, services: services)
        }
        .onChange(of: phase) { _, new in
            // The camera cannot run in the background, and nothing should be sent from there.
            if new == .background { services.engine.stop() }
        }
    }
}

/// The parts of the app, connected once.
@MainActor
final class Services: ObservableObject {
    let settings: AppSettings
    let speeds: SpeedLog
    let keys: KeyStore
    let engine: DescriptionEngine
    /// Fails when the key does not work.
    let spending: () async throws -> Spending
    private let voice: Voice
    private var samples = 0

    init(settings: AppSettings, defaults: UserDefaults, keys: KeyStore, parts: DescriptionEngine.Parts,
         spending: @escaping () async throws -> Spending) {
        self.settings = settings
        voice = parts.voice
        speeds = SpeedLog(defaults: defaults)
        self.keys = keys
        self.spending = spending
        engine = DescriptionEngine(parts: parts, speeds: speeds, settings: settings,
                                   hasKey: { keys.read()?.isEmpty == false })
    }

    /// Speaks a sentence with the chosen voice and speed.
    func playSample() async {
        samples += 1
        let number = samples
        await voice.speak("A wooden door is ahead, slightly to the left. A chair is near you on the right.",
                          secondsBeforeEnd: 0) {}
        // A newer sample or the descriptions may be speaking by now.
        if number == samples, !engine.isRunning { voice.releaseAudio() }
    }

    static func make() -> Services {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fakes") { return .fakes() }
        #endif
        let keys = KeychainKeyStore()
        let router = OpenRouter(key: keys.read)
        let settings = AppSettings()
        let cues = Cues()
        let parts = DescriptionEngine.Parts(
            camera: Camera(), describer: router, voice: Speaker(settings: settings), motion: Motion(),
            listener: SpeechListener(cues: cues), cues: cues)
        return Services(settings: settings, defaults: .standard, keys: keys, parts: parts, spending: router.spending)
    }
}
