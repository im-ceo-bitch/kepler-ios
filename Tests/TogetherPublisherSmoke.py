"""Exercise actual TogetherPublisher logic with the existing in-memory GPS driver.

This is a Swift 6 state-machine test. No real permissions, background mode,
Apple Maps, radio hardware, or live backend are involved.
"""
import ast
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / "Sources/Core"
tests = ast.parse((ROOT / "Tests/FamilyLocationPublisherSmoke.py").read_text())
driver = next(ast.literal_eval(row.value) for row in tests.body
              if isinstance(row, ast.Assign) and getattr(row.targets[0], "id", "") == "DRIVER")
driver = driver.replace("UUID().uuidString", 'String(repeating: "a", count: 64)')
publisher = "\n".join((ROOT / "Sources/Services" / name).read_text()
                      for name in ("FamilyLocationSource.swift", "TogetherPublisher.swift"))
publisher = "\n".join(line for line in publisher.splitlines()
                      if not any(part in line for part in ("import UIKit", "import CoreLocation",
                                                           "let center = NotificationCenter", "center.addObserver")))
publisher = publisher.replace("@objc ", "").replace("#if os(iOS) && !targetEnvironment(macCatalyst)", "#if true")
publisher = publisher.replace('Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") != nil', 'true')
simulation = r"""
enum FamilyLocationPublisher { static let backgroundSupported = true }

@MainActor enum TogetherService {
    struct Credentials { let token: String?; let guest: String? }
    static var room = TogetherRoom(id: "a", bookingID: nil, me: "guest", owner: "host",
        until: (Date.now.timeIntervalSince1970 * 1_000).rounded() + 180_000,
        members: ["guest", "host", "other"].map { TogetherMember(id: $0, name: $0, sound: false) })
    static var commands: [TogetherCommand] = []
    static var refuse = false
    static var holdPosition = false
    static var delayed: CheckedContinuation<Void, Never>?
    static var cancelled = false
    static func send(_ command: TogetherCommand, credentials: Credentials) async throws -> TogetherResponse {
        commands.append(command)
        if refuse { throw FamilyAccessError.invalid }
        if command.op == "start" {
            precondition(command.targets == ["host"] && command.until! <= room.until)
            room.members[0].until = command.until
        } else if command.op == "position" && holdPosition {
            await withCheckedContinuation { delayed = $0 }
            cancelled = Task.isCancelled
        }
        return TogetherResponse(ok: true, claimed: nil, rooms: nil, room: room, code: nil,
                                expiresAt: nil, host: nil, peer: nil)
    }
}

@main @MainActor enum Smoke {
    static let room = TogetherService.room
    static func make(_ targets: [String] = ["host"], battery: Bool = false,
                     background: Bool = false) -> TogetherPublisher? {
        TogetherPublisher(room: room, auth: .init(token: nil, guest: "guest"), hours: 1, targets: targets,
                          battery: battery, background: background)
    }
    static func wait(_ test: @MainActor () -> Bool) async {
        for _ in 0..<100 {
            if test() { return }
            try? await Task.sleep(for: .milliseconds(2))
        }
        precondition(test())
    }
    static func main() async {
        precondition(make([]) == nil && make(["host", "host"]) == nil)
        precondition(make(["guest"]) == nil && make(["stranger"]) == nil)
        let denied = make()!
        precondition(CLLocationManager.count == 0)
        var error: FamilyAccessError?
        denied.begin { error = $0 }
        let first = CLLocationManager.latest!
        precondition(first.permissionPrompts == 1 && first.updates == 0 && denied.stopCommand == nil)
        first.authorizationStatus = .denied
        denied.locationManagerDidChangeAuthorization(first)
        precondition(error?.code == "LOCATION_DENIED" && TogetherService.commands.isEmpty)
        TogetherService.refuse = true
        let rejected = make()!
        rejected.begin { error = $0 }
        let blocked = CLLocationManager.latest!
        blocked.authorizationStatus = .authorizedWhenInUse
        rejected.locationManagerDidChangeAuthorization(blocked)
        await wait { error == .invalid }
        precondition(blocked.delegate == nil && blocked.updates <= 0 && rejected.stopCommand != nil)
        TogetherService.refuse = false
        for battery in [false, true] {
            TogetherService.commands = []
            let channel = make(battery: battery, background: battery)!
            channel.begin { _ in preconditionFailure("unexpected end") }
            let gps = CLLocationManager.latest!
            gps.authorizationStatus = .authorizedWhenInUse
            channel.locationManagerDidChangeAuthorization(gps)
            precondition(gps.updates == 0)
            await wait { gps.updates == 1 }
            precondition(channel.valid(in: TogetherService.room))
            precondition(gps.allowsBackgroundLocationUpdates == battery && gps.showsBackgroundLocationIndicator == battery)
            precondition(TogetherService.commands.count == 1)
            func measure(_ date: Date) {
                channel.locationManager(gps, didUpdateLocations: [.init(timestamp: date, horizontalAccuracy: 6)])
            }
            measure(Date.now.addingTimeInterval(-2))
            precondition(TogetherService.commands.count == 1)
            try? await Task.sleep(for: .milliseconds(8))
            measure(.now)
            await wait { TogetherService.commands.count == 2 }
            precondition(TogetherService.commands[1].op == "position")
            precondition(TogetherService.commands[1].batteryPercent == (battery ? 77 : nil))
            measure(.now)
            try? await Task.sleep(for: .milliseconds(10))
            precondition(TogetherService.commands.count == 2)
            var changed = TogetherService.room
            changed.members[0].until = nil
            precondition(!channel.valid(in: changed))
            changed.members[0].until = TogetherService.room.members[0].until! - 1
            precondition(!channel.valid(in: changed))
            changed = TogetherService.room
            changed.members.append(.init(id: "new", name: "new", sound: false))
            precondition(channel.valid(in: changed) && channel.targets == ["host"])
            changed.members.removeAll { $0.id == "host" }
            precondition(!channel.valid(in: changed))
            precondition(channel.stopCommand?.requestKey == TogetherService.commands.first?.requestKey)
            channel.end()
            precondition(!channel.valid(in: room) && gps.updates == 0 && !gps.allowsBackgroundLocationUpdates)
        }
        let network = IumrahConnectivityMonitor.shared
        network.status = .offline
        let offline = make()!
        let count = CLLocationManager.count
        offline.begin { error = $0 }
        precondition(error == .offline && CLLocationManager.count == count)
        network.status = .online
        TogetherService.commands = []
        let stream = make(battery: true, background: true)!
        var accepted: TogetherRoom?
        var verified = false
        stream.canResume = { verified }
        stream.onConfirmed = { accepted = $0 }
        stream.begin { _ in preconditionFailure("unexpected stop") }
        let live = CLLocationManager.latest!
        live.authorizationStatus = .authorizedWhenInUse
        stream.locationManagerDidChangeAuthorization(live)
        await wait { accepted != nil && live.updates == 1 }
        precondition(stream.valid(in: accepted!) && live.desiredAccuracy == 10)
        let readings = IumrahFamilyBatteryReading.reads
        let cached = Date.now
        stream.accessInterrupted()
        precondition(live.updates == 0 && !live.allowsBackgroundLocationUpdates)
        network.status = .offline
        stream.reconcile()
        stream.locationManager(live, didUpdateLocations: [.init(timestamp: .now + 0.01, horizontalAccuracy: 2)])
        network.status = .online
        stream.reconcile()
        precondition(live.updates == 0 && IumrahFamilyBatteryReading.reads == readings)
        verified = true
        stream.reconcile()
        precondition(live.updates == 1 && live.allowsBackgroundLocationUpdates)
        stream.locationManager(live, didUpdateLocations: [.init(timestamp: cached, horizontalAccuracy: 4)])
        stream.locationManager(live, didFailWithError: CLError(code: .locationUnknown))
        stream.locationManager(live, didUpdateLocations: [.init(timestamp: .now + 0.01, horizontalAccuracy: 90_000)])
        precondition(IumrahFamilyBatteryReading.reads == readings && TogetherService.commands.count == 1)
        precondition(live.desiredAccuracy == 100 && live.distanceFilter == 100)
        let previousPrecision = Date.now
        live.accuracyAuthorization = .reducedAccuracy
        stream.locationManagerDidChangeAuthorization(live)
        stream.locationManager(live, didUpdateLocations: [.init(timestamp: previousPrecision, horizontalAccuracy: 5)])
        precondition(IumrahFamilyBatteryReading.reads == readings)
        TogetherService.holdPosition = true
        stream.locationManager(live, didUpdateLocations: [.init(timestamp: .now + 0.01, horizontalAccuracy: 2_000),
                                                          .init(timestamp: .now + 0.02, horizontalAccuracy: -1)])
        await wait { TogetherService.delayed != nil }
        precondition(TogetherService.commands.last?.accuracyMeters == 2_000)
        precondition(IumrahFamilyBatteryReading.reads == readings + 1)
        network.status = .offline
        stream.reconcile()
        precondition(live.updates == 0)
        TogetherService.delayed?.resume()
        await wait { TogetherService.cancelled }
        network.status = .online
        UIApplication.shared.applicationState = .background
        stream.reconcile()
        precondition(live.updates == 0)
        UIApplication.shared.applicationState = .active
        stream.reconcile()
        // Do not restart GPS before the 90-second approximate-location cooldown.
        precondition(live.updates == 0 && TogetherService.commands.count == 2)
        stream.end()
        stream.end()
        stream.reconcile()
        precondition(live.updates == 0 && live.delegate == nil)

        for revokePermission in [false, true] {
            TogetherService.commands = []
            TogetherService.holdPosition = false
            let channel = make()!
            var scope = true, ended = false
            channel.validScope = { scope }
            channel.begin { _ in ended = true }
            let gps = CLLocationManager.latest!
            gps.authorizationStatus = .authorizedAlways
            channel.locationManagerDidChangeAuthorization(gps)
            await wait { gps.updates == 1 }
            channel.locationManager(gps, didUpdateLocations: [.init(timestamp: .now + 0.01, horizontalAccuracy: 1)])
            if revokePermission { gps.authorizationStatus = .denied }
            else { scope = false }
            await wait { ended }
            precondition(gps.updates == 0 && gps.delegate == nil && TogetherService.commands.count == 1)
        }
        print("PASS TogetherPublisher consent, remote stop, audience, outages, weak GPS, precision, cancellation, scope and shutdown")
    }
}
"""
with tempfile.TemporaryDirectory() as tmp:
    path, exe = Path(tmp) / "Test.swift", Path(tmp) / "test"
    path.write_text(driver + "\n" + publisher + "\n" + simulation)
    names = ["FamilyGrant", "FamilyAccessModels", "FamilyLocationPermit", "IumrahFamilyPolicy", "TogetherModels"]
    subprocess.run(["swiftc", "-swift-version", "6", "-warnings-as-errors", "-parse-as-library",
                    *(str(CORE / (name + ".swift")) for name in names), path, "-o", exe], check=True)
    subprocess.run([exe], check=True)
