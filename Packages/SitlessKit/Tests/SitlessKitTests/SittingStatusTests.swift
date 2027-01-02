import XCTest
@testable import SitlessKit

final class SittingStatusTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

    private func interval(_ from: Double, _ to: Double, _ state: ActivityState) -> ActivityInterval {
        ActivityInterval(start: ago(from), end: ago(to), state: state)
    }

    private func resolve(
        standing: [ActivityInterval] = [],
        sleep: [ActivityInterval] = [],
        offWrist: [DateInterval] = [],
        lastHeartRate: Date? = nil
    ) -> SittingStatus {
        .resolve(standing: standing, sleep: sleep, offWrist: offWrist, lastHeartRate: lastHeartRate, now: now)
    }

    func testCountsFromTheLatestStand() {
        let status = resolve(standing: [interval(52, 50, .standing), interval(200, 190, .standing)])
        XCTAssertEqual(status, .sitting(since: ago(50)))
    }

    func testCountsFromWakingUpWhenThatIsLater() {
        let status = resolve(standing: [interval(600, 590, .standing)], sleep: [interval(580, 20, .sleep)])
        XCTAssertEqual(status, .sitting(since: ago(20)))
    }

    func testLongOffWristStretchRestartsTheCountButAShortOneDoesNot() {
        let stand = [interval(200, 190, .standing)]
        let long = DateInterval(start: ago(100), end: ago(40))
        let short = DateInterval(start: ago(70), end: ago(40))
        XCTAssertEqual(resolve(standing: stand, offWrist: [long]), .sitting(since: ago(40)))
        XCTAssertEqual(resolve(standing: stand, offWrist: [short]), .sitting(since: ago(190)))
    }

    func testStaleHeartRateMeansNotWorn() {
        let stand = [interval(100, 90, .standing)]
        XCTAssertEqual(resolve(standing: stand, lastHeartRate: ago(46)), .notWorn)
        XCTAssertEqual(resolve(standing: stand, lastHeartRate: ago(44)), .sitting(since: ago(90)))
    }

    func testNoStandIsNoData() {
        XCTAssertEqual(resolve(), .noData)
    }

    func testLoadSurvivesFailuresInEverythingButStanding() async throws {
        struct SampleError: Error {}
        let mock = MockHealthDataProvider(
            standingIntervalsResult: .success([interval(52, 50, .standing)]),
            sleepIntervalsResult: .failure(SampleError()),
            offWristSpansResult: .failure(SampleError()),
            lastHeartRateSampleDateResult: .failure(SampleError())
        )
        let status = try await SittingStatus.load(from: mock, now: now)
        XCTAssertEqual(status, .sitting(since: ago(50)))
    }

    func testText() {
        XCTAssertEqual(SittingStatus.sitting(since: ago(52)).text(at: now), "52m")
        XCTAssertEqual(SittingStatus.sitting(since: ago(65)).text(at: now), "1h 5m")
        XCTAssertEqual(SittingStatus.notWorn.text(at: now), "—")
    }
}
