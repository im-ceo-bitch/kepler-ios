import Foundation
import CoreLocation
import Combine
import UIKit

/// Explicit, short-lived, single-recipient session. Never auto-starts on launch.
/// The backend independently checks both account and grant on every upload.
@MainActor final class IumrahFamilyLocationSession: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = IumrahFamilyLocationSession()
    @Published private(set) var activeID: String?
    @Published private(set) var message: String?
    private let manager = CLLocationManager()
    private var token: String?
    private var shareBattery = false
    private var arrivalAlerts = false
    private var meetingObserved: Double?
    private var deadline: Date?
    private var lastSent = Date.distantPast
    private var generation = UUID()
    private var upload: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private override init() { super.init(); manager.delegate = self; manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters; manager.distanceFilter = 25 }
    func start(link: IumrahFamilyLink, token: String, shareBattery: Bool = false, arrivalAlerts: Bool = false) {
        #if os(iOS) && !targetEnvironment(macCatalyst)
        guard IumrahClientReleasePolicy.familyEnabled, UIApplication.shared.applicationState == .active, link.mySharing(), (Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String])?.contains("location") == true else { message = "Фоновый обмен недоступен."; return }
        guard manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways else {
            if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
            message = "Разрешите геопозицию в iOS, затем повторите действие."; return
        }
        stop(); message = nil; self.token = token; activeID = link.id; self.shareBattery = shareBattery; self.arrivalAlerts = arrivalAlerts; meetingObserved = arrivalAlerts ? link.visibleMeeting()?.observed : nil
        let end = min(Date(timeIntervalSince1970: link.myShareUntil / 1000), Date().addingTimeInterval(3600))
        deadline = end; lastSent = .distantPast
        manager.allowsBackgroundLocationUpdates = true; manager.showsBackgroundLocationIndicator = true; manager.pausesLocationUpdatesAutomatically = true
        manager.startUpdatingLocation()
        let current = generation
        expiry = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled, self?.generation == current else { return }; self?.stop()
        }
        #else
        message = "Фоновый обмен доступен только на совместимых iPhone и iPad."
        #endif
    }
    func stop() {
        generation = UUID(); upload?.cancel(); upload = nil; expiry?.cancel(); expiry = nil
        manager.stopUpdatingLocation()
        #if os(iOS) && !targetEnvironment(macCatalyst)
        manager.allowsBackgroundLocationUpdates = false
        #endif
        activeID = nil; token = nil; deadline = nil; lastSent = .distantPast; shareBattery = false; arrivalAlerts = false; meetingObserved = nil
    }
    func validateScope(_ current: String?) { if token != current || (deadline.map { $0 <= .now } ?? false) { stop() } }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let point = IumrahFamilyPosition(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude, accuracy: location.horizontalAccuracy, observed: location.timestamp.timeIntervalSince1970 * 1000)
        Task { @MainActor [weak self] in self?.send(point) }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { Task { @MainActor [weak self] in self?.message = "Геопозиция недоступна. Фоновый обмен остановлен."; self?.stop() } }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let allowed = manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse
        if !allowed { Task { @MainActor [weak self] in if self?.activeID != nil { self?.stop() } } }
    }
    nonisolated func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) { Task { @MainActor [weak self] in self?.message = "iOS приостановила геопозицию. Запустите обмен снова при необходимости."; self?.stop() } }
    private func send(_ point: IumrahFamilyPosition) {
        guard let id = activeID, let token, let deadline, deadline > .now else { stop(); return }
        guard point.recent(), point.accuracy != nil, upload == nil, Date().timeIntervalSince(lastSent) >= 30 else { return }
        let current = generation; lastSent = .now
        let battery = shareBattery ? IumrahFamilyBatteryReading.percent() : nil
        let alerts = arrivalAlerts
        let meetingStamp = meetingObserved
        upload = Task { @MainActor [weak self] in
            defer { if self?.generation == current { self?.upload = nil } }
            do { _ = try await IumrahFamilyService.send(.init(action: "position", id: id, latitude: point.latitude, longitude: point.longitude, accuracy: point.accuracy, observed: point.observed, battery: battery, arrivalAlerts: alerts, meetingObserved: meetingStamp), token: token) }
            catch { guard self?.generation == current, !Task.isCancelled else { return }; self?.message = "Сервер не подтвердил обновление. Фоновый обмен остановлен."; self?.stop() }
        }
    }
}

@MainActor enum IumrahFamilyBatteryReading {
    static func percent() -> Int? {
        #if os(iOS) && !targetEnvironment(macCatalyst)
        let device = UIDevice.current
        let previous = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        defer { device.isBatteryMonitoringEnabled = previous }
        let level = device.batteryLevel
        guard level.isFinite, (0...1).contains(level) else { return nil }
        return Int((level * 100).rounded())
        #else
        return nil
        #endif
    }
}
