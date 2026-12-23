import Foundation

@MainActor
final class AppSettings: ObservableObject {
    @Published var model: String {
        didSet { defaults.set(model, forKey: "model") }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        model = defaults.string(forKey: "model") ?? VisionModel.presets[0].id
    }
}
