import SwiftUI
import MapKit
import CoreLocation
import UIKit

/// A local fix for orientation or for manually placing the meeting pin. No
/// publisher, no background mode, no location manager before an explicit tap.
@MainActor
final class TogetherHomePosition: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var fix: FamilySharedPoint?
    @Published private(set) var locating = false
    @Published private(set) var failed = false
    private var manager: CLLocationManager?
    private var requestedAt: Date?
    private var reduced = false
    private var timer: Task<Void, Never>?

    func request() {
        guard !locating, UIApplication.shared.applicationState == .active else { return }
        reset()
        let service = CLLocationManager()
        manager = service
        locating = true
        service.delegate = self
        if service.authorizationStatus == .notDetermined {
            service.requestWhenInUseAuthorization()
        } else {
            locationManagerDidChangeAuthorization(service)
        }
    }

    func reset() {
        timer?.cancel()
        timer = nil
        manager?.delegate = nil
        manager?.stopUpdatingLocation()
        manager = nil
        requestedAt = nil
        locating = false
        fix = nil
        failed = false
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard self.manager === manager else { return }
        switch manager.authorizationStatus {
        case .notDetermined where requestedAt == nil: return
        case .authorizedAlways, .authorizedWhenInUse:
            let approximate = manager.accuracyAuthorization == .reducedAccuracy
            if requestedAt != nil {
                if reduced != approximate { reset() }
                return
            }
            guard locating, UIApplication.shared.applicationState == .active else { return }
            reduced = approximate
            requestedAt = .now
            manager.desiredAccuracy = approximate ? kCLLocationAccuracyHundredMeters : kCLLocationAccuracyNearestTenMeters
            scheduleReset(after: 20)
            manager.requestLocation()
        default:
            reset()
            failed = true
        }
    }

    func becameActive() {
        if let manager { locationManagerDidChangeAuthorization(manager) }
    }

    private func scheduleReset(after seconds: TimeInterval) {
        timer?.cancel()
        timer = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            let timedOut = self.locating
            self.reset()
            self.failed = timedOut
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard self.manager === manager, locating, let requestedAt else { return }
        guard UIApplication.shared.applicationState == .active,
              FamilyLocationSource.authorized(manager),
              reduced == (manager.accuracyAuthorization == .reducedAccuracy) else { reset(); return }
        let now = Date.now
        let point = locations.reversed().compactMap { location -> FamilySharedPoint? in
            let value = FamilySharedPoint(latitude: location.coordinate.latitude,
                                          longitude: location.coordinate.longitude,
                                          accuracyMeters: location.horizontalAccuracy,
                                          measuredAt: location.timestamp.timeIntervalSince1970 * 1000)
            guard location.timestamp >= requestedAt,
                  FamilyLocationPermit.usable(value, reducedAccuracy: reduced, now: now) else { return nil }
            return value
        }.first
        guard let point else { reset(); failed = true; return }
        // Retain only the authorization delegate during the brief display
        // window, so changing precision drops an earlier precise point.
        manager.stopUpdatingLocation()
        locating = false
        fix = point
        scheduleReset(after: 120 - (now.timeIntervalSince1970 - point.measuredAt / 1_000))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard self.manager === manager else { return }
        reset()
        failed = true
    }
}

struct TogetherHomeLocate: View {
    let copy: TogetherHomeCopy
    let title: String
    @ObservedObject var position: TogetherHomePosition
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scene

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { position.request() } label: {
                if position.locating {
                    HStack { ProgressView(); Text(copy.location.locating) }
                } else {
                    Label(title, systemImage: "location")
                }
            }
            .buttonStyle(IumrahSecondaryButtonStyle())
            .disabled(position.locating || scene != .active)
            .accessibilityIdentifier("together.location.once")
            if position.failed {
                Text(copy.observer.fixUnavailable).font(IumrahType.secondary).foregroundStyle(.secondary)
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Button(copy.location.settings) { openURL(url) }.frame(minHeight: 44)
                }
            }
        }
        .onChange(of: scene) { _, phase in
            if phase == .active { position.becameActive() }
            if phase == .background { position.reset() }
        }
    }
}

extension FamilyLocatorMapBounds {
    var togetherRegion: MKCoordinateRegion {
        .init(center: .init(latitude: latitude, longitude: longitude),
              span: .init(latitudeDelta: latitudeDelta, longitudeDelta: longitudeDelta))
    }
}

extension FamilySharedPoint {
    var togetherCoordinate: CLLocationCoordinate2D {
        .init(latitude: latitude, longitude: longitude)
    }
}

extension TogetherMeeting {
    var coordinate: CLLocationCoordinate2D {
        .init(latitude: latitude, longitude: longitude)
    }
    var mapAnchor: FamilyLocatorMapAnchor {
        .init(FamilyLocatorPlace(kind: "meeting", code: "", latitude: latitude, longitude: longitude))
    }
}

struct TogetherHomeDirections: View {
    let roomID: String
    var memberID: String? = nil
    let copy: TogetherHomeCopy
    @EnvironmentObject private var together: TogetherStore
    @Environment(\.scenePhase) private var scene
    @State private var failed = false

    var body: some View {
        Button {
            // Re-resolve on tap. An old view must never export a withdrawn point.
            guard scene == .active, let room = together.room?.visible(at: .now), room.id == roomID else { return }
            let coordinate: CLLocationCoordinate2D
            if let memberID {
                guard let member = room.members.first(where: { $0.id == memberID }),
                      let point = member.visiblePoint(.now) else { return }
                coordinate = point.togetherCoordinate
            } else {
                guard let meeting = room.meeting else { return }
                coordinate = meeting.coordinate
            }
            let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
            // Do not put the traveller's name or other private details into Maps.
            failed = !item.openInMaps(launchOptions: [
                MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking
            ])
        } label: { Label(copy.directions, systemImage: "figure.walk") }
        .buttonStyle(IumrahSecondaryButtonStyle())
        .accessibilityIdentifier("together.walk")
        .alert(copy.directions, isPresented: $failed) {
            Button(IumrahNavigationCopy.close(copy.language), role: .cancel) {}
        } message: {
            Text(copy.mapsUnavailable)
        }
    }
}
