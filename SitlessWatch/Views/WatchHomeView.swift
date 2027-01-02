import SwiftUI
import SitlessKit
import WidgetKit

/// One number: how long you've been sitting.
struct WatchHomeView: View {
    /// Amber means sitting, as in the iPhone's timeline. Green is for being on your feet.
    static let sittingColor = Color(red: 0.788, green: 0.604, blue: 0.294) // #C99A4B

    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: WatchHomeViewModel

    init(viewModel: WatchHomeViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await viewModel.start()
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    if !Task.isCancelled { await viewModel.refresh() }
                }
            }
            .onChange(of: viewModel.state) {
                WidgetCenter.shared.reloadAllTimelines()
            }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView()
        case .unavailable:
            message("Health data isn't available on this device.")
        case .failed:
            message("Couldn't read Apple Health.")
        case .ready(.noData):
            message("Stand up for a minute. Sitless starts counting after that.")
        case .ready(.notWorn):
            message("Waiting for your watch to read your pulse.")
        case .ready(let status):
            TimelineView(.everyMinute) { _ in
                let text = status.text(at: Date())
                VStack(spacing: 2) {
                    Text(text)
                        .font(.system(size: 64, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("Sitting")
                        .font(.headline)
                        .foregroundStyle(Self.sittingColor)
                }
                .padding(.horizontal, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Sitting for \(text)")
            }
        }
    }

    private func message(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(12)
    }
}
