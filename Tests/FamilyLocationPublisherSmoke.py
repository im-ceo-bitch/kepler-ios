"""Run real publisher and consent code with a deterministic, non-iOS GPS driver.

Only unavailable SDK adapters and the simulated server are replaced here.
This cannot validate system background execution or permission prompts.
"""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / 'Sources/Core'
DRIVER = r'''
import Foundation

@propertyWrapper struct Published<T> { var wrappedValue: T }
protocol ObservableObject {}
@MainActor final class UIApplication {
    static let shared = UIApplication()
    enum State { case active, inactive, background }
    var applicationState = State.active
}
extension ProcessInfo {
    @MainActor static var lowPower = false
    @MainActor var isLowPowerModeEnabled: Bool { Self.lowPower }
}
protocol CLLocationManagerDelegate: AnyObject {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager)
}
struct CLLocation {
    struct Coordinate { let latitude, longitude: Double }
    let timestamp: Date
    let horizontalAccuracy: Double
    let coordinate = Coordinate(latitude: 21, longitude: 39)
}
func CLLocationCoordinate2DIsValid(_: CLLocation.Coordinate) -> Bool { true }
struct CLError: Error {
    enum Code { case locationUnknown, denied }
    let code: Code
}
let kCLLocationAccuracyHundredMeters = 100.0
let kCLLocationAccuracyNearestTenMeters = 10.0
let kCLDistanceFilterNone = -1.0
@MainActor final class CLLocationManager {
    enum Permission { case authorizedWhenInUse, authorizedAlways, notDetermined, denied }
    enum Accuracy { case fullAccuracy, reducedAccuracy }
    static var latest: CLLocationManager?
    static var count = 0
    init() { Self.latest = self; Self.count += 1 }
    weak var delegate: CLLocationManagerDelegate?
    var updates = 0, permissionPrompts = 0
    var desiredAccuracy = 0.0, distanceFilter = 0.0
    var authorizationStatus = Permission.notDetermined
    var accuracyAuthorization = Accuracy.fullAccuracy
    var allowsBackgroundLocationUpdates = false
    var showsBackgroundLocationIndicator = false
    var pausesLocationUpdatesAutomatically = false
    func startUpdatingLocation() { updates += 1 }
    func stopUpdatingLocation() { updates -= 1 }
    func requestWhenInUseAuthorization() { permissionPrompts += 1 }
}
@MainActor final class IumrahAccountStore {
    var iumrahID: String? = "one", bearerToken: String? = "token"
    var isAuthenticated = true
}
@MainActor enum IumrahFamilyBatteryReading {
    static var reads = 0
    static func percent() -> Int? { reads += 1; return 77 }
}
@MainActor final class IumrahConnectivityMonitor {
    static let shared = IumrahConnectivityMonitor()
    enum Status { case offline, checking, online }
    var status = Status.online
}
@MainActor final class FamilyAccessStore {
    var sent: [FamilyAccessItem] = []
    var verifiedAt: Date? = .now
    var lastError: FamilyAccessError?
    var locatorIdentity = UUID()
    var pendingRevocations: Set<String> = []
    var pendingLocationStops: Set<String> = []
    var stops: [String] = []
    var starts: [String: String] = [:]
    var samples: [String: FamilySharedPoint] = [:]
    var blocked = false
    var delayedStart: CheckedContinuation<Void, Never>?
    var holdUpload = false
    var delayedUpload: CheckedContinuation<Void, Never>?
    var cancelledUpload = false
    static func makeLocationKey() throws -> String { UUID().uuidString }
    func matchesAccount(token: String?, owner: String?) -> Bool { token == "token" && owner == "one" }
    func startLocation(for item: FamilyAccessItem, requestKey: String, until: Date) async throws -> Date {
        starts[item.id] = requestKey
        if blocked { await withCheckedContinuation { delayedStart = $0 } }
        if let i = sent.firstIndex(where: { $0.id == item.id }) {
            sent[i].locationUntil = (until.timeIntervalSince1970 * 1000).rounded()
        }
        return until
    }
    func sendPosition(_ point: FamilySharedPoint, for item: FamilyAccessItem, requestKey: String?) async throws {
        precondition(starts[item.id] == requestKey)
        if holdUpload { await withCheckedContinuation { delayedUpload = $0 } }
        if Task.isCancelled { cancelledUpload = true; return }
        samples[item.id] = point
    }
    func queueLocationStop(for item: FamilyAccessItem, requestKey: String?, until: Date, owner: String) {
        precondition(owner == "one" && requestKey != nil)
        stops.append(item.id)
    }
}
'''

TEST = r'''
@main @MainActor
private enum PublisherTest {
    static func row(_ key: String, battery: Bool = false) -> FamilyAccessItem {
        let ms = Date().timeIntervalSince1970 * 1_000
        return .init(id: key, state: "active", addressed: false, sender: "Pilgrim", expiresAt: ms + 1_000,
                     match: nil, verificationCode: nil, bookingID: "trip", tripStatus: nil, startDate: nil,
                     endDate: nil, maskedContact: nil, validUntil: ms + 80_000_000,
                     policy: .init(rights: battery ? [.location, .battery] : [.location], duration: .trip),
                     version: 1, suspended: false, canSendLocation: true)
    }
    static func settle(_ test: @MainActor () -> Bool) async {
        for _ in 0..<100 {
            if test() { return }
            try? await Task.sleep(for: .milliseconds(2))
        }
        precondition(test())
    }
    static func main() async {
        let app = UIApplication.shared
        let f = FamilyAccessStore(), a = IumrahAccountStore(), p = FamilyLocationPublisher()
        let first = row("first", battery: true), second = row("second")
        f.sent = [first, second]
        func reconcile() {
            p.reconcile(family: f, token: a.bearerToken, owner: a.iumrahID, active: app.applicationState == .active)
        }
        func consent(_ item: FamilyAccessItem, _ background: Bool) {
            p.start(item, length: .hour, background: background, family: f, account: a)
        }
        func allow() {
            let source = CLLocationManager.latest!
            source.authorizationStatus = .authorizedWhenInUse
            p.locationManagerDidChangeAuthorization(source)
        }
        reconcile()
        precondition(CLLocationManager.count == 0)
        consent(first, true)
        let gps = CLLocationManager.latest!
        precondition(gps.permissionPrompts == 1 && gps.updates == 0 && f.starts.isEmpty)
        allow()
        await settle { gps.updates == 1 }
        consent(second, false)
        await settle { f.starts.count == 2 }
        precondition(CLLocationManager.count == 1 && gps.updates == 1 && gps.allowsBackgroundLocationUpdates)
        precondition(f.starts["first"] != f.starts["second"])
        p.locationManager(gps, didUpdateLocations: [.init(timestamp: .now - 1, horizontalAccuracy: 3)])
        precondition(f.samples.isEmpty)
        p.locationManager(gps, didUpdateLocations: [.init(timestamp: .now + 0.5, horizontalAccuracy: 3)])
        await settle { f.samples.count == 2 }
        precondition(f.samples["first"]?.batteryPercent == 77 && f.samples["second"]?.batteryPercent == nil)
        app.applicationState = .background
        reconcile()
        precondition(gps.updates == 1 && p.isPublishing(first) && !p.isPublishing(second))
        precondition(f.stops == ["second"])
        app.applicationState = .active
        f.sent[0].version = 2
        reconcile()
        precondition(gps.updates == 0 && gps.delegate == nil && f.stops == ["second", "first"])
        reconcile()
        precondition(!p.isPublishing(first) && CLLocationManager.count == 1)

        let third = row("third")
        f.sent = [third]
        consent(third, true)
        allow()
        await settle { CLLocationManager.latest!.updates == 1 }
        let thirdSource = CLLocationManager.latest!
        thirdSource.authorizationStatus = .denied
        p.locationManagerDidChangeAuthorization(thirdSource)
        precondition(thirdSource.updates == 0 && f.stops.last == "third" && p.states["third"] == .ended(.denied))

        let fourth = row("fourth")
        f.sent = [fourth]
        consent(fourth, false)
        allow()
        await settle { CLLocationManager.latest!.updates == 1 }
        a.iumrahID = "two"
        reconcile()
        precondition(CLLocationManager.latest!.updates == 0 && f.stops.last == "fourth" && p.states.isEmpty)
        a.iumrahID = "one"
        reconcile()
        let fifth = row("fifth")
        f.sent = [fifth]
        f.blocked = true
        consent(fifth, true)
        allow()
        await settle { f.delayedStart != nil }
        p.stop(id: fifth.id)
        f.delayedStart?.resume()
        try? await Task.sleep(for: .milliseconds(25))
        precondition(CLLocationManager.latest!.updates == 0 && f.stops.last == "fifth" && !p.isPublishing(fifth))
        f.blocked = false
        let sixth = row("sixth")
        f.sent = [sixth]
        consent(sixth, true)
        allow()
        await settle { CLLocationManager.latest!.updates == 1 }
        f.locatorIdentity = UUID()
        reconcile()
        precondition(CLLocationManager.latest!.updates == 0 && f.stops.last == "sixth")

        let network = IumrahConnectivityMonitor.shared
        let one = row("one", battery: true), two = row("two", battery: true)
        f.sent = [one, two]
        network.status = .offline
        let count = CLLocationManager.count
        consent(one, true)
        precondition(CLLocationManager.count == count && f.starts[one.id] == nil)
        network.status = .online
        consent(one, true)
        allow()
        let live = CLLocationManager.latest!
        await settle { live.updates == 1 }
        consent(two, true)
        await settle { f.sent[1].locationUntil != nil }
        let baseline = IumrahFamilyBatteryReading.reads
        let cached = Date.now
        network.status = .offline
        // Deliver a fix before the lifecycle observes loss of connectivity.
        p.locationManager(live, didUpdateLocations: [.init(timestamp: .now + 0.01, horizontalAccuracy: 2)])
        precondition(live.updates == 0 && !live.allowsBackgroundLocationUpdates && p.isPublishing(one))
        if case .active(_, _, nil, true, false) = p.states[one.id] {} else { preconditionFailure() }
        precondition(f.samples[one.id] == nil && IumrahFamilyBatteryReading.reads == baseline)
        network.status = .checking
        reconcile()
        network.status = .online
        reconcile()
        precondition(live.updates == 0)
        app.applicationState = .background
        f.verifiedAt = .now
        reconcile()
        precondition(live.updates == 0)
        app.applicationState = .active
        reconcile()
        precondition(live.updates == 1 && live.allowsBackgroundLocationUpdates)
        p.locationManager(live, didUpdateLocations: [.init(timestamp: cached, horizontalAccuracy: 2)])
        p.locationManager(live, didUpdateLocations: [.init(timestamp: .now + 0.01, horizontalAccuracy: 5_000)])
        precondition(IumrahFamilyBatteryReading.reads == baseline)
        precondition(live.desiredAccuracy == 100 && live.distanceFilter == 100)
        p.locationManager(live, didUpdateLocations: [.init(timestamp: .now + 0.01, horizontalAccuracy: 4),
                                                    .init(timestamp: .now + 0.02, horizontalAccuracy: -1)])
        await settle { f.samples[one.id] != nil && f.samples[two.id] != nil }
        precondition(IumrahFamilyBatteryReading.reads == baseline + 1)
        precondition(f.samples[one.id]?.batteryPercent == 77 && f.samples[two.id]?.accuracyMeters == 4)
        precondition(live.desiredAccuracy == 10 && live.distanceFilter == 30)
        ProcessInfo.lowPower = true
        reconcile()
        precondition(live.desiredAccuracy == 100 && live.distanceFilter == 100)
        ProcessInfo.lowPower = false
        f.lastError = .unavailable
        reconcile()
        precondition(live.updates == 0)
        f.lastError = nil
        f.verifiedAt = .now
        f.sent[0].locationUntil = nil
        f.sent[1].policy?.rights.remove(.battery)
        reconcile()
        precondition(live.updates == 0 && !p.isPublishing(one) && !p.isPublishing(two))

        let revoked = row("revoked")
        f.sent = [revoked]
        consent(revoked, true)
        allow()
        let revokeGPS = CLLocationManager.latest!
        await settle { revokeGPS.updates == 1 }
        p.locationManager(revokeGPS, didUpdateLocations: [.init(timestamp: .now + 0.01, horizontalAccuracy: 6)])
        // The permission changed after the callback, before the async upload.
        revokeGPS.authorizationStatus = .denied
        await settle { !p.isPublishing(revoked) }
        precondition(revokeGPS.updates == 0 && f.samples[revoked.id] == nil && f.stops.last == revoked.id)
        let reduced = row("reduced")
        f.sent = [reduced]
        consent(reduced, true)
        allow()
        let reduceGPS = CLLocationManager.latest!
        await settle { reduceGPS.updates == 1 }
        f.holdUpload = true
        p.locationManager(reduceGPS, didUpdateLocations: [.init(timestamp: .now + 0.01, horizontalAccuracy: 7)])
        await settle { f.delayedUpload != nil }
        reduceGPS.accuracyAuthorization = .reducedAccuracy
        p.locationManagerDidChangeAuthorization(reduceGPS)
        f.delayedUpload?.resume()
        await settle { f.cancelledUpload }
        precondition(f.samples[reduced.id] == nil && p.isPublishing(reduced) && reduceGPS.desiredAccuracy == 100)
        f.pendingRevocations.insert(reduced.id)
        reconcile()
        precondition(reduceGPS.updates == 0 && !p.isPublishing(reduced))

        // Simulate a silent GPS. Reconciliation must not renew the first-fix burst.
        var sensor = FamilyLocationSource()
        let clock = ContinuousClock.now, silent = CLLocationManager()
        silent.authorizationStatus = .authorizedWhenInUse
        sensor.tune(silent, acquiring: true, delayed: false, clock: clock)
        precondition(silent.updates == 1 && silent.desiredAccuracy == 10 && silent.distanceFilter == -1)
        sensor.tune(silent, acquiring: true, delayed: false, clock: clock + .seconds(19))
        precondition(silent.distanceFilter == -1)
        sensor.tune(silent, acquiring: true, delayed: false, clock: clock + .seconds(20))
        precondition(silent.updates == 1 && silent.desiredAccuracy == 100 && silent.distanceFilter == 100)
        sensor.stop(silent)
        precondition(silent.updates == 0)
        print("PASS observer publisher: consent, shared GPS, one battery read, revocation, scopes, offline recovery and accuracy changes")
    }
}
'''

publisher = '\n'.join((ROOT / 'Sources/Services' / name).read_text()
                      for name in ('FamilyLocationSource.swift', 'FamilyLocationPublisher.swift'))
publisher = '\n'.join(line for line in publisher.splitlines()
                      if not line.startswith('import ') and 'center.addObserver' not in line
                      and 'let center = NotificationCenter.default' not in line)
publisher = publisher.replace('#if os(iOS) && !targetEnvironment(macCatalyst)', '#if true')
publisher = publisher.replace('Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes")', '(["location"] as Any)')
publisher = publisher.replace('Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") != nil', 'true')
publisher = publisher.replace('@objc ', '')
with tempfile.TemporaryDirectory() as tmp:
    source, executable = Path(tmp) / 'Driver.swift', Path(tmp) / 'test'
    source.write_text(DRIVER + '\n' + publisher + '\n' + TEST)
    subprocess.run(['swiftc', '-swift-version', '6', '-warnings-as-errors', '-parse-as-library',
                    *(str(CORE / (name + '.swift')) for name in ['FamilyGrant', 'FamilyAccessModels', 'FamilyLocationPermit']),
                    str(source), '-o', str(executable)], check=True)
    subprocess.run([str(executable)], check=True)

def declaration(text, start):
    first = text.index(start)
    last = text.index('{', first) + 1
    depth = 1
    while depth:
        depth += (text[last] == '{') - (text[last] == '}')
        last += 1
    return text[first:last] + '\n'

# Use the actual language selector and sender copy, excluding SwiftUI dependencies.
shell = ROOT / 'Sources/AppShell'
settings = (shell / 'AppSettingsStore.swift').read_text()
navigation = (shell / 'IumrahAdaptiveAppShell.swift').read_text()
language = 'import Foundation\nenum AppSettingsStore {\n'
language += settings[settings.index('enum Language:'):settings.index('var isRightToLeft:')]
language += declaration(settings, 'var localeIdentifier:') + '}\n}\n'
language += 'enum IumrahNavigationCopy {\n' + declaration(navigation, 'static func text(') + '}\n'
language += '''
@main enum CopyTest {
    static func main() {
        precondition(AppSettingsStore.Language.allCases.count == 8)
        for language in AppSettingsStore.Language.allCases {
            let c = FamilyLocationCopy(language: language)
            let values = [c.title, c.share, c.start, c.stop, c.period, c.background, c.backgroundHint,
                          c.foregroundHint, c.live, c.lastSent, c.locating, c.connecting, c.remote,
                          c.confirmingStop, c.delayed, c.timeout, c.interrupted, c.denied, c.settings,
                          c.refresh, c.refreshAsked, c.checkIn, c.dismiss, c.until(.now), c.time(.now)]
            precondition(values.allSatisfy { !$0.isEmpty })
            precondition(Set(FamilyLocationLength.allCases.map { c.duration($0) }).count == 3)
            precondition(c.stop != c.start)
        }
        print("PASS sender copy, eight languages and three session lengths")
    }
}
'''
with tempfile.TemporaryDirectory() as tmp:
    source, executable = Path(tmp) / 'Languages.swift', Path(tmp) / 'test'
    source.write_text(language)
    swift = ['swiftc', '-warnings-as-errors', '-whole-module-optimization', '-parse-as-library']
    swift += [str(CORE / (name+'.swift')) for name in ['FamilyGrant', 'FamilyAccessModels', 'FamilyLocationPermit']]
    subprocess.run([*swift, '-swift-version', '6', ROOT / 'Tests/FamilyLocationPermitSmoke.swift', '-o', executable], check=True)
    subprocess.run([executable], check=True)
    copyfiles = [shell / (name+'.swift') for name in ['FamilySharingCopy', 'FamilyObserverCopy', 'FamilySenderCopy', 'FamilyLocationCopy']]
    subprocess.run([*swift, '-swift-version', '5', *copyfiles, source, '-o', executable], check=True)
    subprocess.run([executable], check=True)
