import Foundation
import Observation
import SitlessKit

@MainActor
@Observable
final class TodayViewModel {
    enum LoadState: Equatable {
        case loading
        case unavailable
        case noData
        case loaded
        case queryFailure
    }

    private(set) var state: LoadState = .loading
    private(set) var status: SittingStatus = .noData
    private(set) var todayStandingDuration: TimeInterval = 0
    private(set) var standingGoal: TimeInterval
    private(set) var timeline: [ActivityInterval] = []
    private(set) var todayWindow: DateInterval = DateInterval(start: .distantPast, end: .distantPast)

    let healthData: HealthDataProviding
    private let settingsStore: SettingsStore
    private let activityCalculator: ActivityCalculating
    private let calendar: Calendar

    init(
        healthData: HealthDataProviding,
        settingsStore: SettingsStore = SettingsStore(),
        activityCalculator: ActivityCalculating = ActivityCalculator(),
        calendar: Calendar = .current
    ) {
        self.healthData = healthData
        self.settingsStore = settingsStore
        self.activityCalculator = activityCalculator
        self.calendar = calendar
        self.standingGoal = settingsStore.standingGoal.duration
    }

    /// Re-reads the persisted standing goal without touching HealthKit. Call this when Settings
    /// closes, so a changed goal shows up immediately.
    func reloadGoal() {
        standingGoal = settingsStore.standingGoal.duration
    }

    /// Requests HealthKit authorization if it hasn't been decided yet, then loads today's data.
    ///
    /// Once the prompt has been answered the screen always loads: Apple never tells an app whether
    /// a read was granted, so a denied read is indistinguishable from an empty Health database and
    /// the no-data message — not a blocking one — is the honest thing to show.
    func start() async {
        let authorization = await healthData.authorizationState
        guard authorization != .unavailable else {
            state = .unavailable
            return
        }
        if authorization == .notDetermined {
            do {
                try await healthData.requestAuthorization()
            } catch {
                state = .queryFailure
                return
            }
        }
        await refresh()
    }

    /// Keeps the current numbers on screen while it loads, because it runs every minute.
    func refresh() async {
        reloadGoal()
        let now = Date()
        let window = DateInterval(start: calendar.startOfDay(for: now), end: now)

        do {
            let status = try await SittingStatus.load(from: healthData, now: now)
            let standing = try await healthData.standingIntervals(in: window)
            guard status != .noData || !standing.isEmpty else {
                self.status = .noData
                todayStandingDuration = 0
                timeline = []
                state = .noData
                return
            }

            async let activity = healthData.activityIntervals(in: window)
            async let sleep = healthData.sleepIntervals(in: window)
            // R45: a failure here degrades to no spans at all, leaving the timeline as it would
            // have been without off-wrist detection.
            async let offWrist = healthData.offWristSpans(in: window)

            let summary = activityCalculator.summarize(
                standing: standing,
                activity: try await activity,
                sleep: try await sleep,
                offWrist: (try? await offWrist) ?? [],
                steps: nil,
                standHours: nil,
                observationWindow: window,
                calendar: calendar
            )
            self.status = status
            todayStandingDuration = ActivityCalculator.totalDuration(of: standing, in: window)
            timeline = summary.timeline
            todayWindow = window
            state = .loaded
        } catch {
            state = .queryFailure
        }
    }
}
