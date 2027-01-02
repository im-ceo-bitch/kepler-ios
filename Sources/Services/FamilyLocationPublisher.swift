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
    private var sensor = FamilyLocationSource()
    private var requiresVerification = false
    private var previousVerification: Date?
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
        if active, !states.isEmpty {
            let retained = states.filter { key, _ in family.sent.contains { $0.id == key } }
            if retained.count != states.count { states = retained }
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
        guard family.lastError == nil, family.verifiedAt != nil else {
            states[item.id] = .ended(.server(family.lastError ?? .unavailable))
            return
        }
        guard IumrahConnectivityMonitor.shared.status != .offline else {
            states[item.id] = .ended(.server(.offline))
            return
        }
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
        guard active, UIApplication.shared.applicationState == .active, !blocked, sensor.running,
              let channel = channels[item.id], channel.permit.confirmedAt != nil,
              channel.refreshDeadline == nil, valid(channel), item.version == channel.item.version,
              let current = family?.sent.first(where: { $0.id == item.id }),
              let request = item.requests?.first(where: { $0.kind == "refresh" }),
              current.requests?.contains(request) == true, request.visible(to: current.access, now: .now)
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
              channel.permit.matches(current), !channel.permit.timedOut(),
              channel.waitingForFirstFix.map({ $0 > .now }) ?? true,
              channel.permit.confirmedAt != nil || channel.authorizationDeadline > .now else { return false }
        if UIApplication.shared.applicationState == .background {
            guard channel.permit.inBackground, channel.permit.confirmedAt != nil else { return false }
        }
        return true
    }

    private var blocked: Bool {
        requiresVerification || IumrahConnectivityMonitor.shared.status == .offline || family?.lastError != nil
    }

    private func authorize(_ source: CLLocationManager) {
        guard source === manager else { return }
        switch source.authorizationStatus {
        case .notDetermined:
            for channel in Array(channels.values) where channel.contacted { end(channel, reason: .denied) }
        case .authorizedWhenInUse, .authorizedAlways:
            guard active, UIApplication.shared.applicationState == .active else { configure(); return }
            for channel in Array(channels.values) where !channel.contacted {
                guard valid(channel), !blocked else { end(channel); continue }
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
            guard !Task.isCancelled, UIApplication.shared.applicationState == .active,
                  let source = self.manager, FamilyLocationSource.authorized(source),
                  !self.blocked, self.valid(channel),
                  (family.sent.first(where: { $0.id == channel.item.id })?.locationUntil ?? 0) <=
                    Date.now.timeIntervalSince1970 * 1_000 else { self.end(channel); return }
            do {
                let end = try await family.startLocation(for: channel.item, requestKey: channel.key, until: channel.permit.until)
                guard !Task.isCancelled, self.valid(channel), FamilyLocationSource.authorized(source),
                      UIApplication.shared.applicationState == .active,
                      channel.permit.confirm(until: end), self.valid(channel) else {
                    self.end(channel)
                    return
                }
                channel.work = nil
                channel.waitingForFirstFix = .now.advanced(by: FamilyLocationPermit.outageLimit)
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
        let live = channels.values.filter { $0.permit.confirmedAt != nil && valid($0) }
        if !live.isEmpty && (IumrahConnectivityMonitor.shared.status == .offline || family?.lastError != nil) {
            if !requiresVerification { previousVerification = family?.verifiedAt }
            requiresVerification = true
        } else if requiresVerification, IumrahConnectivityMonitor.shared.status == .online,
                  let verified = family?.verifiedAt, verified != previousVerification {
            requiresVerification = false
            previousVerification = nil
        }
        let pause = blocked || !FamilyLocationSource.authorized(source)
        if pause || sensor.changedPrecision(source) {
            for channel in live {
                channel.work?.cancel()
                channel.work = nil
                if pause {
                    channel.permit.interrupt()
                    display(channel)
                }
            }
        }
        if live.isEmpty || pause { sensor.stop(source) }
        let economy = FamilyLocationSource.economy(source)
        let available = !pause && (sensor.running || live.contains { $0.permit.canAttempt(lowPower: economy) })
        #if os(iOS) && !targetEnvironment(macCatalyst)
        let background = available && Self.backgroundSupported && live.contains { $0.permit.inBackground }
            && (sensor.running || UIApplication.shared.applicationState == .active)
        if source.allowsBackgroundLocationUpdates != background {
            source.allowsBackgroundLocationUpdates = background
            source.showsBackgroundLocationIndicator = background
        }
        if !source.pausesLocationUpdatesAutomatically { source.pausesLocationUpdatesAutomatically = true }
        #endif
        if channels.isEmpty {
            requiresVerification = false
            previousVerification = nil
            source.delegate = nil
            manager = nil
            NotificationCenter.default.removeObserver(self)
            return
        }
        guard !live.isEmpty, available else { return }
        let acquiring = live.contains {
            ($0.refreshDeadline != nil || $0.waitingForFirstFix != nil) && $0.permit.canAttempt(lowPower: economy)
        }
        sensor.tune(source, acquiring: acquiring, delayed: live.allSatisfy { $0.permit.interrupted != nil })
    }

    private func audit() {
        let clock = ContinuousClock.now
        for channel in Array(channels.values) {
            if channel.permit.timedOut(at: clock) ||
                (channel.waitingForFirstFix.map { $0 <= clock } ?? false) ||
                (channel.permit.confirmedAt == nil && channel.authorizationDeadline <= clock) {
                end(channel, reason: .timeout)
                continue
            }
            guard valid(channel) else { end(channel); continue }
            if channel.contacted, let manager, !FamilyLocationSource.authorized(manager) {
                end(channel, reason: .denied)
                continue
            }
            if let failure = family?.lastError, !["OFFLINE", "RATE_LIMITED", "FAMILY_UNAVAILABLE"].contains(failure.code) {
                end(channel, reason: .server(failure))
                continue
            }
            if blocked, channel.permit.confirmedAt == nil {
                end(channel, reason: .server(family?.lastError ?? .offline))
                continue
            }
            if channel.refreshDeadline.map({ $0 <= clock }) == true {
                channel.refreshSince = nil
                channel.refreshDeadline = nil
            }
            display(channel)
        }
        configure()
        schedule()
    }

    /// One lightweight wake-up for all deadlines, never a repeating GPS request.
    private func schedule() {
        wake?.cancel()
        wake = nil
        guard !channels.isEmpty else { return }
        let now = ContinuousClock.now
        var target = now.advanced(by: .seconds(30))
        let economy = manager.map { FamilyLocationSource.economy($0) } ?? false
        if let burst = sensor.burstUntil, burst > now { target = min(target, burst) }
        for channel in channels.values {
            target = min(target, channel.permit.expires)
            if channel.permit.confirmedAt == nil { target = min(target, channel.authorizationDeadline) }
            if let since = channel.permit.interrupted { target = min(target, since.advanced(by: FamilyLocationPermit.outageLimit)) }
            if let first = channel.waitingForFirstFix { target = min(target, first) }
            if let refresh = channel.refreshDeadline { target = min(target, refresh) }
            if !blocked, !sensor.running || channel.refreshDeadline != nil || channel.waitingForFirstFix != nil,
               let retry = channel.permit.nextAttempt(lowPower: economy), retry > now { target = min(target, retry) }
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

    private func dispatch(_ raw: FamilySharedPoint, source: CLLocationManager) {
        let economy = FamilyLocationSource.economy(source)
        // One hardware read at most, even when several recipients opted in.
        lazy var level = IumrahFamilyBatteryReading.percent()
        for channel in Array(channels.values) where channel.work == nil && channel.permit.confirmedAt != nil {
            guard valid(channel), let family else { end(channel); continue }
            if let since = channel.refreshSince, raw.measuredAt < since.timeIntervalSince1970 * 1_000 { continue }
            guard let point = channel.permit.prepare(raw, lowPower: economy, reducedAccuracy: sensor.reduced,
                                                     battery: { level }) else { continue }
            channel.work = Task { @MainActor [weak self, weak channel] in
                guard let self, let channel, !Task.isCancelled else { return }
                guard self.valid(channel) else { self.end(channel); return }
                guard !self.blocked, FamilyLocationSource.authorized(source), !self.sensor.changedPrecision(source)
                else { self.audit(); return }
                do {
                    try await family.sendPosition(point, for: channel.item, requestKey: channel.key)
                    guard !Task.isCancelled else { return }
                    guard self.valid(channel) else { self.end(channel); return }
                    let measured = Date(timeIntervalSince1970: point.measuredAt / 1_000)
                    channel.permit.delivered(at: measured)
                    channel.waitingForFirstFix = nil
                    if let since = channel.refreshSince, measured >= since {
                        channel.refreshSince = nil
                        channel.refreshDeadline = nil
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    let error = FamilyAccessError.sanitized(error)
                    guard ["OFFLINE", "RATE_LIMITED", "FAMILY_UNAVAILABLE"].contains(error.code) else {
                        self.end(channel, reason: .server(error))
                        return
                    }
                    channel.permit.interrupt()
                }
                channel.work = nil
                self.audit()
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorize(manager)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === self.manager, sensor.running else { return }
        guard !blocked, FamilyLocationSource.authorized(manager), !sensor.changedPrecision(manager)
        else { audit(); return }
        switch sensor.reading(locations) {
        case .ignored: break
        case .poor: interrupt()
        case .fix(let value): dispatch(value, source: manager)
        }
    }

    private func interrupt() {
        var changed = false
        for channel in channels.values where channel.permit.confirmedAt != nil && channel.permit.interrupted == nil {
            channel.permit.interrupt()
            changed = true
        }
        if changed { audit() }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard manager === self.manager, sensor.running || (error as? CLError)?.code == .denied else { return }
        if let failure = error as? CLError, failure.code == .locationUnknown {
            interrupt()
        } else {
            let denied = (error as? CLError)?.code == .denied
            for channel in Array(channels.values) { end(channel, reason: denied ? .denied : .interrupted) }
        }
    }

    func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) {
        guard manager === self.manager, sensor.running else { return }
        for channel in Array(channels.values) { end(channel, reason: .interrupted) }
    }

    @objc private func enteredBackground() {
        active = false
        for channel in Array(channels.values) where !channel.permit.inBackground || channel.permit.confirmedAt == nil {
            end(channel)
        }
        audit()
    }

    @objc private func terminating() { stopAll() }
    @objc nonisolated private func powerChanged() {
        Task { @MainActor [weak self] in self?.audit() }
    }
}
