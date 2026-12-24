import Foundation

/// How long one model takes, from the moment the picture is taken until its full answer has arrived, and what it costs.
struct ModelSpeed: Codable, Identifiable, Equatable {
    let id: String
    var count = 0
    var total: TimeInterval = 0
    var fastest: TimeInterval = 0
    var slowest: TimeInterval = 0
    var last: TimeInterval = 0
    var failures = 0
    /// Dollars, and the number of answers with a known price. Missing in data saved by older versions.
    var cost: Double?
    var paidAnswers: Int?

    var average: TimeInterval? { count == 0 ? nil : total / Double(count) }

    mutating func add(_ seconds: TimeInterval) {
        fastest = count == 0 ? seconds : min(fastest, seconds)
        slowest = max(slowest, seconds)
        last = seconds
        total += seconds
        count += 1
    }

    /// One line per fact, in the order VoiceOver should read them.
    var details: [String] {
        var lines: [String] = []
        if let average {
            lines.append("Average \(Self.text(average))")
            lines.append("Last \(Self.text(last))")
            lines.append("Fastest \(Self.text(fastest)), slowest \(Self.text(slowest))")
        }
        lines.append(count == 1 ? "1 answer" : "\(count) answers")
        if failures > 0 { lines.append(failures == 1 ? "1 failure" : "\(failures) failures") }
        if let cost, let paidAnswers, paidAnswers > 0 {
            lines.append("Cost \(Self.money(cost / Double(paidAnswers))) per answer, \(Self.money(cost)) in total")
        }
        return lines
    }

    static func money(_ dollars: Double) -> String {
        let english = Locale(identifier: "en_US")
        if dollars >= 1 { return String(format: "%.2f dollars", locale: english, dollars) }
        return String(format: dollars < 0.01 ? "%.3f cents" : "%.1f cents", locale: english, dollars * 100)
    }

    static func text(_ seconds: TimeInterval) -> String {
        String(format: "%.1f seconds", locale: Locale(identifier: "en_US"), seconds)
    }
}

/// The models used so far and their speed. Kept when the app closes.
@MainActor
final class SpeedLog: ObservableObject {
    @Published private(set) var models: [String: ModelSpeed]

    private static let storageKey = "modelSpeeds"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: Self.storageKey)
        models = saved.flatMap { try? JSONDecoder().decode([String: ModelSpeed].self, from: $0) } ?? [:]
    }

    /// Fastest average first. Models that only failed come last.
    var ranked: [ModelSpeed] {
        models.values.sorted {
            ($0.average ?? .infinity, $0.id) < ($1.average ?? .infinity, $1.id)
        }
    }

    func average(for model: String) -> TimeInterval? {
        models[model]?.average
    }

    func record(_ seconds: TimeInterval, for model: String) {
        models[model, default: ModelSpeed(id: model)].add(seconds)
        save()
    }

    func recordFailure(for model: String) {
        models[model, default: ModelSpeed(id: model)].failures += 1
        save()
    }

    func recordCost(_ dollars: Double, for model: String) {
        var speed = models[model, default: ModelSpeed(id: model)]
        speed.cost = (speed.cost ?? 0) + dollars
        speed.paidAnswers = (speed.paidAnswers ?? 0) + 1
        models[model] = speed
        save()
    }

    func clear() {
        models = [:]
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(models), forKey: Self.storageKey)
    }
}
