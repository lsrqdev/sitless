import Foundation
import Observation
import SitlessKit

/// Backs the Watch's single screen. Reads Apple Health on the Watch itself, so the number stays
/// correct out of range of the iPhone.
@MainActor
@Observable
final class WatchHomeViewModel {
    enum LoadState: Equatable {
        case loading
        case unavailable
        case failed
        case ready(SittingStatus)
    }

    private(set) var state: LoadState = .loading
    private let healthData: HealthDataProviding

    init(healthData: HealthDataProviding) {
        self.healthData = healthData
    }

    /// Requests HealthKit authorization if it hasn't been decided yet, then loads. The Watch has
    /// its own prompt, independent of the iPhone's onboarding.
    func start() async {
        let authorization = await healthData.authorizationState
        guard authorization != .unavailable else {
            state = .unavailable
            return
        }
        if authorization == .notDetermined {
            do {
                try await healthData.requestAuthorization()
            } catch {
                state = .failed
                return
            }
        }
        await refresh()
    }

    func refresh() async {
        do {
            state = .ready(try await SittingStatus.load(from: healthData))
        } catch {
            state = .failed
        }
    }
}
