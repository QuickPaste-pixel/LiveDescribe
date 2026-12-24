import AVFoundation
import simd
import XCTest
@testable import LiveDescribe

final class TurnDetectorTests: XCTestCase {
    private var detector = TurnDetector()
    private var time = 0.0

    override func setUp() {
        detector = TurnDetector()
        time = 0
    }

    /// Points the camera at a compass angle, and up or down, in degrees.
    private func point(_ across: Double, _ up: Double = 0, limit: Double = 30) -> TurnDetector.Event? {
        time += 0.05
        let a = across * .pi / 180, u = up * .pi / 180
        return detector.update(SIMD3(cos(u) * sin(a), cos(u) * cos(a), sin(u)), at: time, angle: limit)
    }

    func testWalkingSwayIsIgnored() {
        for i in 0..<400 { XCTAssertNil(point(12 * sin(Double(i) / 5), 6 * sin(Double(i) / 3))) }
    }

    func testARealTurnAndThenSteady() {
        XCTAssertNil(point(0))
        var events: [TurnDetector.Event] = []
        for i in 1...30 { if let event = point(Double(i) * 3) { events.append(event) } }
        XCTAssertEqual(events, [.turned], "It is not steady while still turning")
        for _ in 0..<10 { if let event = point(90) { events.append(event) } }
        XCTAssertEqual(events, [.turned, .steady])
        for _ in 0..<100 { XCTAssertNil(point(92)) }
    }

    func testTiltingDownToATableCounts() {
        XCTAssertNil(point(0, 0))
        XCTAssertEqual(point(0, -40), .turned)
    }

    func testNeverSteadyStillEnds() {
        XCTAssertNil(point(0))
        var events: [TurnDetector.Event] = []
        for i in 1...75 { if let event = point(Double(i) * 10) { events.append(event) } }
        XCTAssertEqual(Array(events.prefix(2)), [.turned, .steady])
    }

    func testSwitchedOff() {
        XCTAssertNil(point(0, limit: 0))
        XCTAssertNil(point(180, limit: 0))
    }

    func testSoundsAreValid() throws {
        for cue in Cue.allCases {
            let player = try AVAudioPlayer(data: Cues.wav(cue.notes))
            XCTAssertEqual(player.duration, 0.08 * Double(cue.notes.count), accuracy: 0.01)
        }
    }
}
