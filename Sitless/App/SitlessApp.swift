import SwiftUI
import SitlessKit
import UserNotifications

@main
struct SitlessApp: App {
    private let healthData: HealthDataProviding = HealthKitManager()
    private let settingsStore = SettingsStore()
    private let motionManager = MotionManager()
    private let notificationManager = NotificationManager()
    private let notificationDelegate: ReminderNotificationDelegate

    init() {
        let healthData = healthData
        let settingsStore = settingsStore
        let motionManager = motionManager
        let notificationManager = notificationManager

        // Shows the reminder as a banner when the app is in the foreground.
        let notificationDelegate = ReminderNotificationDelegate()
        UNUserNotificationCenter.current().delegate = notificationDelegate
        self.notificationDelegate = notificationDelegate

        // The optional inactivity reminder (R31-R32): every time HealthKit reports new standing
        // activity, or a reminder setting changes, reschedule the single pending
        // notification against a freshly-built suppression snapshot.
        settingsStore.onReminderSettingsChanged = { [healthData, motionManager, notificationManager] in
            Task {
                await Self.rescheduleReminder(
                    healthData: healthData, settingsStore: settingsStore,
                    motionManager: motionManager, notificationManager: notificationManager
                )
            }
        }

        motionManager.startUpdates { _ in }

        // Registered at launch because HealthKit starts the app in the background to deliver updates.
        Self.observeStanding(
            healthData: healthData, settingsStore: settingsStore,
            motionManager: motionManager, notificationManager: notificationManager
        )

        Task {
            try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(healthData: healthData, settingsStore: settingsStore) {
                // HealthKit stops an observer registered before the permission prompt was answered,
                // so on first launch it has to be registered again afterwards.
                Self.observeStanding(
                    healthData: healthData, settingsStore: settingsStore,
                    motionManager: motionManager, notificationManager: notificationManager
                )
            }
            .tint(Palette.ink)
        }
    }

    private static func observeStanding(
        healthData: HealthDataProviding,
        settingsStore: SettingsStore,
        motionManager: MotionManager,
        notificationManager: NotificationManager
    ) {
        healthData.observeChanges {
            await Self.rescheduleReminder(
                healthData: healthData, settingsStore: settingsStore,
                motionManager: motionManager, notificationManager: notificationManager
            )
        }
    }

    /// Rebuilds the current suppression snapshot (R32, R52) from HealthKit sleep/workout data,
    /// `SittingStatus` and `MotionManager`'s driving signal, then reschedules the pending reminder
    /// against it.
    private static func rescheduleReminder(
        healthData: HealthDataProviding,
        settingsStore: SettingsStore,
        motionManager: MotionManager,
        notificationManager: NotificationManager
    ) async {
        let now = Date()
        let interval = settingsStore.reminderInterval
        guard interval != .off else {
            notificationManager.reschedule(interval: .off, now: now)
            return
        }

        let today = DateInterval(start: Calendar.current.startOfDay(for: now), end: now)
        let isAsleep = (try? await healthData.sleepIntervals(in: today))?
            .contains { $0.start <= now && now <= $0.end } ?? false
        let isInWorkout = (try? await healthData.isInActiveWorkout(asOf: now)) ?? false
        let isLikelyDriving = await withCheckedContinuation { continuation in
            motionManager.isLikelyDriving(now: now) { continuation.resume(returning: $0) }
        }

        let status = (try? await SittingStatus.load(from: healthData, now: now)) ?? .noData
        var sittingSince: Date?
        if case .sitting(let since) = status { sittingSince = since }

        let snapshot = SuppressionSnapshot(
            isAsleep: isAsleep,
            isInWorkout: isInWorkout,
            isLikelyDriving: isLikelyDriving,
            isOffWrist: status == .notWorn
        )
        notificationManager.reschedule(
            interval: interval, now: now, sittingSince: sittingSince,
            snapshot: snapshot, quietHours: settingsStore.quietHours
        )
    }
}

/// Gates the app behind the 3-screen onboarding flow (R33) on first launch, then shows Today.
private struct RootView: View {
    let healthData: HealthDataProviding
    let settingsStore: SettingsStore
    let onHealthAccessAnswered: () -> Void
    /// `nil` while the Health request-status check is still resolving. The check is asynchronous,
    /// so neither branch may be assumed up front: defaulting to onboarding would flash the
    /// permission explainer at someone who has already answered the prompt, and defaulting to the
    /// main screen would skip onboarding entirely on a genuine first launch.
    @State private var needsOnboarding: Bool?

    var body: some View {
        switch needsOnboarding {
        case nil:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task { needsOnboarding = await healthData.authorizationState == .notDetermined }
        case true?:
            OnboardingView(viewModel: OnboardingViewModel(healthData: healthData)) {
                needsOnboarding = false
                onHealthAccessAnswered()
            }
        case false?:
            TodayView(
                viewModel: TodayViewModel(healthData: healthData, settingsStore: settingsStore),
                settingsViewModel: SettingsViewModel(store: settingsStore, healthData: healthData)
            )
        }
    }
}

/// Without a delegate, iOS shows no banner for a notification that fires while the app is open.
final class ReminderNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
