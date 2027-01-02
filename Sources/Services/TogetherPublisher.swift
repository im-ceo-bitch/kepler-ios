import Foundation
import CoreLocation
import UIKit

/// One foreground-initiated session for a fixed audience. Rejoining, scanning
/// a QR, refreshing the room, or receiving a request cannot turn this on.
@MainActor
final class TogetherPublisher: NSObject, @preconcurrency CLLocationManagerDelegate {
    let roomID: String
    let targets: [String]
    var validScope: (() -> Bool)?
    var onConfirmed: ((TogetherRoom) -> Void)?
    var canResume: (() -> Bool)?
    var background: Bool { permit.inBackground }
    var stopCommand: TogetherCommand? {
        contacted ? TogetherCommand(op: "stop", roomID: roomID, requestKey: permit.id) : nil
    }

    private let sender: String
    private let auth: TogetherService.Credentials
    private var permit: FamilyLocationPermit
    private var source: CLLocationManager?
    private var sensor = FamilyLocationSource()
    private var waitingForAccess = false
    private var completion: ((FamilyAccessError?) -> Void)?
    private var contacted = false
    private var ended = false
    private var work: Task<Void, Never>?
    private var wake: Task<Void, Never>?
    private var pending: ContinuousClock.Instant? = .now.advanced(by: .seconds(90))

    init?(room: TogetherRoom, auth: TogetherService.Credentials, hours: Int,
          targets: [String], battery: Bool, background: Bool) {
        guard UIApplication.shared.applicationState == .active,
              !background || FamilyLocationPublisher.backgroundSupported,
              Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") != nil,
              (auth.token != nil) != (auth.guest != nil),
              let current = room.visible(at: .now),
              let me = current.members.first(where: { $0.id == current.me }), me.until == nil,
              !targets.isEmpty, Set(targets).count == targets.count, !targets.contains(current.me),
              Set(targets).isSubset(of: Set(current.members.map(\.id))),
              let length = FamilyLocationLength(rawValue: hours),
              let key = try? FamilyAccessStore.makeLocationKey(), IumrahFamilyPolicy.invite(key),
              let consent = FamilyLocationPermit(streamKey: key, deadline: Date(timeIntervalSince1970: current.until / 1_000),
                                                 length: length, battery: battery, inBackground: background)
        else { return nil }
        self.roomID = current.id
        self.sender = current.me
        self.targets = targets
        self.permit = consent
        self.auth = auth
        super.init()
    }

    func valid(in room: TogetherRoom) -> Bool {
        guard valid, let room = room.visible(at: .now), room.id == roomID, room.me == sender,
              Set(targets).isSubset(of: Set(room.members.map(\.id))),
              room.until >= (permit.until.timeIntervalSince1970 * 1_000).rounded() else { return false }
        // Confirmation updates the store and invalidates any pre-start list.
        // A missing deadline on a subsequent list means a remote stop.
        if permit.confirmedAt != nil {
            return room.members.first(where: { $0.id == sender })?.until ==
                (permit.until.timeIntervalSince1970 * 1_000).rounded()
        }
        return true
    }

    private var valid: Bool {
        !ended && validScope?() != false && Date.now < permit.until && ContinuousClock.now < permit.expires
            && !permit.timedOut() && (pending.map { $0 > .now } ?? true)
            && (UIApplication.shared.applicationState != .background || (background && permit.confirmedAt != nil))
    }

    func begin(_ completion: @escaping (FamilyAccessError?) -> Void) {
        guard source == nil, !ended else { return }
        self.completion = completion
        guard valid, UIApplication.shared.applicationState == .active else { finish(); return }
        guard IumrahConnectivityMonitor.shared.status != .offline else { finish(.offline); return }
        let manager = CLLocationManager()
        source = manager
        manager.delegate = self
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(check), name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(terminate), name: UIApplication.willTerminateNotification, object: nil)
        center.addObserver(self, selector: #selector(powerChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        else { locationManagerDidChangeAuthorization(manager) }
        schedule()
    }

    func end() {
        guard !ended else { return }
        ended = true
        completion = nil
        onConfirmed = nil
        validScope = nil
        canResume = nil
        source?.delegate = nil
        if let source { sensor.stop(source) }
        #if os(iOS) && !targetEnvironment(macCatalyst)
        if source?.allowsBackgroundLocationUpdates == true {
            source?.allowsBackgroundLocationUpdates = false
            source?.showsBackgroundLocationIndicator = false
        }
        #endif
        source = nil
        NotificationCenter.default.removeObserver(self)
        wake?.cancel()
        work?.cancel()
        work = nil
        wake = nil
    }

    private func finish(_ error: FamilyAccessError? = nil) {
        let callback = completion
        end()
        callback?(error)
    }

    private func confirmedStream(_ response: TogetherResponse) throws -> (room: TogetherRoom, deadline: Date) {
        guard let room = response.room?.visible(at: .now), room.id == roomID, room.me == sender,
              Set(targets).isSubset(of: Set(room.members.map(\.id))),
              let end = room.members.first(where: { $0.id == sender })?.until else {
            throw FamilyAccessError(code: "ACCESS_DENIED")
        }
        return (room, Date(timeIntervalSince1970: end / 1_000))
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard source === manager, !ended else { return }
        switch manager.authorizationStatus {
        case .notDetermined where !contacted: return
        case .authorizedWhenInUse, .authorizedAlways:
            if contacted { check(); return }
            guard UIApplication.shared.applicationState == .active else { return }
            contacted = true
            work = Task { @MainActor [weak self] in await self?.start() }
        default: finish(.init(code: "LOCATION_DENIED"))
        }
    }

    private func start() async {
        guard !Task.isCancelled, valid, UIApplication.shared.applicationState == .active,
              let source, FamilyLocationSource.authorized(source) else { finish(); return }
        guard IumrahConnectivityMonitor.shared.status != .offline else { finish(.offline); return }
        let request = TogetherCommand(op: "start", roomID: roomID, requestKey: permit.id, targets: targets,
                                      until: (permit.until.timeIntervalSince1970 * 1_000).rounded())
        do {
            let response = try await TogetherService.send(request, credentials: auth)
            guard !Task.isCancelled, valid, UIApplication.shared.applicationState == .active,
                  FamilyLocationSource.authorized(source) else { finish(); return }
            let stream = try confirmedStream(response)
            guard permit.confirm(until: stream.deadline) else { finish(.unavailable); return }
            work = nil
            pending = .now.advanced(by: FamilyLocationPermit.outageLimit)
            onConfirmed?(stream.room)
            onConfirmed = nil
            check()
        } catch {
            if !Task.isCancelled { finish(.sanitized(error)) }
        }
    }

    func reconcile() { check() }

    /// A failed room read can precede the network monitor's offline signal.
    /// Never rely on a cached membership while the store is obscured.
    func accessInterrupted() {
        guard !ended else { return }
        guard permit.confirmedAt != nil else { finish(.offline); return }
        waitingForAccess = true
        permit.interrupt()
        check()
    }

    private func tune(_ source: CLLocationManager) {
        let offline = IumrahConnectivityMonitor.shared.status == .offline
        if offline {
            waitingForAccess = true
            permit.interrupt()
        } else if waitingForAccess, IumrahConnectivityMonitor.shared.status == .online,
                  canResume?() == true {
            waitingForAccess = false
        }
        if waitingForAccess || sensor.changedPrecision(source) {
            work?.cancel()
            work = nil
        }
        if waitingForAccess { sensor.stop(source) }
        let ready = permit.canAttempt(lowPower: FamilyLocationSource.economy(source))
        // Do not consume the first post-recovery fix during a send cooldown.
        let available = !waitingForAccess && (sensor.running || ready)
        #if os(iOS) && !targetEnvironment(macCatalyst)
        let allowed = available && background && FamilyLocationPublisher.backgroundSupported &&
            (sensor.running || UIApplication.shared.applicationState == .active)
        if source.allowsBackgroundLocationUpdates != allowed {
            source.allowsBackgroundLocationUpdates = allowed
            source.showsBackgroundLocationIndicator = allowed
        }
        if !source.pausesLocationUpdatesAutomatically { source.pausesLocationUpdatesAutomatically = true }
        #endif
        guard available else { return }
        sensor.tune(source, acquiring: pending != nil && ready, delayed: permit.interrupted != nil)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard source === manager, sensor.running else { return }
        guard valid, FamilyLocationSource.authorized(manager), !sensor.changedPrecision(manager),
              IumrahConnectivityMonitor.shared.status != .offline else { check(); return }
        guard work == nil else { return }
        let value: FamilySharedPoint
        switch sensor.reading(locations) {
        case .ignored: return
        case .poor: interrupt(); return
        case .fix(let fix): value = fix
        }
        guard let point = permit.prepare(value, lowPower: FamilyLocationSource.economy(manager),
                                         reducedAccuracy: sensor.reduced, battery: {
            IumrahFamilyBatteryReading.percent()
        }) else { return }
        work = Task { @MainActor [weak self] in await self?.upload(point) }
    }

    private func upload(_ point: FamilySharedPoint) async {
        guard !Task.isCancelled else { return }
        guard valid, let source, FamilyLocationSource.authorized(source), !sensor.changedPrecision(source),
              IumrahConnectivityMonitor.shared.status != .offline else { check(); return }
        let command = TogetherCommand(op: "position", roomID: roomID, latitude: point.latitude,
                                      longitude: point.longitude, requestKey: permit.id,
                                      accuracyMeters: point.accuracyMeters, measuredAt: point.measuredAt,
                                      batteryPercent: point.batteryPercent)
        do {
            let reply = try await TogetherService.send(command, credentials: auth)
            guard !Task.isCancelled else { return }
            guard valid, try confirmedStream(reply).deadline == permit.until else { finish(); return }
            permit.delivered(at: Date(timeIntervalSince1970: point.measuredAt / 1_000))
            pending = nil
        } catch {
            guard !Task.isCancelled else { return }
            let failure = FamilyAccessError.sanitized(error)
            guard ["OFFLINE", "RATE_LIMITED", "FAMILY_UNAVAILABLE"].contains(failure.code)
            else { finish(failure); return }
            permit.interrupt()
        }
        work = nil
        check()
    }

    private func interrupt() {
        guard permit.interrupted == nil else { return }
        permit.interrupt()
        check()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard source === manager, sensor.running || (error as? CLError)?.code == .denied else { return }
        if (error as? CLError)?.code == .locationUnknown {
            interrupt()
        } else {
            finish((error as? CLError)?.code == .denied ? .init(code: "LOCATION_DENIED") : .unavailable)
        }
    }

    func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) {
        if source === manager, sensor.running { finish(.init(code: "LOCATION_TIMEOUT")) }
    }

    @objc private func becameActive() {
        check()
        if let source { locationManagerDidChangeAuthorization(source) }
    }
    @objc private func terminate() { finish() }
    @objc nonisolated private func powerChanged() {
        Task { @MainActor [weak self] in self?.check() }
    }

    @objc private func check() {
        let clock = ContinuousClock.now
        if permit.timedOut(at: clock) || pending.map({ $0 <= clock }) == true {
            finish(.init(code: "LOCATION_TIMEOUT"))
            return
        }
        guard valid, let source else { finish(); return }
        if contacted && !FamilyLocationSource.authorized(source) { finish(.init(code: "LOCATION_DENIED")); return }
        if permit.confirmedAt != nil {
            tune(source)
        } else if IumrahConnectivityMonitor.shared.status == .offline {
            finish(.offline)
            return
        }
        schedule()
    }

    private func schedule() {
        wake?.cancel()
        guard !ended else { return }
        var next = min(permit.expires, ContinuousClock.now.advanced(by: .seconds(30)))
        if let pending { next = min(next, pending) }
        if let burst = sensor.burstUntil, burst > .now { next = min(next, burst) }
        if !waitingForAccess, !sensor.running || pending != nil,
           let source, let retry = permit.nextAttempt(lowPower: FamilyLocationSource.economy(source)),
           retry > .now { next = min(next, retry) }
        if let offline = permit.interrupted { next = min(next, offline.advanced(by: FamilyLocationPermit.outageLimit)) }
        wake = Task { @MainActor [weak self] in
            do { try await Task.sleep(until: next, clock: .continuous) } catch { return }
            if !Task.isCancelled { self?.check() }
        }
    }
}
