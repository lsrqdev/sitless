import SwiftUI
import SitlessKit

/// Three colors: on your feet, sitting, and everything that is neither. The finer states stay in
/// the data and in VoiceOver labels.
enum ActivityColor {
    static let onFeet = MinimalHealthAccessView.standingAccent
    static let sitting = Color(red: 0.788, green: 0.604, blue: 0.294)
    /// Darker shade of `sitting` for words: the bar color is too pale to read on white.
    static let sittingText = Color(red: 0.580, green: 0.400, blue: 0.090) // #946617
    static let other = Color(red: 0.847, green: 0.847, blue: 0.867)

    static func color(for state: ActivityState) -> Color {
        switch state {
        case .standing, .active: return onFeet
        case .sedentary: return sitting
        case .sleep, .unknown: return other
        }
    }

    static func name(for state: ActivityState) -> String {
        switch state {
        case .standing: return "Standing"
        case .active: return "Active"
        case .sedentary: return "Sitting"
        case .unknown: return "Unknown"
        case .sleep: return "Sleep"
        }
    }
}

/// The hourly segmented timeline bar (R23) — answers "when was I inactive today" without
/// becoming a detailed analytics chart. Each segment carries its own VoiceOver label (R36).
struct TimelineView: View {
    let segments: [ActivityInterval]
    let window: DateInterval

    private static let hourFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH"
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Today")
                .font(.caption)
                .foregroundStyle(.secondary)

            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                        Rectangle()
                            .fill(ActivityColor.color(for: segment.state))
                            .frame(width: width(for: segment, totalWidth: geo.size.width))
                            .accessibilityElement()
                            .accessibilityLabel(accessibilityLabel(for: segment))
                    }
                }
            }
            .frame(height: 22)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            HStack {
                Text(Self.hourFormatter.string(from: window.start))
                Spacer()
                Text(Self.hourFormatter.string(from: window.end))
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)

            legend
        }
    }

    private func width(for segment: ActivityInterval, totalWidth: CGFloat) -> CGFloat {
        guard window.duration > 0 else { return 0 }
        let fraction = segment.duration / window.duration
        return max(totalWidth * CGFloat(fraction), 0)
    }

    private func accessibilityLabel(for segment: ActivityInterval) -> String {
        let start = segment.start.formatted(date: .omitted, time: .shortened)
        let end = segment.end.formatted(date: .omitted, time: .shortened)
        return "\(ActivityColor.name(for: segment.state)) from \(start) to \(end)"
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem(color: ActivityColor.onFeet, label: "On your feet")
            legendItem(color: ActivityColor.sitting, label: "Sitting")
            legendItem(color: ActivityColor.other, label: "Asleep or unknown")
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
        }
    }
}
