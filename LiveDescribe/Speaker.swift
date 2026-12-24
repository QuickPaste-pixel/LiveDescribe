import AVFoundation
import NaturalLanguage
import QuartzCore

protocol Voice: AnyObject {
    /// Speaks the text and returns when it has finished or was stopped.
    /// Calls `onNearEnd` once, when about `secondsBeforeEnd` of speech is left.
    @MainActor func speak(_ text: String, secondsBeforeEnd: TimeInterval, onNearEnd: @escaping @MainActor () -> Void) async
    @MainActor func stop()
    /// Gives the sound back to other apps.
    @MainActor func releaseAudio()
}

/// Speaks text aloud with the iPhone's built-in voices, using the voice and speed chosen in Settings.
@MainActor
final class Speaker: NSObject, Voice, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private let settings: AppSettings
    private var finished: CheckedContinuation<Void, Never>?
    private var onNearEnd: (@MainActor () -> Void)?
    private var secondsBeforeEnd: TimeInterval = 0
    private var startedAt: TimeInterval = 0
    /// Learned from the voice itself, so the estimate fits any voice.
    private var lettersPerSecond = 14.0
    /// Late callbacks from a stopped sentence must not affect the next one.
    private var utterance: AVSpeechUtterance?
    private var current: ObjectIdentifier? { utterance.map { ObjectIdentifier($0) } }

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String, secondsBeforeEnd: TimeInterval, onNearEnd: @escaping @MainActor () -> Void) async {
        stop()
        // The playback category keeps speech audible when the silent switch is on.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)

        self.secondsBeforeEnd = secondsBeforeEnd
        self.onNearEnd = onNearEnd
        startedAt = CACurrentMediaTime()
        let utterance = makeUtterance(text)
        self.utterance = utterance
        await withCheckedContinuation { continuation in
            finished = continuation
            synthesizer.speak(utterance)
        }
    }

    func makeUtterance(_ text: String) -> AVSpeechUtterance {
        let utterance = AVSpeechUtterance(string: text)
        // A voice can be deleted from the iPhone after it was chosen here.
        let chosen = settings.voice.isEmpty ? nil : AVSpeechSynthesisVoice(identifier: settings.voice)
        utterance.voice = Self.foreignVoice(for: text) ?? chosen ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = Float(settings.speechRate)
        return utterance
    }

    /// An English voice cannot read Arabic or French signs, so longer text in another language gets its own voice.
    private static func foreignVoice(for text: String) -> AVSpeechSynthesisVoice? {
        guard text.count >= 20 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let (language, certainty) = recognizer.languageHypotheses(withMaximum: 1).first,
              language != .english, certainty > 0.9 else { return nil }
        return AVSpeechSynthesisVoice(language: language.rawValue)
            ?? AVSpeechSynthesisVoice.speechVoices().first { $0.language.hasPrefix(language.rawValue + "-") }
    }

    func stop() {
        onNearEnd = nil
        utterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    func releaseAudio() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func finish() {
        finished?.resume()
        finished = nil
    }

    private func reached(_ position: Int, of length: Int) {
        let elapsed = CACurrentMediaTime() - startedAt
        if position > 20, elapsed > 1 { lettersPerSecond = Double(position) / elapsed }
        if Double(length - position) / lettersPerSecond <= secondsBeforeEnd { fireNearEnd() }
    }

    private func fireNearEnd() {
        let action = onNearEnd
        onNearEnd = nil
        action?()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance) {
        let length = (utterance.speechString as NSString).length
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in if self.current == id { self.reached(range.location, of: length) } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in if self.current == id { self.startedAt = CACurrentMediaTime() } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard self.current == id else { return }
            self.fireNearEnd()
            self.finish()
        }
    }
}
