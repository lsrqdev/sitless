import Foundation

/// The one answer Sitless gives: how long the person has been sitting. The iPhone, the Watch, the
/// watch face and the reminder all use this type, so they can never disagree.
public enum SittingStatus: Equatable, Sendable {
    /// Nothing since `since` shows the person on their feet.
    case sitting(since: Date)
    /// Heart-rate data stopped a while ago, so the watch is off the wrist.
    case notWorn
    /// No stand was recorded in the lookback window.
    case noData

    /// How far back to look for the last stand.
    public static let lookback: TimeInterval = 24 * 3600

    /// Heart-rate silence longer than this means the watch is not being worn. Deliberately longer
    /// than `HealthKitManager.offWristHeartRateGap`: samples reach the iPhone minutes late, and a
    /// worn watch measures less often when its wearer sits still. A short threshold would restart
    /// the count for somebody who never stood up.
    public static let offWristThreshold: TimeInterval = 45 * 60

    /// Counts from the latest of: the last stand, the end of the last sleep, and the last time the
    /// watch went back on the wrist. A night in bed or a watch on its charger is not sitting.
    public static func resolve(
        standing: [ActivityInterval],
        sleep: [ActivityInterval],
        offWrist: [DateInterval],
        lastHeartRate: Date?,
        now: Date
    ) -> SittingStatus {
        // No heart rate at all is not evidence of a watch taken off: there may be no watch.
        if let lastHeartRate, now.timeIntervalSince(lastHeartRate) > offWristThreshold {
            return .notWorn
        }
        guard let lastStand = standing.map(\.end).max() else { return .noData }
        let wakeUps = sleep.map(\.end)
        let putBackOn = offWrist.filter { $0.duration >= offWristThreshold }.map(\.end)
        let since = (wakeUps + putBackOn).reduce(lastStand) { max($0, $1) }
        return .sitting(since: min(since, now))
    }

    /// Reads the inputs from Apple Health. Only the standing query can fail the load; the others
    /// refine the answer, so a failure there is treated as having no such data.
    public static func load(from healthData: HealthDataProviding, now: Date = Date()) async throws -> SittingStatus {
        let window = DateInterval(start: now.addingTimeInterval(-lookback), end: now)
        let standing = try await healthData.standingIntervals(in: window)
        let sleep = (try? await healthData.sleepIntervals(in: window)) ?? []
        let offWrist = (try? await healthData.offWristSpans(in: window)) ?? []
        let lastHeartRate = try? await healthData.lastHeartRateSampleDate(in: window)
        return resolve(
            standing: standing, sleep: sleep, offWrist: offWrist, lastHeartRate: lastHeartRate, now: now
        )
    }

    /// The number to show at `date`: "52m", "1h 5m", or a dash when there is nothing to count.
    public func text(at date: Date) -> String {
        guard case .sitting(let since) = self else { return "—" }
        let minutes = max(0, Int(date.timeIntervalSince(since)) / 60)
        return minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h \(minutes % 60)m"
    }
}
