import XCTest
import SitlessKit
@testable import Sitless

@MainActor
final class TodayViewModelTests: XCTestCase {
    private static func isolatedStore() -> SettingsStore {
        let defaults = UserDefaults(suiteName: "TodayViewModelTests-\(UUID().uuidString)")!
        return SettingsStore(defaults: defaults)
    }

    /// Replaces the old denied-authorization test: read permission is not observable on Apple
    /// platforms, so an undecided prompt must lead to a request and then a normal load — never to
    /// a blocking screen.
    func testStartWithUndeterminedAuthorizationRequestsAccessThenLoadsWithoutTouchingRealHealthKit() async {
        let mock = MockHealthDataProvider(authorizationState: .notDetermined, standingIntervalsResult: .success([]))
        let viewModel = TodayViewModel(healthData: mock, settingsStore: Self.isolatedStore())

        await viewModel.start()

        XCTAssertEqual(mock.requestAuthorizationCallCount, 1)
        XCTAssertEqual(viewModel.state, .noData)
    }

    func testStartReflectsUnavailableAuthorization() async {
        let mock = MockHealthDataProvider(authorizationState: .unavailable)
        let viewModel = TodayViewModel(healthData: mock, settingsStore: Self.isolatedStore())

        await viewModel.start()

        XCTAssertEqual(viewModel.state, .unavailable)
    }

    func testStartWithNoStandingIntervalsShowsNoDataState() async {
        let mock = MockHealthDataProvider(authorizationState: .determined, standingIntervalsResult: .success([]))
        let viewModel = TodayViewModel(healthData: mock, settingsStore: Self.isolatedStore())

        await viewModel.start()

        XCTAssertEqual(viewModel.state, .noData)
        XCTAssertEqual(viewModel.todayStandingDuration, 0)
    }

    func testRefreshLoadsTodayStandingFromMock() async {
        let calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)
        // Clamped to startOfToday so this stays correct even when the test runs within the
        // first hour after midnight — a fixed "-3600s/-1800s" offset could otherwise land
        // partly or entirely on yesterday.
        let intervalStart = max(startOfToday, now.addingTimeInterval(-3600))
        let intervalEnd = max(startOfToday, now.addingTimeInterval(-1800))
        let interval = ActivityInterval(start: intervalStart, end: intervalEnd, state: .standing)
        let expectedDuration = intervalEnd.timeIntervalSince(intervalStart)
        let mock = MockHealthDataProvider(authorizationState: .determined, standingIntervalsResult: .success([interval]))
        let viewModel = TodayViewModel(healthData: mock, settingsStore: Self.isolatedStore(), calendar: calendar)

        await viewModel.refresh()

        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.status, .sitting(since: intervalEnd))
        XCTAssertEqual(viewModel.todayStandingDuration, expectedDuration, accuracy: 0.001)
    }

    func testRefreshSaysWhenTheWatchIsNotWorn() async {
        let now = Date()
        let stand = ActivityInterval(start: now.addingTimeInterval(-7200), end: now.addingTimeInterval(-7000), state: .standing)
        let mock = MockHealthDataProvider(
            authorizationState: .determined,
            standingIntervalsResult: .success([stand]),
            lastHeartRateSampleDateResult: .success(now.addingTimeInterval(-3600))
        )
        let viewModel = TodayViewModel(healthData: mock, settingsStore: Self.isolatedStore())

        await viewModel.refresh()

        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.status, .notWorn)
    }

    /// R45: a failing off-wrist source must leave the day exactly as it would have been —
    /// the feature can never make the Today screen worse than it was before it existed.
    func testFailingOffWristSourceLeavesTheDaySummaryUnchanged() async {
        struct SampleError: Error {}
        let calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)
        let intervalStart = max(startOfToday, now.addingTimeInterval(-3600))
        let intervalEnd = max(startOfToday, now.addingTimeInterval(-1800))
        let interval = ActivityInterval(start: intervalStart, end: intervalEnd, state: .standing)

        func viewModel(offWrist: Result<[DateInterval], Error>) -> TodayViewModel {
            let mock = MockHealthDataProvider(
                authorizationState: .determined,
                standingIntervalsResult: .success([interval]),
                offWristSpansResult: offWrist
            )
            return TodayViewModel(healthData: mock, settingsStore: Self.isolatedStore(), calendar: calendar)
        }

        let failing = viewModel(offWrist: .failure(SampleError()))
        let baseline = viewModel(offWrist: .success([]))
        await failing.refresh()
        await baseline.refresh()

        // The two refreshes each take their own `Date()`, so the observation windows differ by
        // microseconds — compare the classification and the arithmetic, not the exact boundaries.
        XCTAssertEqual(failing.state, baseline.state)
        XCTAssertEqual(failing.timeline.map(\.state), baseline.timeline.map(\.state))
        XCTAssertEqual(failing.status, baseline.status)
    }

    func testReloadGoalReflectsPersistedSettingsStoreChange() async {
        let store = Self.isolatedStore()
        let mock = MockHealthDataProvider(authorizationState: .determined, standingIntervalsResult: .success([]))
        let viewModel = TodayViewModel(healthData: mock, settingsStore: store)

        XCTAssertEqual(viewModel.standingGoal, StandingGoal.defaultGoal.duration)

        store.standingGoal = StandingGoal(duration: 4 * 3600)
        viewModel.reloadGoal()

        XCTAssertEqual(viewModel.standingGoal, 4 * 3600)
    }
}
