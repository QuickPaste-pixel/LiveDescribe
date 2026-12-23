import Foundation

enum Reply: Equatable {
    case description(String)
    /// Nothing important changed since the last description.
    case same
}

protocol Describer {
    func describe(_ jpeg: Data, model: String, instructions: String, previous: [String]) async throws -> Reply
}

enum DescribeError: LocalizedError, Equatable {
    case noKey, badKey, noCredit, busy, emptyReply, server(Int, String)
    /// The model refused the "don't think first" setting. Another one will be used from now on, so ask again.
    case settingsChanged

    /// Trying again cannot fix these.
    var isFinal: Bool {
        switch self {
        case .noKey, .badKey, .noCredit: return true
        case .server(let code, _): return [400, 403, 404].contains(code)
        default: return false
        }
    }

    var errorDescription: String? {
        switch self {
        case .noKey: return "Add your OpenRouter key in Settings first."
        case .badKey: return "OpenRouter did not accept your key. Check it in Settings."
        case .noCredit: return "Your OpenRouter credit has run out."
        case .busy: return "The model is busy."
        case .emptyReply: return "The model gave an empty answer."
        case .server(let code, let message): return "OpenRouter error \(code). \(message)"
        case .settingsChanged: return "Adjusting to this model."
        }
    }
}

final class OpenRouter: Describer {
    /// Can be changed in Settings.
    static let originalPrompt = """
    You are the eyes of a blind person who is holding a phone camera. Describe what the camera sees now, in English.
    Use one or two short sentences, at most 35 words. Start with the most important thing. \
    Say where things are: left, right, ahead, near or far.
    Only say what you can clearly see. If something is not clear, say it is unclear. Never guess. \
    If the whole picture is too dark, blurred or covered, say so.
    Do not start with "the image shows" or similar words. Use plain text without symbols or lists.
    """

    private let session: URLSession
    private let key: () -> String?
    private let base = URL(string: "https://openrouter.ai/api/v1/")!
    private let lock = NSLock()
    /// How many reasoning settings each model has refused so far.
    private var refused = ["google/gemini-3.5-flash-lite": 1]

    /// Thinking first makes a model slow, so ask for none, then for as little as possible, then don't mention it.
    private static let efforts: [String?] = ["none", "minimal", nil]

    init(session: URLSession = .shared, key: @escaping () -> String?) {
        self.session = session
        self.key = key
    }

    func describe(_ jpeg: Data, model: String, instructions: String, previous: [String]) async throws -> Reply {
        guard let key = key(), !key.isEmpty else { throw DescribeError.noKey }
        let level = lock.withLock { refused[model] ?? 0 }

        var request = URLRequest(url: base.appendingPathComponent("chat/completions"), timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try Self.body(jpeg, model: model, instructions: instructions, previous: previous, effort: Self.efforts[level])

        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 400, level + 1 < Self.efforts.count, Self.message(in: data).lowercased().contains("reasoning") {
            lock.withLock { refused[model] = level + 1 }
            throw DescribeError.settingsChanged
        }
        return try Self.parse(data, code: code)
    }

    /// Asks OpenRouter whether the key works, without spending credit.
    func checkKey() async throws {
        guard let key = key(), !key.isEmpty else { throw DescribeError.noKey }
        var request = URLRequest(url: base.appendingPathComponent("key"), timeoutInterval: 20)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code != 200 { throw Self.error(code, data) }
    }

    static func body(_ jpeg: Data, model: String, instructions: String, previous: [String], effort: String?) throws -> Data {
        // Not part of the prompt that can be changed, because the app depends on the answer SAME.
        var question = "Describe what the camera sees now."
        if !previous.isEmpty {
            question = "Your last descriptions, oldest first:\n" + previous.map { "- \($0)" }.joined(separator: "\n")
                + "\n\nDo not repeat them. Say only what is new or has changed now. "
                + "If nothing important has changed, answer with exactly one word: SAME"
        }
        var body: [String: Any] = [
            "model": model,
            "max_tokens": 400,
            "provider": ["sort": "latency"],
            "messages": [
                ["role": "system", "content": instructions],
                ["role": "user", "content": [
                    ["type": "text", "text": question],
                    ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + jpeg.base64EncodedString()]],
                ] as [[String: Any]]],
            ] as [[String: Any]],
        ]
        if let effort { body["reasoning"] = ["effort": effort] }
        return try JSONSerialization.data(withJSONObject: body)
    }

    static func parse(_ data: Data, code: Int) throws -> Reply {
        guard code == 200 else { throw error(code, data) }
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        // OpenRouter can answer 200 and still report that the model failed.
        if let failure = json?["error"] as? [String: Any] {
            throw error(failure["code"] as? Int ?? 0, data)
        }
        let choice = (json?["choices"] as? [[String: Any]])?.first
        let content = (choice?["message"] as? [String: Any])?["content"] as? String ?? ""
        let text = content.replacingOccurrences(of: "*", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { throw DescribeError.emptyReply }
        if text.trimmingCharacters(in: .punctuationCharacters).uppercased() == "SAME" { return .same }
        return .description(text)
    }

    private static func error(_ code: Int, _ data: Data) -> DescribeError {
        switch code {
        case 401: return .badKey
        case 402: return .noCredit
        case 429, 503: return .busy
        default: return .server(code, String(message(in: data).prefix(200)))
        }
    }

    private static func message(in data: Data) -> String {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let failure = json?["error"] as? [String: Any]
        let details = (failure?["metadata"] as? [String: Any])?["raw"] as? String
        return [failure?["message"] as? String, details].compactMap { $0 }.joined(separator: " ")
    }
}
