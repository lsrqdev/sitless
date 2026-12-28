import Foundation

/// A daily window in which no inactivity reminder is delivered. Times are minutes after midnight
/// in the device's calendar; a window whose start is later than its end wraps past midnight.
public struct QuietHours: Equatable, Sendable {
    public var isEnabled: Bool
    public var startMinute: Int
    public var endMinute: Int

    public static let defaultHours = QuietHours(isEnabled: true, startMinute: 22 * 60, endMinute: 8 * 60)
    public static let disabled = QuietHours(isEnabled: false, startMinute: 22 * 60, endMinute: 8 * 60)

    public init(isEnabled: Bool, startMinute: Int, endMinute: Int) {
        self.isEnabled = isEnabled
        self.startMinute = startMinute
        self.endMinute = endMinute
    }

    /// The start is inside the window and the end is not. Equal start and end means no window.
    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        guard isEnabled, startMinute != endMinute else { return false }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if startMinute < endMinute {
            return minute >= startMinute && minute < endMinute
        }
        return minute >= startMinute || minute < endMinute
    }

    /// The first time after `date` at which the window ends.
    public func nextEnd(after date: Date, calendar: Calendar) -> Date? {
        calendar.nextDate(
            after: date,
            matching: DateComponents(hour: endMinute / 60, minute: endMinute % 60, second: 0),
            matchingPolicy: .nextTime
        )
    }
}
