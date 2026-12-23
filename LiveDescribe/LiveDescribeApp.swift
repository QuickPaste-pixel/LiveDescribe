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

    init(defaults: UserDefaults, keys: KeyStore, camera: FrameSource, voice: Voice, describer: Describer,
         checkKey: @escaping () async throws -> Void) {
        settings = AppSettings(defaults: defaults)
        speeds = SpeedLog(defaults: defaults)
        self.keys = keys
        self.checkKey = checkKey
        engine = DescriptionEngine(
            camera: camera, describer: describer, voice: voice, speeds: speeds, settings: settings,
            hasKey: { keys.read()?.isEmpty == false }
        )
    }

    static func make() -> Services {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fakes") { return .fakes() }
        #endif
        let keys = KeychainKeyStore()
        let router = OpenRouter(key: keys.read)
        return Services(defaults: .standard, keys: keys, camera: Camera(), voice: Speaker(), describer: router,
                        checkKey: router.checkKey)
    }
}
