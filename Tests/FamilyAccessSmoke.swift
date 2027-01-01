import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if !canImport(Combine)
// The Linux harness exercises the production actor, including async races.
// Apple builds use actual Combine publishers.
protocol ObservableObject: AnyObject {}
@propertyWrapper struct Published<Value> {
    var wrappedValue: Value
}
#endif

private final class Storage: FamilyAccessStorage {
    var marker: String?
    var persisted: Data?
    var locked = false

    func readMarker() throws -> String? { marker }
    func installMarker(_ value: String) throws { marker = value }
    func readCredential() throws -> Data? {
        if locked { throw FamilyAccessError.unavailable }
        return persisted
    }
    func writeCredential(_ data: Data?) throws { persisted = data }
}

private func item(_ state: String, id: String = "link", addressed: Bool = false,
                  expires: TimeInterval = 600) -> FamilyAccessItem {
    // Deliberate extra fields exercise the client-side privacy projection.
    FamilyAccessItem(id: id, state: state, addressed: addressed, sender: "Sam",
        expiresAt: Date().addingTimeInterval(expires).timeIntervalSince1970 * 1000,
        match: addressed ? "verified" : nil, verificationCode: "000021",
        bookingID: "trip", tripStatus: "PAID", startDate: "2027-04-04", endDate: "2027-04-09",
        maskedContact: "x***@example.com")
}

private actor Mock: FamilyAccessTransport {
    struct Call: Sendable {
        let command: FamilyAccessRequest
        let token: String?
        let session: String?
    }
    var calls: [Call] = []
    var list = FamilyAccessResponse(ok: true, sent: [], received: [])
    // Every export test has its own transport, shelf and installation.
    var templateResult = FamilyAccessResponse(ok: true)
    var blockExport = false
    var exportWaiter: CheckedContinuation<Void, Never>?

    func respond(with template: FamilyPackageTemplate, canRepeat: Bool?, blocked: Bool = false) {
        templateResult = .init(ok: true, template: template, canRepeat: canRepeat)
        blockExport = blocked
    }

    func waitForExport() async throws {
        for _ in 0..<2000 {
            if exportWaiter != nil { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        preconditionFailure("Expected a template request")
    }

    func releaseExport() {
        exportWaiter?.resume()
        exportWaiter = nil
    }

    var locatorTrack: [FamilySharedPoint] = []
    func track(_ points: [FamilySharedPoint], blocked: Bool) {
        locatorTrack = points
        blockExport = blocked
    }

    var issueOffline = false
    var revokeOffline = false
    func failRevoke(_ fails: Bool) { revokeOffline = fails }
    var listOffline = false
    var invalidGuest = false
    var upgradeOffline = false
    var blockList = false
    var listWaiter: CheckedContinuation<Void, Never>?
    var acceptWaiter: CheckedContinuation<Void, Never>?
    var blockAccept = false

    func configure(sent: [FamilyAccessItem] = [], received: [FamilyAccessItem] = [],
                   listOffline: Bool = false, upgradeOffline: Bool = false, issueOffline: Bool = false,
                   blockList: Bool = false, blockAccept: Bool = false, invalidGuest: Bool = false) {
        list = FamilyAccessResponse(ok: true, sent: sent, received: received)
        self.listOffline = listOffline
        self.upgradeOffline = upgradeOffline
        self.issueOffline = issueOffline
        self.blockList = blockList
        self.blockAccept = blockAccept
        self.invalidGuest = invalidGuest
    }

    func waitForList() async {
        while listWaiter == nil { await Task.yield() }
    }

    func releaseList() {
        listWaiter?.resume()
        listWaiter = nil
    }

    func waitForAccept() async {
        while acceptWaiter == nil { await Task.yield() }
    }

    func releaseAccept() {
        acceptWaiter?.resume()
        acceptWaiter = nil
    }

    func send(_ command: FamilyAccessRequest, token: String?, session: String?) async throws -> FamilyAccessResponse {
        calls.append(.init(command: command, token: token, session: session))
        switch command.action {
        case .template:
            precondition((token == nil) != (session == nil))
            precondition(command.id != nil && command.revision != nil)
            let body = try JSONEncoder().encode(command)
            let sentKeys = try JSONSerialization.jsonObject(with: body) as! [String:Any]
            precondition(Set(sentKeys.keys) == ["action", "id", "revision", "purpose"])
            let result = templateResult
            if blockExport {
                blockExport = false
                await withCheckedContinuation { exportWaiter = $0 }
            }
            return result
        case .preview:
            return .init(ok: true, item: item("issued", addressed: true))
        case .accept:
            precondition(command.adult == true)
            if blockAccept {
                blockAccept = false
                await withCheckedContinuation { acceptWaiter = $0 }
            }
            return .init(ok: true, item: item(token == nil ? "pending" : "active"))
        case .upgrade:
            precondition(token != nil && session != nil)
            if upgradeOffline { throw FamilyAccessError.offline }
        case .issue:
            precondition(command.adult == true && token != nil && session == nil)
            if issueOffline { throw FamilyAccessError.offline }
            return .init(ok: true, item: item("issued", id: "new", addressed: command.contact != nil), code: command.requestKey)
        case .history:
            if blockExport { await withCheckedContinuation { exportWaiter = $0 } }
            return .init(ok: true, history: locatorTrack)
        case .revoke, .stopLocation:
            if revokeOffline { throw FamilyAccessError.offline }
        case .confirm:
            return .init(ok: true, item: item("active", id: command.id!))
        case .list:
            let current = list
            if blockList {
                blockList = false
                await withCheckedContinuation { listWaiter = $0 }
            }
            if invalidGuest && session != nil { throw FamilyAccessError(code: "SESSION_INVALID") }
            if listOffline { throw URLError(.notConnectedToInternet) }
            return current
        default: break
        }
        return .init(ok: true)
    }
}

@main
private enum FamilyAccessSmoke {
    private static let code = String(repeating: "a5", count: 32)
    private static let invitation = FamilyInvitation.parse(code)!

    @MainActor static func main() async throws {
        try wire()
        try permissionMatrix()
        try await revokeOutbox()
        try await locatorTests()
        try vaultLifetime()
        try await observer()
        try await sender()
        try await staleResponses()
        try await homeFreshness()
        try await exportRights()
        try await exportRaces()
        try await guestPackages()
        try await acceptRace()
        try await interruptedLogin()
        try await retryUpgradeAndExpire()
        print("PASS FamilyAccess transport, privacy, expiry, installation, upgrade, retries, sender and scope races")
    }

    private static func wire() throws {
        let request = try FamilyAccessService.request(.init(action: .accept, code: code, adult: true),
                                                      token: nil, session: code)
        precondition(request.httpMethod == "POST" && request.url?.path == "/api/package/family/invitations")
        precondition(request.url?.query == nil && request.url.map(AppConfig.isAllowedAPIOrigin) == true)
        precondition(request.value(forHTTPHeaderField: "Authorization") == nil)
        precondition(request.value(forHTTPHeaderField: "X-Family-Session") == code)
        precondition(request.value(forHTTPHeaderField: "Cache-Control") == "no-store")
        precondition(!request.httpShouldHandleCookies)
        let upgrade = try FamilyAccessService.request(.init(action: .upgrade), token: "bearer", session: code)
        precondition(upgrade.value(forHTTPHeaderField: "Authorization") == "Bearer bearer")
        precondition(upgrade.value(forHTTPHeaderField: "X-Family-Session") == code)
        let payload = try JSONDecoder().decode([String: String].self, from: upgrade.httpBody!)
        precondition(payload == ["action": "upgrade"])
        for status in [400, 403, 409, 500, 503] {
            let data = Data(#"{"ok":false,"error":"WRONG_RECIPIENT"}"#.utf8)
            do {
                _ = try FamilyAccessService.decode(data, status: status)
                preconditionFailure("unexpected success")
            } catch let error as FamilyAccessError { precondition(error.code == "WRONG_RECIPIENT") }
        }
        let extra = try item("active", addressed: true).projected(for: .preview)
        precondition(extra.match == "verified" && extra.maskedContact == nil && extra.bookingID == nil &&
                     extra.verificationCode == nil && extra.tripStatus == nil && extra.startDate == nil && extra.endDate == nil)
        let invalid = try? FamilyAccessService.request(.init(action: .list), token: "token", session: code)
        precondition(invalid == nil)
    }

    private static func permissionMatrix() throws {
        var rights = FamilyGrant.standard
        precondition(rights.rights == [.status, .route] && rights.duration == .trip)
        rights.set(.battery, enabled: true)
        precondition(!rights.allows(.battery))
        rights.set(.location, enabled: true)
        for key in FamilyRight.locationChildren { rights.set(key, enabled: true) }
        rights.locationPaused = true
        precondition(!rights.allows(.location) && !rights.allows(.history))
        rights.set(.location, enabled: false)
        precondition(rights == .standard)
        precondition(!FamilyGrant(rights: [], duration: .day).isValid)
        precondition(!FamilyGrant(rights: [.history], duration: .week).isValid)
        var source = item("active")
        source.version = 3
        source.suspended = false
        source.label = "Private"
        source.canSendLocation = true
        let now = Date.now.timeIntervalSince1970 * 1000
        let point = FamilySharedPoint(latitude: 21.41, longitude: 39.8, accuracyMeters: 42,
                                      measuredAt: now, batteryPercent: 74)
        let data = FamilySharedDetails(route: ["TAS", "JED"],
            flights: [.init(direction: "outbound", number: "HY333", origin: "TAS", departureAt: "2099-01-01")],
            hotels: [.init(city: "makkah", name: "Hotel", nights: 6)], guide: true,
            totalCents: 24000, breakdown: [.init(code: "hotels", amountCents: 12000)],
            events: [.init(kind: "departure", at: "2099-01-01", phase: "next")], location: point)
        source.details = data
        source.policy = FamilyGrant(rights: [.flights], duration: .trip)
        let a = try source.projected(for: .recipient)
        precondition(a.details?.flights?.first?.number == "HY333" && a.details?.flights?.first?.origin == nil)
        precondition(a.tripStatus == nil && a.startDate == nil && a.label == nil && a.bookingID == nil)
        precondition(a.details?.hotels == nil && a.details?.location == nil && a.details?.route == nil)
        precondition(a.details?.totalCents == nil && a.details?.breakdown == nil && a.details?.events == nil)
        let preview = try source.projected(for: .preview)
        precondition(preview.details == nil && preview.label == nil && preview.maskedContact == nil)
        source.policy = FamilyGrant(rights: [.hotels, .location], duration: .week)
        let b = try source.projected(for: .recipient)
        precondition(b.details?.location?.latitude == point.latitude && b.details?.location?.batteryPercent == nil)
        precondition(b.details?.hotels?.first?.name == "Hotel" && b.details?.hotels?.first?.nights == nil)
        precondition(b.details?.flights == nil && b.canSendLocation == nil)
        source.policy?.locationPaused = true
        let c = try source.projected(for: .recipient)
        precondition(c.details?.location == nil && c.details?.hotels != nil)
        source.suspended = true
        let d = try source.projected(for: .recipient)
        precondition(d.details == nil && d.paused && d.label == nil)
        source.suspended = false
        source.policy = FamilyGrant(rights: [.signals, .checkIn], duration: .day)
        let e = try source.projected(for: .recipient)
        precondition(e.details == nil && e.tripStatus == nil && e.startDate == nil)
        precondition(!point.usable(at: Date.now.addingTimeInterval(86401)))
        source.validUntil = now - 1
        precondition(source.deadline! < Date())
        let invalid = try? FamilyAccessService.request(.init(action: .position, id: "guest"), token: nil, session: code)
        precondition(invalid == nil)
        print("PASS: typed grants, preview, deadlines, two disjoint viewers, pause, location and cost redaction")
    }

    @MainActor private static func locatorTests() async throws {
        let now = Date()
        let tick = now.timeIntervalSince1970 * 1000
        var row = item("active", id: "scope")
        row.version = 4
        row.suspended = false
        row.canSendLocation = true
        row.validUntil = tick + 3_600_000
        row.policy = .init(rights: [.location, .history, .call, .refreshLocation, .checkIn], duration: .day)
        row.requests = [.init(kind: "refresh", at: tick), .init(kind: "checkIn", at: tick - 1_800_001),
                        .init(kind: "stop", at: tick), .init(kind: "refresh", at: tick + 500_000)]
        let point = FamilySharedPoint(latitude: 21.4, longitude: 39.8, accuracyMeters: 10,
                                      measuredAt: tick, batteryPercent: 77)
        row.details = .init(location: point, phone: "+998901234567")
        row.locationUntil = tick + 1_200_000
        let visible = try row.projected(for: .recipient, now: now)
        precondition(visible.details?.phone == "+998901234567" && visible.requests == nil)
        let sent = try row.projected(for: .sender, now: now)
        precondition(sent.requests?.count == 1 && sent.details == nil)
        let server = Mock()
        let storage = Storage()
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        let queue = FamilyStopQueue(url: temp)
        let vault = FamilyAccessVault(storage: storage)
        await server.configure(sent: [row], received: [row])
        let store = FamilyAccessStore(service: server, vault: vault, stops: queue)
        await store.setAccount(token: "session-A", owner: "first")
        let key = try FamilyAccessStore.makeLocationKey()
        await server.failRevoke(true)
        do {
            try await store.stopLocation(for: sent, requestKey: key, until: now.addingTimeInterval(1200))
            preconditionFailure("Offline stop must be pending")
        } catch let e as FamilyAccessError { precondition(e == .offline) }
        precondition(store.pendingLocationStops == ["scope"])
        do {
            try await store.sendPosition(point, for: sent, requestKey: key)
            preconditionFailure("Point after local stop")
        } catch let e as FamilyAccessError { precondition(e.code == "ACCESS_DENIED") }
        let bytes = try String(contentsOf: temp, encoding: .utf8)
        for hidden in ["latitude", "batteryPercent", "session-A", "Sam", "contact", "phone", "bookingID"] {
            precondition(!bytes.contains(hidden))
        }
        await store.setAccount(token: nil, owner: nil)
        await server.failRevoke(false)
        let relaunch = FamilyAccessStore(service: server, vault: vault, stops: FamilyStopQueue(url: temp))
        await relaunch.setAccount(token: "session-B", owner: "second")
        precondition(relaunch.pendingLocationStops.isEmpty)
        await relaunch.setAccount(token: "session-A2", owner: "first")
        for _ in 0..<100 where !relaunch.pendingLocationStops.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(relaunch.pendingLocationStops.isEmpty && queue.pending(for: "first").isEmpty)
        let attempts = await server.calls.filter { $0.command.action == .stopLocation }
        precondition(attempts.map(\.token) == ["session-A", "session-A2"])
        precondition(attempts.allSatisfy { $0.command.requestKey == key && $0.command.revision == 4 })
        let past = FamilySharedPoint(latitude: 22, longitude: 38, accuracyMeters: 1,
                                     measuredAt: tick - 86_500_000)
        await server.track([point, past, point], blocked: false)
        let track = try await relaunch.history(for: visible)
        precondition(track.count == 1 && track.first?.batteryPercent == nil)
        await server.track([point], blocked: true)
        let late = Task { @MainActor in try await relaunch.history(for: visible) }
        try await server.waitForExport()
        relaunch.clearPrivateProjection()
        await relaunch.refresh()
        await server.releaseExport()
        do {
            _ = try await late.value
            preconditionFailure("Stale history delivered after backgrounding")
        } catch let failure as FamilyAccessError { precondition(failure.code == "ACCESS_CHANGED") }
        row.locationUntil = Date.now.timeIntervalSince1970 * 1000 + 180
        await server.configure(sent: [row], received: [row])
        await relaunch.refresh()
        precondition(relaunch.received.first?.details?.location != nil)
        try await Task.sleep(for: .milliseconds(390))
        precondition(relaunch.received.first?.details?.location == nil && relaunch.sent.first?.locationUntil == nil)
        precondition(relaunch.received.first?.details?.phone != nil)
        print("PASS locator: late history, deadline before next poll, sender-only requests, offline stop on disk and account isolation")
    }

    @MainActor private static func revokeOutbox() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let service = Mock()
        await service.failRevoke(true)
        let store = FamilyAccessStore(service: service, vault: FamilyAccessVault(storage: Storage()),
                                      revocations: FamilyRevocationQueue(url: url))
        await store.setAccount(token: "first", owner: "alice")
        do { try await store.revoke(id: "invitation"); preconditionFailure("offline") }
        catch let error as FamilyAccessError { precondition(error == .offline) }
        precondition(store.pendingRevocations == ["invitation"])
        await store.setAccount(token: "second", owner: "bob")
        precondition(store.pendingRevocations.isEmpty)
        let restored = FamilyRevocationQueue(url: url)
        let before = try restored.pending(for: "alice")
        precondition(before == ["invitation"])
        await service.failRevoke(false)
        let client = FamilyAccessStore(service: service, vault: FamilyAccessVault(storage: Storage()), revocations: restored)
        await client.setAccount(token: "new-first", owner: "alice")
        for _ in 0..<50 {
            if client.pendingRevocations.isEmpty { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let after = try restored.pending(for: "alice")
        let attempts = await service.calls.filter { $0.command.action == .revoke }
        precondition(attempts.map(\.token) == ["first","new-first"])
        precondition(client.pendingRevocations.isEmpty && after.isEmpty)
        print("PASS: offline revocation persisted, no cross-account retry, safe resume after relaunch")
    }

    @MainActor private static func vaultLifetime() throws {
        let disk = Storage()
        let first = FamilyAccessVault(storage: disk)
        let original = try first.forAcceptance()
        precondition(IumrahFamilyPolicy.invite(original) && original != disk.marker)
        let restored = FamilyAccessVault(storage: disk)
        let same = try restored.existing()
        precondition(same == original)
        disk.locked = true
        let blocked = try? restored.forAcceptance()
        precondition(blocked == nil && disk.persisted != nil)
        disk.locked = false
        let saved = disk.persisted
        disk.marker = nil
        let afterUninstall = try restored.existing()
        precondition(afterUninstall == nil && disk.persisted == nil)
        let fresh = try restored.forAcceptance()
        precondition(fresh != original)
        disk.persisted = saved
        let mismatch = try restored.existing()
        precondition(mismatch == nil && disk.persisted == nil)
    }

    @MainActor private static func observer() async throws {
        let storage = Storage()
        let vault = FamilyAccessVault(storage: storage)
        let server = Mock()
        let store = FamilyAccessStore(service: server, vault: vault)
        await store.setAccount(token: nil, owner: nil)
        _ = try await store.preview(invitation)
        try await store.decline(invitation)
        let unauthenticated = await server.calls
        precondition(unauthenticated.allSatisfy { $0.session == nil && $0.token == nil })
        precondition(storage.marker == nil && storage.persisted == nil)
        await server.configure(listOffline: true)
        let pending = try await store.accept(invitation)
        let savedKey = try vault.existing()
        precondition(savedKey != nil && savedKey != code)
        precondition(pending.verificationCode == "000021" && pending.tripStatus == nil && pending.startDate == nil)
        precondition(pending.maskedContact == nil && pending.bookingID == nil)
        await store.refresh()
        precondition(store.received == [pending] && store.lastError == .offline)
        _ = try await store.accept(invitation)
        let repeats = await server.calls.filter { $0.command.action == .accept }
        precondition(repeats.count == 2 && repeats.allSatisfy { $0.session == savedKey })
        await server.configure(sent: [item("issued")], received: [
            item("active", expires: -60), item("pending", id: "late", expires: -1),
            item("revoked", id: "revoked"), item("declined", id: "declined")
        ])
        await store.refresh()
        precondition(store.sent.isEmpty && store.received.count == 1)
        let active = store.received[0]
        precondition(active.state == "active" && active.tripStatus == "PAID" && active.verificationCode == nil)
        await server.configure(upgradeOffline: true)
        await store.setAccount(token: "token-a", owner: "owner-a")
        precondition(store.received.isEmpty && store.lastError == .offline)
        await store.setAccount(token: nil, owner: nil)
        precondition(store.received.isEmpty && store.sent.isEmpty)
        await store.setAccount(token: "token-b", owner: "owner-b")
        let unrelated = await server.calls.filter { $0.token == "token-b" }
        precondition(!unrelated.isEmpty && unrelated.allSatisfy { $0.session == nil })
        await server.configure(received: [item("active")])
        let relaunched = FamilyAccessStore(service: server, vault: vault)
        await relaunched.setAccount(token: "token-a-renewed", owner: "owner-a")
        let retries = await server.calls.filter { $0.command.action == .upgrade }
        precondition(retries.count == 2 && retries.allSatisfy { $0.session == savedKey })
        precondition(storage.persisted == nil && relaunched.received.count == 1)
        await server.configure(listOffline: true)
        try await relaunched.leave(id: "link")
        await relaunched.refresh()
        precondition(relaunched.received.isEmpty)
        await relaunched.setAccount(token: nil, owner: nil)
        await server.configure(invalidGuest: true)
        _ = try await relaunched.accept(invitation)
        await relaunched.refresh()
        precondition(relaunched.received.isEmpty && storage.persisted == nil)
    }

    @MainActor private static func sender() async throws {
        let server = Mock()
        let disk = Storage()
        let store = FamilyAccessStore(service: server, vault: FamilyAccessVault(storage: disk))
        await server.configure(sent: [item("pending", id: "old"), item("issued", id: "late", expires: -5)])
        await store.setAccount(token: "sender", owner: "owner")
        precondition(store.sent.last?.state == "expired" && store.sent.last?.verificationCode == nil)
        await server.configure(listOffline: true, issueOffline: true)
        do {
            _ = try await store.issue(bookingID: "trip", contact: "test@example.com", replacing: "old")
            preconditionFailure()
        } catch let error as FamilyAccessError { precondition(error == .offline) }
        await server.configure(listOffline: true)
        let issued = try await store.issue(bookingID: "trip", contact: "test@example.com", replacing: "old")
        await store.refresh()
        let attempts = await server.calls.filter { $0.command.action == .issue }
        precondition(attempts.count == 2 && attempts.allSatisfy { $0.command.requestKey == issued.code })
        precondition(store.sent.first?.maskedContact == "x***@example.com")
        precondition(store.sent.contains { $0.id == "old" && $0.state == "revoked" && $0.verificationCode == nil })
        try await store.confirm(id: "new", code: "000021")
        await store.refresh()
        precondition(store.sent.first?.state == "active" && store.sent.first?.verificationCode == nil)
        try await store.revoke(id: "new")
        await store.refresh()
        precondition(store.sent.first?.state == "revoked" && store.sent.first?.tripStatus == nil)
        precondition(disk.marker == nil && disk.persisted == nil)
    }

    @MainActor private static func staleResponses() async throws {
        let server = Mock()
        let store = FamilyAccessStore(service: server, vault: FamilyAccessVault(storage: Storage()))
        await server.configure(received: [item("active", id: "a")], blockList: true)
        let old = Task { await store.setAccount(token: "a", owner: "a") }
        await server.waitForList()
        let shared = Task { await store.refresh() }
        await Task.yield()
        await server.configure(received: [item("active", id: "b")])
        await store.setAccount(token: "b", owner: "b")
        await server.releaseList()
        await old.value
        await shared.value
        let reads = await server.calls.filter { $0.command.action == .list && $0.token == "a" }
        precondition(reads.count == 1 && store.received.map(\.id) == ["b"] && !store.isLoading)
    }

    @MainActor private static func homeFreshness() async throws {
        let server = Mock()
        let store = FamilyAccessStore(service: server, vault: FamilyAccessVault(storage: Storage()))
        await server.configure(received: [item("active")])
        await store.setAccount(token: "a", owner: "a")
        precondition(store.verifiedAt != nil && store.received.count == 1)
        for _ in 0..<10 { await store.refreshIfStale(after: 20) }
        let initial = await server.calls.filter { $0.command.action == .list }
        precondition(initial.count == 1)
        store.clearPrivateProjection()
        precondition(store.verifiedAt == nil && store.received.isEmpty)
        await server.configure(received: [])
        await store.refreshIfStale(after: 20)
        let afterClear = await server.calls.filter { $0.command.action == .list }
        precondition(afterClear.count == 2 && store.verifiedAt != nil && store.received.isEmpty)

        var grant = item("active")
        grant.policy = FamilyGrant(rights: [.signals], duration: .day)
        grant.version = 4
        grant.suspended = false
        grant.canSendSignal = true
        grant.groupKey = String(repeating: "a", count: 32)
        let viewer = try grant.projected(for: .recipient)
        let issuer = try grant.projected(for: .sender)
        precondition(issuer.canSendSignal == true && viewer.canSendSignal == nil && viewer.groupKey == nil)
        grant.suspended = true
        let held = try grant.projected(for: .sender)
        precondition(held.canSendSignal == nil)
        print("PASS shared freshness, background reset, revocation and signal capabilities")
    }

    private static func packageGrant(_ rights: Set<FamilyRight>, version: Int = 5, paused: Bool = false) -> FamilyAccessItem {
        var grant = item("active", id: code)
        grant.policy = .init(rights: rights, duration: .trip)
        grant.version = version
        grant.suspended = paused
        grant.validUntil = Date().addingTimeInterval(120).timeIntervalSince1970 * 1000
        return grant
    }

    @MainActor private static func exportRights() async throws {
        let server = Mock()
        let shelf = FamilyPackageShelf()
        let store = FamilyAccessStore(service: server, vault: FamilyAccessVault(storage: Storage()), shelf: shelf)
        let saveOnly: Set<FamilyRight> = [.hotels, .saveTemplate]
        let hotel = FamilyPackageTemplate.Hotel(city: "makkah", name: "Example Inn")
        let package = FamilyPackageTemplate(hotels: [hotel])
        await server.configure(received: [packageGrant(saveOnly)])
        await server.respond(with: package, canRepeat: false)
        await store.setAccount(token: "a", owner: "owner-a")
        let save = store.received[0]
        let cannotRepeat = try? await store.prepareRepeat(from: save)
        var forged = save
        forged.policy?.set(.repeatTrip, enabled: true)
        let forgedRepeat = try? await store.prepareRepeat(from: forged)
        let before = await server.calls.filter { $0.command.action == .template }
        precondition(cannotRepeat == nil && forgedRepeat == nil && before.isEmpty)
        let first = try await store.savePackage(from: save)
        let second = try await store.savePackage(from: save)
        precondition(first == second && !first.canRepeat && first.template == package && store.savedPackages == [first])

        // Partial hotel permission does not authorize a route, duration, flight,
        // service or an implicit right to repeat a saved package.
        let attacks = [
            FamilyPackageTemplate(route: ["TAS", "MED", "JED"], nights: 7),
            FamilyPackageTemplate(hotels: [.init(city: "makkah", name: "Example Inn", nights: 3)]),
            FamilyPackageTemplate(flights: [.init(direction: "outbound", number: "HY333")]),
            FamilyPackageTemplate(guide: true),
            FamilyPackageTemplate(extras: ["visa"]),
            FamilyPackageTemplate(transfers: ["vip"]),
            FamilyPackageTemplate(hotels: [.init(city: "makkah", name: "IUM-2099-SECRET")]),
            FamilyPackageTemplate()
        ]
        for attack in attacks {
            await server.respond(with: attack, canRepeat: false)
            let rejected = try? await store.savePackage(from: save)
            precondition(rejected == nil && store.savedPackages == [first])
        }
        for ability in [true, nil] as [Bool?] {
            await server.respond(with: package, canRepeat: ability)
            let rejected = try? await store.savePackage(from: save)
            precondition(rejected == nil && store.savedPackages == [first])
        }
        let contaminated = Data(#"{"ok":true,"canRepeat":false,"template":{"hotels":[{"city":"makkah","name":"Example Inn","passport":"secret"}],"totalCents":9000,"bookingID":"secret","coordinates":"secret","passengers":["secret"],"startDate":"2099-09-01"}}"#.utf8)
        // Unknown sensitive fields must never survive the typed projection or
        // reach a saved row. The receiver may also reject the response outright.
        if let projected = try? FamilyAccessService.decode(contaminated, status: 200) {
            precondition(projected.template == package)
            let encoded = String(decoding: try JSONEncoder().encode(projected.template), as: UTF8.self)
            precondition(!encoded.contains("secret") && !encoded.contains("2099") && !encoded.contains("9000"))
        }

        await server.configure(received: [packageGrant([.hotels, .repeatTrip], version: 6)])
        await server.respond(with: package, canRepeat: true)
        await store.refresh()
        let repeatOnly = store.received[0]
        let initialCount = await server.calls.count
        let stale = try? await store.savePackage(from: save)
        let denied = try? await store.savePackage(from: repeatOnly)
        let newCount = await server.calls.count
        precondition(stale == nil && denied == nil && initialCount == newCount)
        let repeated = try await store.prepareRepeat(from: repeatOnly)
        precondition(repeated == package && store.savedPackages == [first])
        let last = await server.calls.last!.command
        precondition(last.purpose == "repeat" && last.revision == 6 && last.id == code)

        await server.configure(received: [packageGrant([.hotels, .saveTemplate, .repeatTrip], version: 7)])
        await store.refresh()
        let separate = try await store.savePackage(from: store.received[0])
        precondition(separate.id != first.id && separate.canRepeat && store.savedPackages.count == 2)
        // Revocation of the live connection does not remove a separately
        // consented local copy. Removing one capability must preserve the other.
        await server.configure()
        await store.refresh()
        precondition(store.received.isEmpty && store.savedPackages.count == 2)
        try store.deletePackage(separate.id)
        precondition(store.savedPackages == [first] && !store.savedPackages[0].canRepeat)
        print("PASS independent save/repeat rights, tampering, deduplication and detached package lifetime")
    }

    @MainActor private static func exportRaces() async throws {
        enum Change: CaseIterable { case pause, revoke, reduce, account, background }
        for change in Change.allCases {
            let server = Mock()
            let shelf = FamilyPackageShelf()
            let store = FamilyAccessStore(service: server, vault: FamilyAccessVault(storage: Storage()), shelf: shelf)
            let rights: Set<FamilyRight> = [.guide, .saveTemplate, .repeatTrip]
            await server.configure(received: [packageGrant(rights)])
            await server.respond(with: .init(guide: false), canRepeat: true, blocked: true)
            await store.setAccount(token: "a", owner: "one")
            let grant = store.received[0]
            let pending = Task { try await store.savePackage(from: grant) }
            try await server.waitForExport()
            let duplicate = try? await store.savePackage(from: grant)
            precondition(duplicate == nil)
            switch change {
            case .pause:
                await server.configure(received: [packageGrant(rights, version: 6, paused: true)])
                await store.refresh()
            case .revoke:
                await server.configure()
                await store.refresh()
            case .reduce:
                await server.configure(received: [packageGrant([.guide, .saveTemplate], version: 6)])
                await store.refresh()
            case .account:
                // Deliberately return the same grant on the next account.
                await store.setAccount(token: "b", owner: "two")
            case .background:
                store.clearPrivateProjection()
                await store.refresh()
            }
            await server.releaseExport()
            let result = try? await pending.value
            let requests = await server.calls.filter { $0.command.action == .template }
            let a = try shelf.packages(for: .account("one"))
            let b = try shelf.packages(for: .account("two"))
            precondition(requests.count == 1 && requests[0].command.purpose == "save")
            precondition(result == nil && store.savedPackages.isEmpty && a.isEmpty && b.isEmpty)
        }
        print("PASS late export discarded after pause, revocation, scope reduction, account change and backgrounding")
    }

    @MainActor private static func guestPackages() async throws {
        let vault = FamilyAccessVault(storage: Storage())
        let guest = try vault.forAcceptance()
        let server = Mock()
        let shelf = FamilyPackageShelf()
        let existing = try shelf.save(.init(extras: ["visa"]), repeatable: false, in: .account("one"))
        let store = FamilyAccessStore(service: server, vault: vault, shelf: shelf)
        await server.configure(received: [packageGrant([.extras, .saveTemplate, .repeatTrip])])
        await server.respond(with: .init(extras: ["esim"]), canRepeat: true)
        await store.setAccount(token: nil, owner: nil)
        precondition(store.savedPackages.isEmpty)
        let saved = try await store.savePackage(from: store.received[0])
        let anonymous = await server.calls.last!
        precondition(anonymous.session == guest && anonymous.token == nil && saved.canRepeat)
        await server.configure(upgradeOffline: true)
        await store.setAccount(token: "a", owner: "one")
        precondition(store.savedPackages == [existing] && store.lastError == .offline)
        await store.setAccount(token: "b", owner: "two")
        let wrongAccount = try shelf.packages(for: .account("two"))
        let retained = try shelf.packages(for: .guest(guest))
        precondition(store.savedPackages.isEmpty && wrongAccount.isEmpty && retained == [saved])
        let forbiddenDelete: Void? = try? store.deletePackage(saved.id)
        precondition(forbiddenDelete == nil)
        await server.configure()
        let reopened = FamilyAccessStore(service: server, vault: vault, shelf: shelf)
        await reopened.setAccount(token: "renewed", owner: "one")
        let consumed = try shelf.packages(for: .guest(guest))
        let upgrades = await server.calls.filter { $0.command.action == .upgrade }
        precondition(upgrades.map(\.token) == ["a", "renewed"] && upgrades.allSatisfy { $0.session == guest })
        precondition(consumed.isEmpty && reopened.savedPackages == [saved, existing])
        await reopened.setAccount(token: nil, owner: nil)
        precondition(reopened.savedPackages.isEmpty)
        await reopened.setAccount(token: "b", owner: "two")
        precondition(reopened.savedPackages.isEmpty)
        await reopened.setAccount(token: "again", owner: "one")
        precondition(reopened.savedPackages == [saved, existing])
        print("PASS guest package claim retry, owner isolation, account change and guest retirement")
    }

    @MainActor private static func acceptRace() async throws {
        let server = Mock()
        let disk = Storage()
        let store = FamilyAccessStore(service: server, vault: FamilyAccessVault(storage: disk))
        await store.setAccount(token: nil, owner: nil)
        await server.configure(received: [item("active")], blockAccept: true)
        let guest = Task { try await store.accept(invitation) }
        await server.waitForAccept()
        let login = Task { await store.setAccount(token: "signed-in", owner: "owner") }
        while !store.isLoading { await Task.yield() }
        await server.releaseAccept()
        await login.value
        let stale = try? await guest.value
        precondition(stale == nil && disk.persisted == nil && store.received.first?.state == "active")
    }
    @MainActor private static func interruptedLogin() async throws {
        let server = Mock()
        let disk = Storage()
        let vault = FamilyAccessVault(storage: disk)
        let original = try vault.forAcceptance()
        let store = FamilyAccessStore(service: server, vault: vault)
        await store.setAccount(token: nil, owner: nil)
        disk.locked = true
        await store.setAccount(token: "a", owner: "a")
        precondition(store.lastError == .unavailable)
        await store.setAccount(token: nil, owner: nil)
        await store.setAccount(token: "b", owner: "b")
        disk.locked = false
        await store.refresh()
        let calls = await server.calls.filter { $0.token == "b" }
        precondition(calls.allSatisfy { $0.session == nil })
        let bound = try vault.pending(for: "a")
        precondition(bound == [original])
        await store.setAccount(token: "a", owner: "a")
        precondition(disk.persisted == nil)
    }

    @MainActor private static func retryUpgradeAndExpire() async throws {
        let server = Mock()
        let disk = Storage()
        let vault = FamilyAccessVault(storage: disk)
        _ = try vault.forAcceptance()
        let store = FamilyAccessStore(service: server, vault: vault)
        await server.configure(received: [item("pending", expires: 0.45)])
        await store.setAccount(token: nil, owner: nil)
        precondition(store.received.count == 1)
        await server.configure(upgradeOffline: true)
        await store.setAccount(token: "a", owner: "a")
        precondition(store.lastError == .offline)
        await server.configure(received: [item("active")])
        try await Task.sleep(for: .milliseconds(700))
        precondition(store.received.isEmpty)
        for _ in 1...50 {
            if store.lastError == nil { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        precondition(store.lastError == nil && store.received.first?.state == "active" && disk.persisted == nil)
    }

}
