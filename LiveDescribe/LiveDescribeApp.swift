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
    let checkKey: () async throws -> Void
    private let voice: Voice
    private var samples = 0

    init(settings: AppSettings, defaults: UserDefaults, keys: KeyStore, camera: FrameSource, voice: Voice, describer: Describer,
         checkKey: @escaping () async throws -> Void) {
        self.settings = settings
        self.voice = voice
        speeds = SpeedLog(defaults: defaults)
        self.keys = keys
        self.checkKey = checkKey
        engine = DescriptionEngine(
            camera: camera, describer: describer, voice: voice, speeds: speeds, settings: settings,
            hasKey: { keys.read()?.isEmpty == false }
        )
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
        return Services(settings: settings, defaults: .standard, keys: keys, camera: Camera(),
                        voice: Speaker(settings: settings), describer: router, checkKey: router.checkKey)
    }
}
