import Foundation
import UserNotifications

/// Testability seam over `UNUserNotificationCenter` — its real implementation already matches
/// this signature exactly, so no adapter type is needed for production use.
public protocol NotificationCenterScheduling {
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
    func add(_ request: UNNotificationRequest, withCompletionHandler completionHandler: (@Sendable ((any Error)?) -> Void)?)
}

extension UNUserNotificationCenter: NotificationCenterScheduling {}

/// Snapshot of the conditions `NotificationManager` consults when timing a reminder
/// (R32, R52). Built by the app layer from HealthKit sleep/workout data, heart-rate recency and
/// `MotionManager`'s driving signal; kept as plain data here so the suppression logic below is
/// unit-testable without HealthKit or CoreMotion.
public struct SuppressionSnapshot: Sendable {
    public var isAsleep: Bool
    public var isInWorkout: Bool
    public var isLikelyDriving: Bool
    /// Whether the watch appears not to be on the user's wrist right now (R52). A reminder about
    /// sitting still is meaningless while the device is on a charger or a nightstand, so this
    /// delays the reminder like the other three flags. Defaults to `false`, which keeps every
    /// existing call site and the iPhone-only user's behaviour unchanged.
    public var isOffWrist: Bool

    public init(
        isAsleep: Bool = false,
        isInWorkout: Bool = false,
        isLikelyDriving: Bool = false,
        isOffWrist: Bool = false
    ) {
        self.isAsleep = isAsleep
        self.isInWorkout = isInWorkout
        self.isLikelyDriving = isLikelyDriving
        self.isOffWrist = isOffWrist
    }

    /// Whether any condition calls for delaying the reminder.
    public var isSuppressing: Bool {
        isAsleep || isInWorkout || isLikelyDriving || isOffWrist
    }
}

/// Owns exactly one pending inactivity-reminder notification, identified by `requestIdentifier`
/// (R31). Every reschedule cancels the pending request and, unless reminders are off, adds a new
/// one. Suppressing conditions and quiet hours delay a reminder; they never drop it, because
/// nothing is guaranteed to call this again until new standing data arrives.
///
/// Conditions are evaluated when this is called, not when the notification is about to fire —
/// iOS/watchOS give apps no supported way to re-check in the final seconds (see README).
///
/// Fire dates count from when the person sat down, not from when this is called, so opening the app
/// or changing a setting never pushes a reminder back.
public final class NotificationManager: @unchecked Sendable {
    public static let requestIdentifier = "sitless.inactivity"
    /// Pre-rename identifier, cancel-only: a reminder scheduled before the StandLess → Sitless
    /// rename may still be pending under it, so every `reschedule` clears both names and the user
    /// is never left with a duplicate reminder or a stale one after turning reminders off.
    public static let legacyRequestIdentifier = "standless.inactivity"
    /// Extra delay added when the person is asleep, working out, driving or off-wrist right now.
    public static let suppressedDeferral: TimeInterval = 30 * 60

    private let center: NotificationCenterScheduling

    public init(center: NotificationCenterScheduling = UNUserNotificationCenter.current()) {
        self.center = center
    }

    /// Cancels any pending reminder and, unless `interval` is `.off`, schedules a new one at the
    /// next whole multiple of `interval` after `sittingSince`. Without a known start it counts
    /// from `now`.
    /// A reminder that would land in quiet hours moves to one interval after they end.
    /// Returns the scheduled fire date, or `nil` if reminders are off.
    @discardableResult
    public func reschedule(
        interval: ReminderInterval,
        now: Date = Date(),
        sittingSince: Date? = nil,
        snapshot: SuppressionSnapshot = SuppressionSnapshot(),
        quietHours: QuietHours = .disabled,
        calendar: Calendar = .current
    ) -> Date? {
        center.removePendingNotificationRequests(withIdentifiers: [Self.requestIdentifier, Self.legacyRequestIdentifier])

        guard let seconds = interval.duration else { return nil }

        let start = min(sittingSince ?? now, now)
        let intervalsPassed = (now.timeIntervalSince(start) / seconds).rounded(.down)
        var fireDate = start.addingTimeInterval((intervalsPassed + 1) * seconds)
        // Only claim a duration when nothing else explains the time without standing.
        var knowsDuration = sittingSince != nil
        if snapshot.isSuppressing {
            knowsDuration = false
            fireDate += Self.suppressedDeferral
        }
        if quietHours.contains(fireDate, calendar: calendar),
           let quietEnd = quietHours.nextEnd(after: fireDate, calendar: calendar) {
            knowsDuration = false
            fireDate = quietEnd.addingTimeInterval(seconds)
        }

        let content = UNMutableNotificationContent()
        content.title = "Stand up."
        content.body = knowsDuration
            ? "You've been sitting for \(Int((fireDate.timeIntervalSince(start) / 60).rounded())) minutes."
            : "Take a few minutes on your feet."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fireDate.timeIntervalSince(now), repeats: false)
        let request = UNNotificationRequest(identifier: Self.requestIdentifier, content: content, trigger: trigger)
        center.add(request, withCompletionHandler: nil)

        return fireDate
    }
}
