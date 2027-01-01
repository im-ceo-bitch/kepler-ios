import Combine
import CoreLocation
import Foundation
import UIKit

/// One foreground-initiated iOS source, independent recipient consent and uploads.
/// No request, account change, app launch or tab switch can start this source.
@MainActor
final class FamilyLocationPublisher: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    enum Failure: Equatable {
        case denied, interrupted, timeout, unavailable, server(FamilyAccessError)
    }

    enum State: Equatable {
        case permission, starting
        case active(until: Date, background: Bool, last: Date?, delayed: Bool, updating: Bool)
        case ended(Failure)
    }

    @MainActor
    private final class Channel {
        let item: FamilyAccessItem
        let owner: String
        let key: String
        let scope: UUID
        var permit: FamilyLocationPermit
        let authorizationDeadline = ContinuousClock.now.advanced(by: .seconds(90))
        var contacted = false
        var waitingForFirstFix: ContinuousClock.Instant?
        var refreshSince: Date?
        var refreshDeadline: ContinuousClock.Instant?
        var work: Task<Void, Never>?

        init(_ item: FamilyAccessItem, _ owner: String, _ key: String, _ scope: UUID, _ permit: FamilyLocationPermit) {
            self.item = item
            self.owner = owner
            self.key = key
            self.scope = scope
            self.permit = permit
        }
    }

    @Published private(set) var states: [String: State] = [:]
    private weak var family: FamilyAccessStore?
    private weak var account: IumrahAccountStore?
    private var channels: [String: Channel] = [:]
    private var manager: CLLocationManager?
    private var running = false
    private var wake: Task<Void, Never>?
    private var active = false

    static var backgroundSupported: Bool {
        #if os(iOS) && !targetEnvironment(macCatalyst)
        return (Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String])?.contains("location") == true
        #else
        return false
        #endif
    }

    func isPublishing(_ item: FamilyAccessItem) -> Bool {
        channels[item.id]?.item.version == item.version && channels[item.id] != nil
    }

    func reconcile(family: FamilyAccessStore, token: String?, owner: String?, active: Bool) {
        self.active = active
        if self.family !== family || owner != account?.iumrahID || token != account?.bearerToken ||
            !family.matchesAccount(token: token, owner: owner) {
            stopAll()
        }
        self.family = family
        if active {
            states = states.filter { key, _ in family.sent.contains { $0.id == key } }
        }
        audit()
        if active, let manager { authorize(manager) }
    }

    func start(_ item: FamilyAccessItem, length: FamilyLocationLength, background: Bool,
               family: FamilyAccessStore, account: IumrahAccountStore) {
        guard channels[item.id] == nil, UIApplication.shared.applicationState == .active,
              !background || Self.backgroundSupported, account.isAuthenticated,
              let owner = account.iumrahID, let token = account.bearerToken,
              family.matchesAccount(token: token, owner: owner),
              let permit = FamilyLocationPermit(item, length: length, inBackground: background),
              let current = family.sent.first(where: { $0.id == item.id }), permit.matches(current),
              (current.locationUntil ?? 0) <= Date.now.timeIntervalSince1970 * 1_000,
              !family.pendingRevocations.contains(item.id), !family.pendingLocationStops.contains(item.id)
        else { return }
        guard Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") != nil,
              let key = try? FamilyAccessStore.makeLocationKey() else {
            states[item.id] = .ended(.unavailable)
            return
        }
        if self.family !== family || self.account !== account { stopAll() }
        self.family = family
        self.account = account
        active = true
        channels[item.id] = Channel(item, owner, key, family.locatorIdentity, permit)
        states[item.id] = .permission
        if manager == nil {
            let source = CLLocationManager()
            manager = source
            source.delegate = self
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(enteredBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
            center.addObserver(self, selector: #selector(terminating), name: UIApplication.willTerminateNotification, object: nil)
            center.addObserver(self, selector: #selector(powerChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
            if source.authorizationStatus == .notDetermined { source.requestWhenInUseAuthorization() }
        }
        if let manager { authorize(manager) }
        schedule()
    }

    /// A refresh request alone never changes accuracy or starts GPS. A tap while
    /// already sharing asks for one new reading, still subject to throttling.
    func refreshNow(for item: FamilyAccessItem) {
        guard active, UIApplication.shared.applicationState == .active,
              let channel = channels[item.id], channel.permit.confirmedAt != nil,
              channel.refreshDeadline == nil, valid(channel),
              item.access.allows(.refreshLocation), item.requests?.contains(where: { $0.kind == "refresh" }) == true
        else { return }
        channel.refreshSince = .now
        channel.refreshDeadline = .now.advanced(by: .seconds(105))
        display(channel)
        configure()
        schedule()
    }

    func stop(id: String) {
        if let channel = channels[id] { end(channel) }
    }

    func stopAll() {
        for channel in Array(channels.values) { end(channel) }
        states.removeAll()
    }

    private func end(_ channel: Channel, reason: Failure? = nil) {
        let id = channel.item.id
        guard channels[id] === channel else { return }
        channels.removeValue(forKey: id)
        channel.work?.cancel()
        channel.work = nil
        states[id] = reason.map(State.ended)
        // Release the sensor first, even if the network or local queue is unavailable.
        configure()
        schedule()
        if channel.contacted {
            family?.queueLocationStop(for: channel.item, requestKey: channel.key,
                                      until: channel.permit.until, owner: channel.owner)
        }
    }

    private func valid(_ channel: Channel) -> Bool {
        let id = channel.item.id
        guard channels[id] === channel, let family, let account, account.isAuthenticated,
              channel.scope == family.locatorIdentity,
              channel.owner == account.iumrahID, let token = account.bearerToken,
              family.matchesAccount(token: token, owner: channel.owner),
              let current = family.sent.first(where: { $0.id == id }),
              !family.pendingLocationStops.contains(id), !family.pendingRevocations.contains(id),
              channel.permit.matches(current), !channel.permit.timedOut() else { return false }
        if UIApplication.shared.applicationState == .background {
            guard channel.permit.inBackground, channel.permit.confirmedAt != nil else { return false }
        }
        return true
    }

    private func authorize(_ source: CLLocationManager) {
        guard source === manager else { return }
        switch source.authorizationStatus {
        case .notDetermined:
            for channel in Array(channels.values) where channel.contacted { end(channel, reason: .denied) }
        case .authorizedWhenInUse, .authorizedAlways:
            guard active, UIApplication.shared.applicationState == .active else { configure(); return }
            for channel in Array(channels.values) where !channel.contacted {
                guard valid(channel) else { end(channel); continue }
                begin(channel)
            }
            configure()
        default:
            for channel in Array(channels.values) { end(channel, reason: .denied) }
        }
    }

    private func begin(_ channel: Channel) {
        guard let family else { end(channel); return }
        channel.contacted = true
        states[channel.item.id] = .starting
        channel.work = Task { @MainActor [weak self, weak channel] in
            guard let self, let channel else { return }
            guard UIApplication.shared.applicationState == .active, self.valid(channel) else { self.end(channel); return }
            do {
                let end = try await family.startLocation(for: channel.item, requestKey: channel.key, until: channel.permit.until)
                guard !Task.isCancelled, self.valid(channel),
                      UIApplication.shared.applicationState == .active,
                      channel.permit.confirm(until: end), self.valid(channel) else {
                    self.end(channel)
                    return
                }
                channel.work = nil
                channel.waitingForFirstFix = .now.advanced(by: .seconds(300))
                self.display(channel)
                self.configure()
                self.schedule()
            } catch {
                guard !Task.isCancelled else { return }
                self.end(channel, reason: .server(.sanitized(error)))
            }
        }
    }

    private func configure() {
        guard let source = manager else { return }
        let live = channels.values.filter { $0.permit.confirmedAt != nil }
        if live.isEmpty, running {
            source.stopUpdatingLocation()
            running = false
        }
        #if os(iOS) && !targetEnvironment(macCatalyst)
        let background = Self.backgroundSupported && live.contains { $0.permit.inBackground }
        if source.allowsBackgroundLocationUpdates != background {
            source.allowsBackgroundLocationUpdates = background
            source.showsBackgroundLocationIndicator = background
        }
        source.pausesLocationUpdatesAutomatically = true
        #endif
        if channels.isEmpty {
            source.delegate = nil
            manager = nil
            NotificationCenter.default.removeObserver(self)
            return
        }
        guard !live.isEmpty else { return }
        let economy = ProcessInfo.processInfo.isLowPowerModeEnabled || source.accuracyAuthorization == .reducedAccuracy
        source.desiredAccuracy = economy ? kCLLocationAccuracyHundredMeters : kCLLocationAccuracyNearestTenMeters
        source.distanceFilter = live.contains { $0.refreshDeadline != nil || $0.waitingForFirstFix != nil }
            ? kCLDistanceFilterNone : (economy ? 100 : 30)
        if !running {
            source.startUpdatingLocation()
            running = true
        }
    }

    private func audit() {
        let clock = ContinuousClock.now
        let offline = !channels.isEmpty && IumrahConnectivityMonitor.shared.status == .offline
        for channel in Array(channels.values) {
            if channel.permit.timedOut(at: clock) ||
                (channel.waitingForFirstFix.map { $0 <= clock } ?? false) ||
                (channel.permit.confirmedAt == nil && channel.authorizationDeadline <= clock) {
                end(channel, reason: .timeout)
                continue
            }
            guard valid(channel) else { end(channel); continue }
            if channel.refreshDeadline.map({ $0 <= clock }) == true {
                channel.refreshSince = nil
                channel.refreshDeadline = nil
                configure()
            }
            if offline { channel.permit.interrupt(at: clock) }
            display(channel)
        }
        schedule()
    }

    /// One lightweight wake-up for all deadlines, never a repeating GPS request.
    private func schedule() {
        wake?.cancel()
        wake = nil
        guard !channels.isEmpty else { return }
        let now = ContinuousClock.now
        var target = now.advanced(by: .seconds(30))
        for channel in channels.values {
            target = min(target, channel.permit.expires)
            if channel.permit.confirmedAt == nil { target = min(target, channel.authorizationDeadline) }
            if let since = channel.permit.interrupted { target = min(target, since.advanced(by: .seconds(300))) }
            if let first = channel.waitingForFirstFix { target = min(target, first) }
            if let refresh = channel.refreshDeadline { target = min(target, refresh) }
        }
        wake = Task { @MainActor [weak self] in
            do { try await Task.sleep(until: target, clock: .continuous) } catch { return }
            guard !Task.isCancelled else { return }
            self?.audit()
        }
    }

    private func display(_ channel: Channel) {
        guard channel.permit.confirmedAt != nil else { return }
        let state = State.active(until: channel.permit.until, background: channel.permit.inBackground,
                                 last: channel.permit.lastDelivery, delayed: channel.permit.interrupted != nil,
                                 updating: channel.refreshDeadline != nil)
        if states[channel.item.id] != state { states[channel.item.id] = state }
    }

    private func dispatch(_ raw: FamilySharedPoint) {
        let economy = ProcessInfo.processInfo.isLowPowerModeEnabled || manager?.accuracyAuthorization == .reducedAccuracy
        for channel in Array(channels.values) where channel.work == nil && channel.permit.confirmedAt != nil {
            guard valid(channel), let family else { end(channel); continue }
            guard let point = channel.permit.prepare(raw, lowPower: economy, battery: {
                IumrahFamilyBatteryReading.percent()
            }) else { continue }
            channel.work = Task { @MainActor [weak self, weak channel] in
                guard let self, let channel else { return }
                guard self.valid(channel) else { self.end(channel); return }
                defer { channel.work = nil }
                do {
                    try await family.sendPosition(point, for: channel.item, requestKey: channel.key)
                    guard !Task.isCancelled, self.valid(channel) else { self.end(channel); return }
                    let measured = Date(timeIntervalSince1970: point.measuredAt / 1_000)
                    channel.permit.delivered(at: measured)
                    channel.waitingForFirstFix = nil
                    if let since = channel.refreshSince, measured >= since {
                        channel.refreshSince = nil
                        channel.refreshDeadline = nil
                    }
                    self.configure()
                } catch {
                    guard !Task.isCancelled else { return }
                    let error = FamilyAccessError.sanitized(error)
                    guard ["OFFLINE", "RATE_LIMITED", "FAMILY_UNAVAILABLE"].contains(error.code) else {
                        self.end(channel, reason: .server(error))
                        return
                    }
                    channel.permit.interrupt()
                }
                self.display(channel)
                self.schedule()
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorize(manager)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === self.manager, running, let fix = locations.last,
              CLLocationCoordinate2DIsValid(fix.coordinate), fix.horizontalAccuracy >= 0,
              manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse
        else { return }
        dispatch(FamilySharedPoint(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                                   accuracyMeters: fix.horizontalAccuracy,
                                   measuredAt: (fix.timestamp.timeIntervalSince1970 * 1_000).rounded()))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard manager === self.manager else { return }
        if let failure = error as? CLError, failure.code == .locationUnknown {
            for channel in channels.values {
                channel.permit.interrupt()
                display(channel)
            }
            schedule()
        } else {
            let denied = (error as? CLError)?.code == .denied
            for channel in Array(channels.values) { end(channel, reason: denied ? .denied : .interrupted) }
        }
    }

    func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) {
        guard manager === self.manager else { return }
        for channel in Array(channels.values) { end(channel, reason: .interrupted) }
    }

    @objc private func enteredBackground() {
        active = false
        for channel in Array(channels.values) where !channel.permit.inBackground || channel.permit.confirmedAt == nil {
            end(channel)
        }
    }

    @objc private func terminating() { stopAll() }
    @objc nonisolated private func powerChanged() {
        Task { @MainActor [weak self] in self?.configure() }
    }
}
