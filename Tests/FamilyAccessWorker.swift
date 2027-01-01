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

// The Python local Worker harness supplies synthetic credentials over stdin.
// Exercise production request construction/decoding with a loopback-only URL.
private struct Worker: FamilyAccessTransport {
    let port: Int
    func send(_ command: FamilyAccessRequest, token: String?, session: String?) async throws -> FamilyAccessResponse {
        var req = try FamilyAccessService.request(command, token: token, session: session)
        precondition(req.url?.path == "/api/package/family/invitations")
        precondition(req.value(forHTTPHeaderField: "X-Iumrah-Client") == "ios-rust-2.1")
        req.url = URL(string: "http://127.0.0.1:\(port)/api/package/family/invitations")!
        let (data, response) = try await URLSession.shared.data(for: req)
        return try FamilyAccessService.decode(data, status: (response as! HTTPURLResponse).statusCode)
    }
}

@main struct FamilyAccessWorker {
    @MainActor static func main() async throws {
        let input = try JSONDecoder().decode([String:String].self, from: FileHandle.standardInput.readDataToEndOfFile())
        guard let p = input["port"], let port = Int(p), (1...65535).contains(port),
              let owner = input["owner"], let other = input["other"] else { fatalError("Missing test fixture") }
        let worker = Worker(port: port)
        let storage = Storage()
        let sender = FamilyAccessStore(service: worker, vault: FamilyAccessVault(storage: Storage()))
        let recipient = FamilyAccessStore(service: worker, vault: FamilyAccessVault(storage: storage))
        await sender.setAccount(token: owner, owner: "1")
        await recipient.setAccount(token: nil, owner: nil)
        let issued = try await sender.issue(bookingID: "IUM-2099-SECOND", contact: nil)
        let link = FamilyInvitation.parse("https://iumrah.app/family/invite/" + issued.code)!
        let preview = try await recipient.preview(link)
        precondition(preview.state == "issued" && preview.startDate == nil && storage.persisted == nil)
        let pending = try await recipient.accept(link)
        precondition(pending.state == "pending" && pending.tripStatus == nil)
        await sender.refresh()
        let match = sender.sent.first(where: { $0.id == pending.id })!
        precondition(match.verificationCode == pending.verificationCode)
        try await sender.confirm(id: pending.id, code: pending.verificationCode!)
        let reopened = FamilyAccessStore(service: worker, vault: FamilyAccessVault(storage: storage))
        await reopened.setAccount(token: nil, owner: nil)
        precondition(reopened.received.first?.tripStatus == "BOOKING_CONFIRMED")
        precondition(reopened.received.first?.bookingID == nil)
        await reopened.setAccount(token: other, owner: "3")
        precondition(reopened.lastError == nil && reopened.received.first?.id == pending.id)
        let signedIn = FamilyAccessStore(service: worker, vault: FamilyAccessVault(storage: Storage()))
        await signedIn.setAccount(token: other, owner: "3")
        precondition(signedIn.received.first?.id == pending.id)
        try await sender.revoke(id: pending.id)
        await signedIn.refresh()
        precondition(signedIn.lastError == nil && signedIn.received.isEmpty)
        let restricted = try await sender.issue(bookingID: "IUM-2099-SECOND", contact: "+998901234567")
        let addressed = FamilyInvitation.parse(restricted.code)!
        let addressedPreview = try await signedIn.preview(addressed)
        precondition(addressedPreview.match == "verified" && addressedPreview.tripStatus == nil)
        let active = try await signedIn.accept(addressed)
        precondition(active.state == "active" && active.startDate == "2099-02-01")
        await sender.refresh()
        let original = sender.sent.first { $0.id == active.id }!
        let restrictedGrant = FamilyGrant(rights: [.total], duration: .day)
        try await sender.update(original, access: restrictedGrant, label: "Family", paused: false)
        await signedIn.refresh()
        let totalOnly = signedIn.received.first { $0.id == active.id }!
        precondition(totalOnly.tripStatus == nil && totalOnly.startDate == nil && totalOnly.label == nil)
        precondition(totalOnly.details?.totalCents == 1000 && totalOnly.details?.route == nil)
        let updated = sender.sent.first { $0.id == active.id }!
        precondition(updated.label == "Family" && updated.revision > original.revision)
        do {
            try await sender.update(original, access: .standard, label: nil, paused: false)
            preconditionFailure("stale edit")
        } catch let failure as FamilyAccessError { precondition(failure.code == "ACCESS_CHANGED") }
        try await sender.update(updated, access: restrictedGrant, label: nil, paused: true)
        await signedIn.refresh()
        let paused = signedIn.received.first { $0.id == active.id }!
        precondition(paused.paused && paused.details == nil && paused.tripStatus == nil)
        let quiet = FamilyGrant(rights: [.signals], duration: .week)
        try await sender.update(sender.sent.first { $0.id == active.id }!, access: quiet, label: nil, paused: false)
        await signedIn.refresh()
        let resumed = signedIn.received.first { $0.id == active.id }!
        precondition(!resumed.paused && resumed.access == quiet && resumed.details == nil)
        let payload = FamilyCarePayload(requestKey: String(repeating: "4b", count: 32),
            language: "ru", name: "Observer", contact: "", message: "Please help with the trip",
            shareName: false, shareStatus: false, shareDates: false)!
        try await signedIn.submitCare(id: active.id, revision: resumed.revision, payload: payload)
        try await signedIn.submitCare(id: active.id, revision: resumed.revision, payload: payload)
        let templateAccess = FamilyGrant(rights: [.route, .saveTemplate, .repeatTrip], duration: .week)
        let updatedItem = sender.sent.first { $0.id == active.id }!
        try await sender.update(updatedItem, access: templateAccess, label: "Family", paused: false)
        await signedIn.refresh()
        let ready = signedIn.received.first { $0.id == active.id }!
        precondition(ready.details?.totalCents == nil && ready.details?.breakdown == nil && ready.bookingID == nil)
        let saved = try await signedIn.savePackage(from: ready)
        let fresh = try await signedIn.prepareRepeat(from: ready)
        precondition(saved.canRepeat && saved.template == fresh && fresh.route == ["TAS", "JED", "JED"])
        precondition(fresh.nights == 14 && signedIn.savedPackages == [saved])
        let local = String(decoding: try JSONEncoder().encode(saved), as: UTF8.self)
        for forbidden in ["2099-", active.id, "bookingID", "Cents", "PRIVATE", "passenger", "location",
                          "sender", "token", "Family", "expiresAt", "signal", "code"] {
            precondition(!local.contains(forbidden))
        }
        try await signedIn.leave(id: active.id)
        await signedIn.refresh()
        precondition(signedIn.received.isEmpty && signedIn.savedPackages == [saved])
        do {
            _ = try await signedIn.prepareRepeat(from: ready)
            preconditionFailure("No new exports after leaving")
        } catch is FamilyAccessError {}
        try signedIn.deletePackage(saved.id)
        precondition(signedIn.savedPackages.isEmpty)
        print("PASS Swift ↔ Worker: separate save and repeat, no source cost, identity or dates, retained after leaving")
        do {
            try await signedIn.submitCare(id: active.id, revision: resumed.revision, payload: payload)
            preconditionFailure("No support context after leaving")
        } catch is FamilyAccessError {}
        print("PASS Swift ↔ Worker support context, retries and loss of access")
        print("PASS: Swift ↔ Worker permission changes, private alias, pause, stale editor and access narrowing")
        print("PASS: Swift store ↔ Rust Worker ↔ local D1, forwarding, reopen, account upgrade, revocation and phone invitation")
        guard let traveler = input["sender"], let trip = input["travel"] else { fatalError("Missing sender") }
        try await live(worker, traveler: traveler, trip: trip)
    }

    @MainActor private static func live(_ worker: Worker, traveler: String, trip: String) async throws {
        let sender = FamilyAccessStore(service: worker, vault: FamilyAccessVault(storage: Storage()))
        let guest = FamilyAccessStore(service: worker, vault: FamilyAccessVault(storage: Storage()))
        await sender.setAccount(token: traveler, owner: "4")
        await guest.setAccount(token: nil, owner: nil)
        let grant = FamilyGrant(rights: [.location, .refreshLocation, .arrivals, .checkIn, .notifications,
                                          .signals, .history, .route, .flights], duration: .day)
        let invite = try await sender.issue(bookingID: trip, contact: nil, access: grant)
        let link = FamilyInvitation.parse(invite.code)!
        let preview = try await guest.preview(link)
        precondition(preview.details == nil && preview.requests == nil && preview.locationUntil == nil)
        let pending = try await guest.accept(link)
        await sender.refresh()
        try await sender.confirm(id: pending.id, code: pending.verificationCode!)
        await sender.refresh()
        await guest.refresh()
        let item = sender.sent.first { $0.id == pending.id }!
        let viewer = guest.received.first { $0.id == pending.id }!
        precondition(item.canSendLocation == true && viewer.details?.location == nil)
        precondition(viewer.details?.places?.contains(where: { $0.code == "JED" }) == true)
        try await guest.ask("checkIn", for: viewer)
        try await guest.ask("refresh", for: viewer)
        do {
            try await guest.ask("refresh", for: viewer)
            preconditionFailure("Unbounded reminders")
        } catch let error as FamilyAccessError { precondition(error.code == "RATE_LIMITED") }
        await sender.refresh()
        let requested = sender.sent.first { $0.id == item.id }!
        precondition(requested.requests?.count == 2)
        try await sender.acknowledge(requested.requests!.first { $0.kind == "checkIn" }!, for: requested)
        await guest.refresh()
        precondition(guest.received.first?.details?.signal == nil)
        let key = try FamilyAccessStore.makeLocationKey()
        let end = try await sender.startLocation(for: item, requestKey: key, until: .now.addingTimeInterval(3600))
        await sender.refresh()
        let live = sender.sent.first { $0.id == item.id }!
        precondition(live.locationUntil != nil)
        let point = FamilySharedPoint(latitude: 21.6796, longitude: 39.1565, accuracyMeters: 19,
            measuredAt: Date.now.timeIntervalSince1970 * 1000, batteryPercent: 45)
        try await sender.sendPosition(point, for: live, requestKey: key)
        await guest.refresh()
        let reading = guest.received.first { $0.id == item.id }!
        precondition(reading.locationUntil != nil && reading.details?.location?.latitude == point.latitude)
        precondition(reading.details?.location?.batteryPercent == nil && reading.requests == nil)
        let track = try await guest.history(for: reading)
        precondition(track.count == 1 && track[0].batteryPercent == nil)
        try await sender.sendSignal("ok", for: live)
        await sender.refresh()
        precondition(sender.sent.first { $0.id == item.id }?.requests == nil)
        await guest.refresh()
        precondition(guest.received.first?.details?.signal?.kind == "ok")
        try await sender.stopLocation(for: live, requestKey: key, until: end)
        await guest.refresh()
        let ended = guest.received.first { $0.id == item.id }!
        precondition(ended.details?.location == nil && ended.locationUntil == nil)
        precondition(ended.details?.signal?.kind == "ok" && ended.details?.arrivals == nil)
        let erased = try await guest.history(for: ended)
        precondition(erased.isEmpty)
        do {
            _ = try await guest.history(for: reading)
            preconditionFailure("Stale session after stop")
        } catch let failure as FamilyAccessError { precondition(failure.code == "ACCESS_DENIED") }
        try await sender.revoke(id: item.id)
        await guest.refresh()
        precondition(guest.received.isEmpty)
        print("PASS Swift ↔ Worker ↔ D1: guest map, two requests, cooldown, manual reply, keyed stream, no battery, stop and erasure")
    }
}
