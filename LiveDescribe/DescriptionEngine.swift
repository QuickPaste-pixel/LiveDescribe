import QuartzCore
import UIKit

/// Takes a picture, has it described, speaks the answer, and repeats.
/// The next picture is taken while the current sentence is still being spoken,
/// just early enough for its description to be ready when the sentence ends.
@MainActor
final class DescriptionEngine: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var status = "Ready"
    @Published private(set) var lastDescription = ""

    private static let rememberedDescriptions = 3
    private static let retryDelays: [TimeInterval] = [1, 2, 4, 8]

    private let camera: FrameSource
    private let describer: Describer
    private let voice: Voice
    private let speeds: SpeedLog
    private let settings: AppSettings
    private let hasKey: () -> Bool
    private let wait: (TimeInterval) async -> Void

    private var loop: Task<Void, Never>?
    private var pending: Task<Reply, Error>?
    private var recent: [String] = []

    init(
        camera: FrameSource, describer: Describer, voice: Voice, speeds: SpeedLog, settings: AppSettings,
        hasKey: @escaping () -> Bool,
        wait: @escaping (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    ) {
        self.camera = camera
        self.describer = describer
        self.voice = voice
        self.speeds = speeds
        self.settings = settings
        self.hasKey = hasKey
        self.wait = wait
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        status = "Starting"
        recent = []
        UIApplication.shared.isIdleTimerDisabled = true
        loop = Task { await run() }
    }

    func stop(status: String = "Stopped") {
        guard isRunning else { return }
        loop?.cancel()
        pending?.cancel()
        pending = nil
        voice.stop()
        voice.releaseAudio()
        camera.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        isRunning = false
        self.status = status
    }

    private func run() async {
        var failures = 0
        do {
            guard hasKey() else { throw DescribeError.noKey }
            try await camera.start()
        } catch {
            await giveUp(error)
            return
        }
        while !Task.isCancelled {
            if recent.isEmpty { status = "Looking" }
            let answer = pending ?? ask()
            pending = answer
            do {
                let reply = try await answer.value
                guard !Task.isCancelled else { return }
                pending = nil
                failures = 0
                if case .description(let text) = reply, text != recent.last {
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
                if Self.isFinal(error) || failures == Self.retryDelays.count {
                    await giveUp(error)
                    return
                }
                status = Self.message(error) + " Trying again."
                if failures == 0 { await voice.speak(status, secondsBeforeEnd: 0) {} }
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
        await voice.speak(text, secondsBeforeEnd: expected + 0.3) { [weak self] in
            guard let self, self.isRunning else { return }
            self.pending = self.ask()
        }
    }

    private func ask() -> Task<Reply, Error> {
        let model = settings.model
        let instructions = settings.instructions
        let previous = recent
        return Task {
            let frame = try await camera.capture()
            do {
                let reply = try await describer.describe(frame.jpeg, model: model, instructions: instructions, previous: previous)
                try Task.checkCancellation()
                speeds.record(CACurrentMediaTime() - frame.capturedAt, for: model)
                return reply
            } catch {
                if !Task.isCancelled, error as? DescribeError != .settingsChanged { speeds.recordFailure(for: model) }
                throw error
            }
        }
    }

    private func giveUp(_ error: Error) async {
        guard !Task.isCancelled else { return }
        let message = Self.message(error)
        status = message
        await voice.speak(message, secondsBeforeEnd: 0) {}
        guard !Task.isCancelled else { return }
        stop(status: message)
    }

    private static func isFinal(_ error: Error) -> Bool {
        error is CameraError || (error as? DescribeError)?.isFinal == true
    }

    private static func message(_ error: Error) -> String {
        switch (error as? URLError)?.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: return "No internet connection."
        case .timedOut: return "The model took too long."
        case .some: return "Could not reach OpenRouter."
        case nil: return error.localizedDescription
        }
    }
}
