import Foundation

@MainActor
final class AppSettings: ObservableObject {
    static let speechRates = 0.1...1.0

    @Published var model: String {
        didSet { defaults.set(model, forKey: "model") }
    }
    /// The identifier of the chosen voice. Empty means the standard US English voice.
    @Published var voice: String {
        didSet { defaults.set(voice, forKey: "voice") }
    }
    /// The iPhone's own scale: 0.5 is normal, 1 is the fastest.
    @Published var speechRate: Double {
        didSet { defaults.set(speechRate, forKey: "speechRate") }
    }
    /// How far the phone must turn, in degrees, to start a new description. Zero switches this off.
    @Published var turnAngle: Double {
        didSet { defaults.set(turnAngle, forKey: "turnAngle") }
    }
    /// Skips the model when the picture has not changed.
    @Published var saveWhenStill: Bool {
        didSet { defaults.set(saveWhenStill, forKey: "saveWhenStill") }
    }
    /// What the person typed. The original is not stored, so a later version of the app can improve it.
    @Published var prompt: String {
        didSet {
            if instructions == OpenRouter.originalPrompt {
                defaults.removeObject(forKey: "prompt")
            } else {
                defaults.set(prompt, forKey: "prompt")
            }
        }
    }

    /// The prompt to send. An empty one would leave the model without any instructions.
    var instructions: String {
        prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? OpenRouter.originalPrompt : prompt
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        model = defaults.string(forKey: "model") ?? VisionModel.presets[0].id
        voice = defaults.string(forKey: "voice") ?? ""
        speechRate = defaults.object(forKey: "speechRate") as? Double ?? 0.5
        turnAngle = defaults.object(forKey: "turnAngle") as? Double ?? 30
        saveWhenStill = defaults.object(forKey: "saveWhenStill") as? Bool ?? true
        prompt = defaults.string(forKey: "prompt") ?? OpenRouter.originalPrompt
    }
}
