import XCTest
@testable import LiveDescribe

@MainActor
final class SpeedLogTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "speed-tests")
        defaults.removePersistentDomain(forName: "speed-tests")
    }

    func testNumbersForOneModel() {
        let log = SpeedLog(defaults: defaults)
        [2.0, 1.0, 3.0].forEach { log.record($0, for: "a") }
        log.recordFailure(for: "a")
        XCTAssertEqual(log.ranked.first?.details, [
            "Average 2.0 seconds", "Last 3.0 seconds", "Fastest 1.0 seconds, slowest 3.0 seconds", "3 answers", "1 failure",
        ])
    }

    func testFastestFirstAndOnlyFailedLast() {
        let log = SpeedLog(defaults: defaults)
        log.recordFailure(for: "broken")
        log.record(3, for: "slow")
        log.record(1, for: "quick")
        XCTAssertEqual(log.ranked.map(\.id), ["quick", "slow", "broken"])
        XCTAssertEqual(log.ranked.last?.details, ["0 answers", "1 failure"])
    }

    func testCost() {
        let log = SpeedLog(defaults: defaults)
        log.record(1, for: "a")
        log.recordCost(0.0002, for: "a")
        log.recordCost(0.0004, for: "a")
        XCTAssertEqual(log.ranked.first?.details.last, "Cost 0.030 cents per answer, 0.060 cents in total")
        XCTAssertEqual(ModelSpeed.money(0.052), "5.2 cents")
        XCTAssertEqual(ModelSpeed.money(1.5), "1.50 dollars")
    }

    func testKeepsSpeedsSavedByVersion03() {
        let old = #"{"a":{"id":"a","count":2,"total":3,"fastest":1,"slowest":2,"last":2,"failures":0}}"#
        defaults.set(Data(old.utf8), forKey: "modelSpeeds")
        XCTAssertEqual(SpeedLog(defaults: defaults).average(for: "a"), 1.5)
    }

    func testSurvivesRestartAndClears() {
        SpeedLog(defaults: defaults).record(1.5, for: "a")
        let reopened = SpeedLog(defaults: defaults)
        XCTAssertEqual(reopened.average(for: "a"), 1.5)
        reopened.clear()
        XCTAssertTrue(SpeedLog(defaults: defaults).models.isEmpty)
    }
}
