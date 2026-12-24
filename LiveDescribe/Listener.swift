import AVFoundation
import Speech

@MainActor
protocol Listener: AnyObject {
    /// Listens for one question and returns it, or an empty text when nothing was said.
    func listen() async throws -> String
    /// The person has finished asking.
    func finish()
    func cancel()
}

enum ListenError: LocalizedError {
    case noMicrophone, noSpeechRecognition, failed

    var errorDescription: String? {
        switch self {
        case .noMicrophone: return "Microphone access is off. Turn it on for LiveDescribe in the iPhone's Settings."
        case .noSpeechRecognition:
            return "Speech recognition is off. Turn it on for LiveDescribe in the iPhone's Settings, and check that Dictation is on."
        case .failed: return "The microphone could not be used."
        }
    }
}

/// Turns a spoken English question into text with Apple's speech recognition.
@MainActor
final class SpeechListener: Listener {
    private static let silenceAfterSpeech = 1.8
    private static let silenceAtStart = 8.0
    private static let longestQuestion = 30.0

    private let cues: CuePlayer
    /// New for every question, because an old one can keep an outdated microphone format.
    private var engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var result: CheckedContinuation<String, Error>?
    private var text = ""
    /// Raised for every question, so late answers and timers from an old one are ignored.
    private var number = 0
    private var silence: Task<Void, Never>?

    init(cues: CuePlayer) {
        self.cues = cues
    }

    func listen() async throws -> String {
        cancel()
        let mine = number
        guard await AVAudioApplication.requestRecordPermission() else { throw ListenError.noMicrophone }
        guard await Self.recognitionAllowed(),
              let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable
        else { throw ListenError.noSpeechRecognition }
        guard mine == number else { throw CancellationError() }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch { throw ListenError.failed }
        cues.play(.listening)
        // The question should not start with the sound of the tone.
        try? await Task.sleep(for: .seconds(0.25))
        guard mine == number else { throw CancellationError() }

        text = ""
        engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        self.request = request
        guard Self.record(engine, into: request) else {
            stopRecording()
            throw ListenError.failed
        }
        return try await withCheckedThrowingContinuation { continuation in
            result = continuation
            task = Self.recognize(request, with: recognizer) { [weak self] text, isFinal, failed in
                Task { @MainActor in self?.heard(text, isFinal: isFinal, failed: failed, number: mine) }
            }
            finish(after: Self.silenceAtStart, number: mine)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(Self.longestQuestion))
                if self?.number == mine { self?.finish() }
            }
        }
    }

    func finish() {
        guard result != nil, engine.isRunning else { return }
        silence?.cancel()
        stopRecording()
        cues.play(.heard)
        // The final text normally comes at once. Otherwise use what was understood so far.
        let mine = number
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if self.number == mine { self.complete(.success(self.text)) }
        }
    }

    func cancel() {
        stopRecording()
        complete(.failure(CancellationError()))
    }

    private func heard(_ new: String?, isFinal: Bool, failed: Bool, number: Int) {
        guard number == self.number, result != nil else { return }
        if let new, !new.isEmpty, new != text {
            text = new
            if engine.isRunning { finish(after: Self.silenceAfterSpeech, number: number) }
        }
        guard isFinal || failed else { return }
        // Silence is also reported as a failure, and then there is simply no text.
        stopRecording()
        complete(.success(text))
    }

    private func finish(after seconds: TimeInterval, number: Int) {
        silence?.cancel()
        silence = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled, self?.number == number { self?.finish() }
        }
    }

    private func stopRecording() {
        if engine.isRunning {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        request?.endAudio()
        request = nil
    }

    private func complete(_ outcome: Result<String, Error>) {
        number += 1
        silence?.cancel()
        task?.cancel()
        task = nil
        result?.resume(with: outcome)
        result = nil
    }

    // These callbacks arrive on other threads, so they are made outside the main actor.

    private nonisolated static func recognitionAllowed() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }

    private nonisolated static func record(_ engine: AVAudioEngine, into request: SFSpeechAudioBufferRecognitionRequest) -> Bool {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return false }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
        engine.prepare()
        do {
            try engine.start()
            return true
        } catch {
            input.removeTap(onBus: 0)
            return false
        }
    }

    private nonisolated static func recognize(
        _ request: SFSpeechAudioBufferRecognitionRequest, with recognizer: SFSpeechRecognizer,
        heard: @escaping @Sendable (String?, Bool, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            heard(result?.bestTranscription.formattedString, result?.isFinal ?? false, error != nil)
        }
    }
}
