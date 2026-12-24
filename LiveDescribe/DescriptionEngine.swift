import QuartzCore
import UIKit

/// Takes a picture, has it described, speaks the answer, and repeats.
/// The next picture is taken while the current sentence is still being spoken,
/// just early enough for its description to be ready when the sentence ends.
/// A real turn of the phone interrupts this, and so does a question.
@MainActor
final class DescriptionEngine: ObservableObject {
    enum Activity { case idle, describing, listening, answering }
    enum Request { case question, readText }

    /// Everything the engine works with, so tests can replace it.
    struct Parts {
        let camera: FrameSource
        let describer: Describer
        let voice: Voice
        let motion: MotionSource
        let listener: Listener
        let cues: CuePlayer
    }

    @Published private(set) var activity = Activity.idle
    @Published private(set) var status = "Ready"
    @Published private(set) var lastDescription = ""
    /// Dollars, since the app was last started from "Ready" or "Stopped".
    @Published private(set) var sessionCost = 0.0

    var isRunning: Bool { activity != .idle }

    private static let rememberedDescriptions = 3
    private static let retryDelays: [TimeInterval] = [1, 2, 4, 8]
    private static let offlineDelay: TimeInterval = 3
    private static let offlineTries = 40
    /// Even when nothing seems to move, ask the model again after this time.
    private static let longestStillTime: TimeInterval = 15

    private let parts: Parts
    private let speeds: SpeedLog
    private let settings: AppSettings
    private let hasKey: () -> Bool
    private let wait: (TimeInterval) async -> Void

    private struct Answer {
        let reply: Reply
        let direction: SIMD3<Double>?
    }

    private var work: Task<Void, Never>?
    private var pending: Task<Answer, Error>?
    private var recent: [String] = []
    private var lastSent: Frame?
    private var resumeDescribing = false

    init(
        parts: Parts, speeds: SpeedLog, settings: AppSettings, hasKey: @escaping () -> Bool,
        wait: @escaping (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    ) {
        self.parts = parts
        self.speeds = speeds
        self.settings = settings
        self.hasKey = hasKey
        self.wait = wait
    }

    // MARK: Controls

    func start() {
        guard !isRunning else { return }
        wakeUp()
        activity = .describing
        work = Task { await begin() }
    }

    func stop(status: String = "Stopped") {
        guard isRunning else { return }
        cancelWork()
        parts.motion.stop()
        parts.voice.releaseAudio()
        parts.camera.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        activity = .idle
        self.status = status
    }

    /// Interrupts the descriptions, answers, and then carries on with them if they were running.
    func ask(_ request: Request) {
        if isRunning {
            resumeDescribing = resumeDescribing || activity == .describing
        } else {
            wakeUp()
            resumeDescribing = false
        }
        cancelWork()
        parts.motion.stop()
        activity = request == .question ? .listening : .answering
        work = Task { await answer(request) }
    }

    func finishQuestion() {
        if activity == .listening { parts.listener.finish() }
    }

    private func wakeUp() {
        status = "Starting"
        sessionCost = 0
        UIApplication.shared.isIdleTimerDisabled = true
    }

    private func cancelWork() {
        work?.cancel()
        pending?.cancel()
        pending = nil
        parts.listener.cancel()
        parts.voice.stop()
    }

    // MARK: Descriptions

    private func begin() async {
        resumeDescribing = false
        do {
            guard hasKey() else { throw DescribeError.noKey }
            try await parts.camera.start()
        } catch {
            await giveUp(error)
            return
        }
        guard !Task.isCancelled else { return }
        parts.motion.start(angle: { [settings] in settings.turnAngle }) { [weak self] in self?.phone($0) }
        forgetView()
        await describe()
    }

    private func phone(_ event: TurnDetector.Event) {
        guard activity == .describing else { return }
        switch event {
        case .turned:
            cancelWork()
            status = "Turning"
            parts.cues.play(.turned)
        case .steady:
            forgetView()
            work = Task { await describe() }
        }
    }

    /// A new view must be described in full, not only what changed.
    private func forgetView() {
        recent = []
        lastSent = nil
    }

    private func describe() async {
        var failures = 0
        var offline = 0
        while !Task.isCancelled {
            if recent.isEmpty, offline == 0 { status = "Looking" }
            let next = pending ?? look()
            pending = next
            do {
                let answer = try await next.value
                guard !Task.isCancelled else { return }
                pending = nil
                failures = 0
                if offline > 0 {
                    offline = 0
                    await parts.voice.speak("The internet is back.", secondsBeforeEnd: 0) {}
                    guard !Task.isCancelled else { return }
                }
                parts.motion.setReference(answer.direction)
                if case .description(let text) = answer.reply, text != recent.last {
                    await say(text)
                } else {
                    status = "No change"
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    await wait(2)
                }
            } catch {
                guard !Task.isCancelled else { return }
                pending = nil
                if error as? DescribeError == .settingsChanged { continue }
                if Self.isOffline(error), offline < Self.offlineTries {
                    offline += 1
                    status = "No internet connection. Waiting for it to come back."
                    if offline == 1 { await parts.voice.speak(status, secondsBeforeEnd: 0) {} }
                    guard !Task.isCancelled else { return }
                    await wait(Self.offlineDelay)
                    continue
                }
                if Self.isFinal(error) || Self.isOffline(error) || failures == Self.retryDelays.count {
                    await giveUp(error)
                    return
                }
                status = Self.message(error) + " Trying again."
                if failures == 0 { await parts.voice.speak(status, secondsBeforeEnd: 0) {} }
                guard !Task.isCancelled else { return }
                await wait(Self.retryDelays[failures])
                failures += 1
            }
        }
    }

    private func say(_ text: String) async {
        recent = (recent + [text]).suffix(Self.rememberedDescriptions)
        lastDescription = text
        status = "Speaking"
        let expected = speeds.average(for: settings.model) ?? 2
        await parts.voice.speak(text, secondsBeforeEnd: expected + 0.3) { [weak self] in
            guard let self, self.activity == .describing else { return }
            self.pending = self.look()
        }
    }

    private func look() -> Task<Answer, Error> {
        let model = settings.model
        let instructions = settings.instructions
        let previous = recent
        return Task {
            try Task.checkCancellation()
            let frame = try await parts.camera.capture(detailed: false)
            let direction = parts.motion.direction
            if settings.saveWhenStill, !previous.isEmpty, let lastSent, frame.looksLike(lastSent),
               frame.capturedAt - lastSent.capturedAt < Self.longestStillTime {
                return Answer(reply: .same, direction: direction)
            }
            do {
                let result = try await parts.describer.describe(
                    frame.jpeg, model: model, instructions: instructions, previous: previous)
                try Task.checkCancellation()
                speeds.record(CACurrentMediaTime() - frame.capturedAt, for: model)
                paid(result.cost, for: model)
                lastSent = frame
                return Answer(reply: result.value, direction: direction)
            } catch {
                if !Task.isCancelled, error as? DescribeError != .settingsChanged, !Self.isOffline(error) {
                    speeds.recordFailure(for: model)
                }
                throw error
            }
        }
    }

    private func paid(_ cost: Double?, for model: String) {
        guard let cost else { return }
        sessionCost += cost
        speeds.recordCost(cost, for: model)
    }

    // MARK: Questions

    private func answer(_ request: Request) async {
        var failure: String?
        do {
            guard hasKey() else { throw DescribeError.noKey }
            status = request == .question ? "Listening" : "Looking"
            try await parts.camera.start()
            try Task.checkCancellation()
            var question = OpenRouter.readTextQuestion
            if request == .question {
                question = try await parts.listener.listen()
                try Task.checkCancellation()
                activity = .answering
            }
            if question.isEmpty {
                status = "I did not hear a question."
                await parts.voice.speak(status, secondsBeforeEnd: 0) {}
            } else {
                status = "Looking"
                // The picture is taken after the question, when the phone points at the right thing.
                let frame = try await parts.camera.capture(detailed: true)
                let text = try await reply(to: question, about: frame.jpeg)
                try Task.checkCancellation()
                lastDescription = text
                status = "Speaking"
                await parts.voice.speak(text, secondsBeforeEnd: 0) {}
            }
        } catch {
            guard !Task.isCancelled else { return }
            let message = Self.message(error)
            failure = message
            status = message
            await parts.voice.speak(message, secondsBeforeEnd: 0) {}
        }
        guard !Task.isCancelled else { return }
        if resumeDescribing {
            activity = .describing
            await begin()
        } else {
            stop(status: failure ?? "Ready")
        }
    }

    private func reply(to question: String, about jpeg: Data) async throws -> String {
        let model = settings.model
        while true {
            do {
                let result = try await parts.describer.answer(question, about: jpeg, model: model)
                paid(result.cost, for: model)
                return result.value
            } catch DescribeError.settingsChanged {
                try Task.checkCancellation()
            }
        }
    }

    // MARK: Problems

    private func giveUp(_ error: Error) async {
        guard !Task.isCancelled else { return }
        let message = Self.message(error)
        status = message
        await parts.voice.speak(message, secondsBeforeEnd: 0) {}
        guard !Task.isCancelled else { return }
        stop(status: message)
    }

    private static func isFinal(_ error: Error) -> Bool {
        error is CameraError || (error as? DescribeError)?.isFinal == true
    }

    private static func isOffline(_ error: Error) -> Bool {
        switch (error as? URLError)?.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: return true
        default: return false
        }
    }

    private static func message(_ error: Error) -> String {
        if isOffline(error) { return "No internet connection." }
        switch (error as? URLError)?.code {
        case .timedOut: return "The model took too long."
        case .some: return "Could not reach OpenRouter."
        case nil: return error.localizedDescription
        }
    }
}
