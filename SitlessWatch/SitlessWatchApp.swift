import SwiftUI
import SitlessKit

@main
struct SitlessWatchApp: App {
    private let healthData: HealthDataProviding = HealthKitManager()

    var body: some Scene {
        WindowGroup {
            WatchHomeView(viewModel: WatchHomeViewModel(healthData: healthData))
        }
    }
}
