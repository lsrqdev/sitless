import SwiftUI
import SitlessKit
import WidgetKit

struct SittingEntry: TimelineEntry {
    let date: Date
    let status: SittingStatus

    var text: String { status.text(at: date) }
}

/// Reads Apple Health directly, so no data has to be shared with the Watch app.
struct SittingProvider: TimelineProvider {
    /// watchOS decides the real moment; this is the earliest it may ask again.
    private static let refreshInterval: TimeInterval = 15 * 60

    func placeholder(in context: Context) -> SittingEntry {
        let now = Date()
        return SittingEntry(date: now, status: .sitting(since: now.addingTimeInterval(-25 * 60)))
    }

    func getSnapshot(in context: Context, completion: @escaping (SittingEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        Task {
            completion(SittingEntry(date: Date(), status: await Self.currentStatus()))
        }
    }

    /// One entry per minute for two hours, so the number keeps counting between refreshes.
    func getTimeline(in context: Context, completion: @escaping (Timeline<SittingEntry>) -> Void) {
        Task {
            let status = await Self.currentStatus()
            let now = Date()
            let entries = (0..<120).map {
                SittingEntry(date: now.addingTimeInterval(Double($0) * 60), status: status)
            }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(Self.refreshInterval))))
        }
    }

    private static func currentStatus() async -> SittingStatus {
        (try? await SittingStatus.load(from: HealthKitManager())) ?? .noData
    }
}

struct SittingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SittingEntry

    var body: some View {
        content
            .containerBackground(for: .widget) { Color.clear }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sitting for \(entry.text)")
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            Text("Sitting \(entry.text)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text("Sitting")
                    .font(.headline)
                    .foregroundStyle(Color(red: 0.788, green: 0.604, blue: 0.294)) // #C99A4B
                    .widgetAccentable()
                number(size: 34)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryCorner:
            number(size: 20)
                .widgetLabel("Sitting")
        default:
            ZStack {
                AccessoryWidgetBackground()
                number(size: 20)
                    .padding(4)
            }
        }
    }

    private func number(size: CGFloat) -> some View {
        Text(entry.text)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

@main
struct SitlessWatchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SittingTime", provider: SittingProvider()) { entry in
            SittingWidgetView(entry: entry)
        }
        .configurationDisplayName("Sitting time")
        .description("How long you've been sitting.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline, .accessoryRectangular])
    }
}
