import SwiftUI
import CoreLocation
import UIKit

/// A foreground, one-time fix. Showing this screen or granting viewing rights
/// creates no location manager and never opens the OS authorization sheet.
struct FamilySinglePositionButton: View {
    let item: FamilyAccessItem
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var family: FamilyAccessStore
    @Environment(\.scenePhase) private var scene
    @StateObject private var fix = FamilySingleFix()
    @State private var sent = false
    @State private var failure: FamilyAccessError?
    @State private var sending = false
    @State private var confirm = false

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var available: Bool {
        item.canSendLocation == true && item.access.allows(.location) && !item.paused &&
        family.matchesAccount(token: account.bearerToken, owner: account.iumrahID) &&
        !family.pendingRevocations.contains(item.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Button {
                confirm = true
            } label: {
                HStack {
                    if fix.busy || sending { ProgressView() }
                    Label(copy.shareOnce, systemImage: "location")
                }
            }
            .buttonStyle(IumrahSecondaryButtonStyle())
            .accessibilityIdentifier("family.point.once")
            .disabled(!available || fix.busy || sending || scene != .active)
            if let failure {
                Text(failure.message(settings.language)).font(IumrahType.secondary)
            } else if fix.failed {
                Text(copy.fixUnavailable).font(IumrahType.secondary)
            } else if sent {
                Label(copy.pointSent, systemImage: "checkmark.circle").font(IumrahType.secondary)
            }
        }
        .confirmationDialog(copy.shareOnce, isPresented: $confirm, titleVisibility: .visible) {
            Button(copy.shareOnce) {
                guard available, scene == .active else { return }
                failure = nil
                sent = false
                fix.begin()
            }
            Button(L10n.text("cancel", settings.language), role: .cancel) {}
        } message: {
            Text(copy.pointNotice + (item.access.allows(.battery) ? " " + copy.batteryNotice : ""))
        }
        .onChange(of: scene) { _, phase in if phase == .background { fix.clear() } }
        .onChange(of: available) { _, allowed in if !allowed { fix.clear() } }
        .onDisappear { fix.clear() }
        .task(id: fix.point) {
            guard available, var point = fix.point, scene != .background else { return }
            sending = true
            defer { sending = false; fix.clear() }
            if item.access.allows(.battery) {
                let device = UIDevice.current
                let monitoring = device.isBatteryMonitoringEnabled
                device.isBatteryMonitoringEnabled = true
                let level = device.batteryLevel
                device.isBatteryMonitoringEnabled = monitoring
                if (0...1).contains(level) { point.batteryPercent = Int((level * 100).rounded()) }
            }
            do {
                try Task.checkCancellation()
                try await family.sendPosition(point, for: item)
                guard !Task.isCancelled else { return }
                sent = true
                IumrahHaptics.success()
            } catch {
                if !Task.isCancelled { failure = .sanitized(error) }
            }
        }
    }
}

@MainActor
private final class FamilySingleFix: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var busy = false
    @Published private(set) var failed = false
    @Published private(set) var point: FamilySharedPoint?
    private var manager: CLLocationManager?
    private var since = Date.distantFuture
    private var timeout: Task<Void, Never>?

    func begin() {
        clear()
        failed = false
        busy = true
        since = .now
        let source = CLLocationManager()
        manager = source
        source.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        source.delegate = self
        timeout = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(35)) } catch { return }
            self?.fail()
        }
        if source.authorizationStatus == .notDetermined { source.requestWhenInUseAuthorization() }
        else { locationManagerDidChangeAuthorization(source) }
    }

    func clear() {
        timeout?.cancel()
        timeout = nil
        manager?.delegate = nil
        manager?.stopUpdatingLocation()
        manager = nil
        point = nil
        busy = false
    }

    private func fail() { clear(); failed = true }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager === self.manager, busy else { return }
        switch manager.authorizationStatus {
        case .notDetermined: return
        case .authorizedAlways, .authorizedWhenInUse: manager.startUpdatingLocation()
        default: fail()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === self.manager, busy, let result = locations.last(where: {
            $0.timestamp >= since && $0.horizontalAccuracy >= 0 && CLLocationCoordinate2DIsValid($0.coordinate)
        }) else { return }
        clear()
        point = FamilySharedPoint(latitude: result.coordinate.latitude, longitude: result.coordinate.longitude,
                                  accuracyMeters: result.horizontalAccuracy,
                                  measuredAt: (result.timestamp.timeIntervalSince1970 * 1000).rounded())
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if manager === self.manager { fail() }
    }
}
