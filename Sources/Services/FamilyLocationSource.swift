import CoreLocation
import Foundation
import UIKit

/// Shared sensor policy for live observer and travelling-party sessions.
/// Stores only timestamps, never coordinates. Consent lives in the publisher.
@MainActor
struct FamilyLocationSource {
    enum Reading {
        case ignored, poor, fix(FamilySharedPoint)
    }

    private(set) var running = false
    private(set) var burstUntil: ContinuousClock.Instant?
    private(set) var reduced = false
    private var freshAfter = Date.distantFuture

    static func authorized(_ manager: CLLocationManager) -> Bool {
        manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways
    }

    static func economy(_ manager: CLLocationManager) -> Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled || manager.accuracyAuthorization == .reducedAccuracy
    }

    func changedPrecision(_ manager: CLLocationManager) -> Bool {
        running && reduced != (manager.accuracyAuthorization == .reducedAccuracy)
    }

    mutating func stop(_ manager: CLLocationManager) {
        guard running else { return }
        running = false
        burstUntil = nil
        freshAfter = .distantFuture
        manager.stopUpdatingLocation()
    }

    /// Reacquire only in the foreground. Never restart GPS from a network
    /// callback while suspended or after a user stopped the session.
    mutating func tune(_ manager: CLLocationManager, acquiring: Bool, delayed: Bool,
                       clock: ContinuousClock.Instant = .now) {
        guard Self.authorized(manager), running || UIApplication.shared.applicationState == .active else { return }
        if !running || changedPrecision(manager) {
            reduced = manager.accuracyAuthorization == .reducedAccuracy
            freshAfter = .now
            burstUntil = nil
        }
        // Bound the unfiltered startup/refresh window even when GPS is silent.
        if acquiring && !delayed {
            if burstUntil == nil { burstUntil = clock.advanced(by: .seconds(20)) }
        } else { burstUntil = nil }
        let burst = burstUntil.map { $0 > clock } ?? false
        let economy = Self.economy(manager) || delayed || (acquiring && !burst)
            || UIApplication.shared.applicationState == .background
        let accuracy = economy ? kCLLocationAccuracyHundredMeters : kCLLocationAccuracyNearestTenMeters
        let movement = burst ? kCLDistanceFilterNone : (economy ? 100.0 : 30.0)
        if manager.desiredAccuracy != accuracy { manager.desiredAccuracy = accuracy }
        if manager.distanceFilter != movement { manager.distanceFilter = movement }
        if !running {
            running = true
            manager.startUpdatingLocation()
        }
    }

    /// An invalid trailing sample must not hide a newer usable measurement
    /// from the same batch. Exclude fixes collected before a recovery or a
    /// change to Approximate Location, even if iOS returns them from cache.
    func reading(_ locations: [CLLocation], now: Date = .now) -> Reading {
        var poor = false
        for fix in locations.reversed() where fix.timestamp > freshAfter {
            let point = FamilySharedPoint(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                                          accuracyMeters: fix.horizontalAccuracy,
                                          measuredAt: (fix.timestamp.timeIntervalSince1970 * 1_000).rounded())
            if FamilyLocationPermit.usable(point, reducedAccuracy: reduced, now: now) { return .fix(point) }
            poor = true
        }
        return poor ? .poor : .ignored
    }
}
