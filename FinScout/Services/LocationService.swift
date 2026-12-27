import CoreLocation
import FinScoutCore
import Observation

/// One reading at a time, only when a feature asks. No background use.
@MainActor @Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    enum Problem: Equatable {
        case denied, failed
        var message: String {
            switch self {
            case .denied: "Location is turned off for FinScout. You can turn it on in Settings or choose a place yourself."
            case .failed: "Your location could not be found. Try again in the open or choose a place yourself."
            }
        }
    }
    private(set) var fix: LocationFix?
    private(set) var problem: Problem?
    private(set) var isLocating = false
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<LocationFix?, Never>] = []

    /// Already allowed, so asking for a reading shows no prompt.
    var isAllowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func locate() async -> LocationFix? {
        problem = nil
        return await withCheckedContinuation { c in
            waiting.append(c)
            guard !isLocating else { return }
            isLocating = true
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .denied, .restricted: finish(nil, .denied)
            default: manager.requestLocation()
            }
        }
    }

    private func finish(_ f: LocationFix?, _ p: Problem?) {
        if let f { fix = f }
        problem = p
        isLocating = false
        let w = waiting
        waiting = []
        for c in w { c.resume(returning: f) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let status = m.authorizationStatus
        Task { @MainActor in
            guard isLocating else { return }
            switch status {
            case .notDetermined: break
            case .denied, .restricted: finish(nil, .denied)
            default: manager.requestLocation()
            }
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let l = locations.last else { return }
        let f = LocationFix(coordinate: Coordinate(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude), horizontalAccuracy: l.horizontalAccuracy, takenAt: l.timestamp)
        Task { @MainActor in finish(f, nil) }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in finish(nil, denied ? .denied : .failed) }
    }
}
