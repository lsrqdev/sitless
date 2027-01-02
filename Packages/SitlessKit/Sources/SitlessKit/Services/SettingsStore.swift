import Foundation

/// `UserDefaults`-backed persistence for user-configurable settings.
///
/// Used on the iPhone only: the Watch shows one number and has no settings.
public final class SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private static let standingGoalKey = "sitless.settings.standingGoalDuration"
    private static let reminderIntervalKey = "sitless.settings.reminderInterval"
    private static let quietEnabledKey = "sitless.settings.quietHoursEnabled"
    private static let quietStartKey = "sitless.settings.quietHoursStart"
    private static let quietEndKey = "sitless.settings.quietHoursEnd"
    /// Pre-rename keys, read once per store so an install whose data container survived the
    /// StandLess → Sitless rename keeps the user's saved choices instead of silently reverting
    /// to the defaults.
    private static let legacyStandingGoalKey = "standless.settings.standingGoalDuration"
    private static let legacyReminderIntervalKey = "standless.settings.reminderInterval"

    /// Invoked whenever `reminderInterval` or `quietHours` is set to a new value. The iPhone target wires this to
    /// immediately reschedule (or cancel) the pending inactivity notification, rather than
    /// waiting for the next detected movement (Phase 5).
    public var onReminderSettingsChanged: (@Sendable () -> Void)?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        Self.migrateLegacyKeys(in: defaults)
    }

    /// Copies any value still stored under a pre-rename key over to its new key, exactly once.
    /// A no-op when no old value exists, and it never overwrites a value already saved under the
    /// new key — guarding on the new key being absent is what makes a second run idempotent, so
    /// no separate "migrated" flag is needed. The raw stored value is copied verbatim, leaving
    /// the existing invalid-value fallbacks in `standingGoal` / `reminderInterval` to apply on
    /// read. Each device migrates its own `UserDefaults`; there is no shared container.
    private static func migrateLegacyKeys(in defaults: UserDefaults) {
        let pairs = [
            (legacyStandingGoalKey, standingGoalKey),
            (legacyReminderIntervalKey, reminderIntervalKey)
        ]
        for (legacyKey, newKey) in pairs {
            guard defaults.object(forKey: newKey) == nil,
                  let legacyValue = defaults.object(forKey: legacyKey) else { continue }
            defaults.set(legacyValue, forKey: newKey)
        }
    }

    public var standingGoal: StandingGoal {
        get {
            let stored = defaults.double(forKey: Self.standingGoalKey)
            guard StandingGoal.options.contains(stored) else { return .defaultGoal }
            return StandingGoal(duration: stored)
        }
        set {
            defaults.set(newValue.duration, forKey: Self.standingGoalKey)
        }
    }

    public var reminderInterval: ReminderInterval {
        get {
            guard let stored = defaults.object(forKey: Self.reminderIntervalKey) as? Int,
                  let interval = ReminderInterval(rawValue: stored) else {
                return .defaultInterval
            }
            return interval
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.reminderIntervalKey)
            onReminderSettingsChanged?()
        }
    }

    public var quietHours: QuietHours {
        get {
            let fallback = QuietHours.defaultHours
            return QuietHours(
                isEnabled: defaults.object(forKey: Self.quietEnabledKey) as? Bool ?? fallback.isEnabled,
                startMinute: defaults.object(forKey: Self.quietStartKey) as? Int ?? fallback.startMinute,
                endMinute: defaults.object(forKey: Self.quietEndKey) as? Int ?? fallback.endMinute
            )
        }
        set {
            defaults.set(newValue.isEnabled, forKey: Self.quietEnabledKey)
            defaults.set(newValue.startMinute, forKey: Self.quietStartKey)
            defaults.set(newValue.endMinute, forKey: Self.quietEndKey)
            onReminderSettingsChanged?()
        }
    }
}
