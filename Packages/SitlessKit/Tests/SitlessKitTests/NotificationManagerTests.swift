import XCTest
@testable import SitlessKit

final class NotificationManagerTests: XCTestCase {
    final class MockCenter: NotificationCenterScheduling, @unchecked Sendable {
        private(set) var addedRequests: [UNNotificationRequest] = []
        private(set) var removedIdentifiers: [[String]] = []

        func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
            removedIdentifiers.append(identifiers)
        }

        func add(_ request: UNNotificationRequest, withCompletionHandler completionHandler: (@Sendable ((any Error)?) -> Void)?) {
            addedRequests.append(request)
            completionHandler?(nil)
        }
    }

    func testOffIntervalSchedulesNothing() {
        let center = MockCenter()
        let manager = NotificationManager(center: center)

        let fireDate = manager.reschedule(interval: .off)

        XCTAssertNil(fireDate)
        XCTAssertTrue(center.addedRequests.isEmpty)
    }

    func testEachNonOffIntervalSchedulesARequestThatManyMinutesOut() {
        for interval in ReminderInterval.allCases where interval != .off {
            let center = MockCenter()
            let manager = NotificationManager(center: center)
            let now = Date()
            let expectedSeconds = TimeInterval(interval.rawValue * 60)

            let fireDate = manager.reschedule(interval: interval, now: now)

            XCTAssertEqual(center.addedRequests.count, 1, "expected a request for \(interval)")
            XCTAssertEqual(fireDate, now.addingTimeInterval(expectedSeconds))
            let trigger = center.addedRequests.first?.trigger as? UNTimeIntervalNotificationTrigger
            XCTAssertEqual(trigger?.timeInterval, expectedSeconds)
        }
    }

    func testAlwaysCancelsAnyExistingPendingRequestFirst() {
        let center = MockCenter()
        let manager = NotificationManager(center: center)

        manager.reschedule(interval: .fortyFive)

        XCTAssertEqual(
            center.removedIdentifiers.first,
            [NotificationManager.requestIdentifier, NotificationManager.legacyRequestIdentifier]
        )
    }

    func testUsesTheRenamedIdentifierAndCancelsThePreRenameOneToo() {
        XCTAssertEqual(NotificationManager.requestIdentifier, "sitless.inactivity")
        XCTAssertEqual(NotificationManager.legacyRequestIdentifier, "standless.inactivity")

        let center = MockCenter()
        let manager = NotificationManager(center: center)

        manager.reschedule(interval: .off)

        XCTAssertEqual(center.removedIdentifiers, [["sitless.inactivity", "standless.inactivity"]])
        XCTAssertTrue(center.addedRequests.isEmpty)
    }

    func testEverySuppressingConditionDelaysInsteadOfDropping() {
        let now = date(hour: 12)
        let snapshots = [
            SuppressionSnapshot(isAsleep: true),
            SuppressionSnapshot(isInWorkout: true),
            SuppressionSnapshot(isLikelyDriving: true),
            SuppressionSnapshot(isOffWrist: true)
        ]
        for snapshot in snapshots {
            let center = MockCenter()
            let fireDate = NotificationManager(center: center)
                .reschedule(interval: .fortyFive, now: now, snapshot: snapshot)

            XCTAssertEqual(fireDate, now.addingTimeInterval(75 * 60))
            XCTAssertEqual(center.addedRequests.count, 1)
        }
    }

    func testReminderLandingInQuietHoursMovesToOneIntervalAfterTheyEnd() {
        let center = MockCenter()
        let now = date(hour: 22, minute: 30)

        let fireDate = NotificationManager(center: center)
            .reschedule(interval: .fortyFive, now: now, quietHours: .defaultHours, calendar: calendar)

        let expected = date(day: 2, hour: 8, minute: 45)
        XCTAssertEqual(fireDate, expected)
        let trigger = center.addedRequests.first?.trigger as? UNTimeIntervalNotificationTrigger
        XCTAssertEqual(trigger?.timeInterval, expected.timeIntervalSince(now))
    }

    func testCountsFromSittingDownNoMatterWhenItIsRescheduled() {
        let sittingSince = date(hour: 12)
        let center = MockCenter()
        let manager = NotificationManager(center: center)

        for minute in [0, 10, 44] {
            let fireDate = manager.reschedule(
                interval: .fortyFive, now: date(hour: 12, minute: minute), sittingSince: sittingSince
            )
            XCTAssertEqual(fireDate, date(hour: 12, minute: 45))
        }
        XCTAssertEqual(center.addedRequests.last?.content.body, "You've been sitting for 45 minutes.")
    }

    func testAnOverdueReminderMovesToTheNextInterval() {
        let fireDate = NotificationManager(center: MockCenter()).reschedule(
            interval: .fortyFive, now: date(hour: 12, minute: 50), sittingSince: date(hour: 12)
        )
        XCTAssertEqual(fireDate, date(hour: 13, minute: 30))
    }

    func testClaimsNoDurationWhenTheReminderWasDelayed() {
        let center = MockCenter()
        NotificationManager(center: center).reschedule(
            interval: .fortyFive, now: date(hour: 12), sittingSince: date(hour: 12),
            snapshot: SuppressionSnapshot(isLikelyDriving: true)
        )
        XCTAssertEqual(center.addedRequests.last?.content.body, "Take a few minutes on your feet.")
    }

    func testQuietHoursWrapPastMidnight() {
        let quiet = QuietHours.defaultHours
        XCTAssertFalse(quiet.contains(date(hour: 21, minute: 59), calendar: calendar))
        XCTAssertTrue(quiet.contains(date(hour: 22), calendar: calendar))
        XCTAssertTrue(quiet.contains(date(hour: 3), calendar: calendar))
        XCTAssertFalse(quiet.contains(date(hour: 8), calendar: calendar))
        XCTAssertFalse(QuietHours.disabled.contains(date(hour: 3), calendar: calendar))
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(day: Int = 1, hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }
}
