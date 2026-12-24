import XCTest
@testable import LiveDescribe

/// Answers requests inside the test, so nothing reaches the internet.
final class StubServer: URLProtocol {
    static var answers: [(Int, String)] = []
    static var bodies: [[String: Any]] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        var data = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let n = stream.read(&buffer, maxLength: buffer.count), n > 0 { data.append(buffer, count: n) }
        }
        Self.bodies.append((try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:])
        let (code, text) = Self.answers.removeFirst()
        let response = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class OpenRouterTests: XCTestCase {
    private var router: OpenRouter!

    override func setUp() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        StubServer.answers = []
        StubServer.bodies = []
        router = OpenRouter(session: URLSession(configuration: configuration)) { "test-key" }
    }

    private func answer(_ text: String) -> (Int, String) {
        (200, #"{"choices":[{"message":{"content":"\#(text)"}}],"usage":{"cost":0.0004}}"#)
    }

    private func assertFails(_ expected: DescribeError, model: String = "m", line: UInt = #line) async {
        do {
            _ = try await router.describe(Data([1]), model: model, instructions: "Be brief.", previous: [])
            XCTFail("Expected \(expected)", line: line)
        } catch {
            XCTAssertEqual(error as? DescribeError, expected, line: line)
        }
    }

    func testDescriptionAndRequest() async throws {
        StubServer.answers = [answer("A **door** ahead.")]
        let reply = try await router.describe(Data([1, 2]), model: "m", instructions: "Be brief.", previous: ["A wall."])
        XCTAssertEqual(reply.value, .description("A door ahead."))
        XCTAssertEqual(reply.cost, 0.0004)

        let body = try XCTUnwrap(StubServer.bodies.first)
        XCTAssertEqual(body["model"] as? String, "m")
        XCTAssertEqual((body["reasoning"] as? [String: String])?["effort"], "none")
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        let parts = try XCTUnwrap(messages.last?["content"] as? [[String: Any]])
        XCTAssertEqual(messages.first?["content"] as? String, "Be brief.")
        // The app relies on these words, whatever the prompt says.
        let question = try XCTUnwrap(parts[0]["text"] as? String)
        XCTAssertTrue(question.contains("A wall.") && question.contains("exactly one word: SAME"), question)
        XCTAssertEqual((parts[1]["image_url"] as? [String: String])?["url"], "data:image/jpeg;base64,AQI=")
    }

    func testSame() async throws {
        StubServer.answers = [answer("Same.")]
        let reply = try await router.describe(Data(), model: "m", instructions: "Be brief.", previous: ["A wall."])
        XCTAssertEqual(reply.value, .same)
    }

    func testQuestion() async throws {
        StubServer.answers = [answer("Yes, it is open.")]
        let reply = try await router.answer("Is it open?", about: Data([1]), model: "m")
        XCTAssertEqual(reply.value, "Yes, it is open.")
        let messages = try XCTUnwrap(StubServer.bodies.first?["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.first?["content"] as? String, OpenRouter.questionInstructions)
        let parts = try XCTUnwrap(messages.last?["content"] as? [[String: Any]])
        XCTAssertEqual(parts.first?["text"] as? String, "Is it open?")
    }

    func testSpendingAlsoChecksTheKey() async throws {
        StubServer.answers = [(200, #"{"data":{"usage_daily":0.05,"usage_monthly":1.5}}"#), (401, "{}")]
        let spending = try await router.spending()
        XCTAssertEqual(spending, Spending(today: 0.05, month: 1.5))
        do {
            _ = try await router.spending()
            XCTFail("A bad key must fail")
        } catch { XCTAssertEqual(error as? DescribeError, .badKey) }
    }

    func testErrors() async {
        StubServer.answers = [
            (401, "{}"), (402, "{}"), (429, "{}"), answer(""),
            (200, #"{"error":{"code":502,"message":"Down"}}"#),
        ]
        await assertFails(.badKey)
        await assertFails(.noCredit)
        await assertFails(.busy)
        await assertFails(.emptyReply)
        await assertFails(.server(502, "Down"))
    }

    func testModelThatMustThinkGetsTheLowestSetting() async throws {
        StubServer.answers = [(400, #"{"error":{"message":"Reasoning is mandatory"}}"#), answer("A door.")]
        await assertFails(.settingsChanged)
        _ = try await router.describe(Data(), model: "m", instructions: "Be brief.", previous: [])
        XCTAssertEqual((StubServer.bodies.last?["reasoning"] as? [String: String])?["effort"], "minimal")
    }
}
