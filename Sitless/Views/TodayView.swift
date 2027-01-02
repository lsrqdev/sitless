import SwiftUI
import SitlessKit

/// How long you've been sitting, where the day went, and how close you are to your goal.
struct TodayView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: TodayViewModel
    @State private var settingsViewModel: SettingsViewModel
    @State private var isShowingSettings = false

    init(viewModel: TodayViewModel, settingsViewModel: SettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
        _settingsViewModel = State(initialValue: settingsViewModel)
    }

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toolbar {
                    #if DEBUG
                    ToolbarItem(placement: .topBarLeading) {
                        NavigationLink("Debug") {
                            DiagnosticsView(healthData: viewModel.healthData)
                        }
                    }
                    #endif
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isShowingSettings = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                    }
                }
        }
        .sheet(isPresented: $isShowingSettings, onDismiss: { viewModel.reloadGoal() }) {
            SettingsView(viewModel: settingsViewModel)
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await viewModel.start()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if !Task.isCancelled { await viewModel.refresh() }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView()
        case .unavailable:
            stateMessage("Health data isn't available on this device.")
        case .noData:
            noDataBody
        case .queryFailure:
            stateMessage("Couldn't read Apple Health. Try again shortly.")
        case .loaded:
            loadedBody
        }
    }

    private var loadedBody: some View {
        ScrollView {
            VStack(spacing: 56) {
                sittingNumber
                    .padding(.top, 72)

                if !viewModel.timeline.isEmpty {
                    TimelineView(segments: viewModel.timeline, window: viewModel.todayWindow)
                }

                GoalProgressView(current: viewModel.todayStandingDuration, goal: viewModel.standingGoal)
            }
            .padding(.horizontal, 24)
        }
    }

    // `SwiftUI.` is needed because the app's own day timeline is also called `TimelineView`.
    private var sittingNumber: some View {
        SwiftUI.TimelineView(.everyMinute) { _ in
            let text = viewModel.status.text(at: Date())
            VStack(spacing: 4) {
                Text(text)
                    .font(.system(size: 96, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(viewModel.status == .notWorn ? "Watch not worn" : "Sitting")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(viewModel.status == .notWorn ? Color.secondary : ActivityColor.sittingText)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(viewModel.status == .notWorn ? "Watch not worn" : "Sitting for \(text)")
        }
    }

    private var noDataBody: some View {
        VStack(spacing: 8) {
            Text("No standing data yet")
                .font(.headline)
            Text("Wear your Apple Watch and stand up for a minute. If nothing appears, check that Sitless can read your standing time in the Health app, under Sharing.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
    }

    private func stateMessage(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(32)
    }

    static func formatted(_ duration: TimeInterval) -> String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        return "\(hours)h \(minutes)m"
    }
}
