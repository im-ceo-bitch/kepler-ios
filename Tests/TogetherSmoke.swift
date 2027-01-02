import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@main struct TogetherSmoke {
    typealias Auth = TogetherService.Credentials
    static func main() async throws {
        let midnight = ISO8601DateFormatter().date(from: "2027-01-02T21:00:00Z")!
        precondition(TogetherCalendar.day(midnight.addingTimeInterval(-1)) == "2027-01-02")
        precondition(TogetherCalendar.day(midnight) == "2027-01-03")
        let code = String(repeating: "b8", count: 32)
        let link = TogetherTicket(code: code)!.link
        precondition(TogetherTicket(scanned: link)?.code == code)
        precondition(FamilyInvitation.parse(link) == nil)
        for text in [code, link + "/", link + "?code=1", link + "#fragment", link + "\n",
                     String(link.dropLast()), link.uppercased(), "iumrah://family/invite/" + code,
                     "iumrah://family@other/together/" + code, "https://iumrah.app/family/together/" + code] {
            precondition(TogetherTicket(scanned: text) == nil)
        }
        for phase in IumrahJourneyPhase.allCases {
            let old = IumrahAdaptivePages.tabs(phase)
            precondition(old == [.home, .hotels, .booking, .care, .account])
            for paid in [false, true] {
                for joined in [false, true] {
                    let tabs = IumrahAdaptivePages.pilgrimTabs(old, paid: paid, joined: joined)
                    precondition(tabs == [.home, paid || joined ? .together : .hotels, .booking, .care, .account])
                }
            }
        }
        let now = Date.now
        let ms = now.timeIntervalSince1970 * 1000
        let point = FamilySharedPoint(latitude: 21.42, longitude: 39.82, accuracyMeters: 3, measuredAt: ms)
        let host = TogetherMember(id: "a", name: "A", point: point, until: ms + 1000,
                                  signal: "ok", signalAt: ms, sound: true, soundFrom: "b", soundAt: ms)
        let me = TogetherMember(id: "b", name: "B", sound: false)
        var room = TogetherRoom(id: "room", bookingID: nil, me: "b", owner: "a", until: ms + 7200000,
                                members: [host, me])
        precondition(room.visible(at: now)?.members.first?.point == point)
        precondition(room.visible(at: now)?.members.first?.soundAt == nil)
        precondition(room.visible(at: now.addingTimeInterval(2))?.members.first?.point == nil)
        precondition(room.visible(at: now.addingTimeInterval(3601))?.members.first?.signal == nil)
        precondition(room.visible(at: now.addingTimeInterval(7201)) == nil)
        room.members.append(me)
        precondition(room.visible(at: now) == nil)
        let anonymous = Auth(token: nil, guest: nil)
        try alertTests(now: now, code: code, room: TogetherRoom(id: "r", bookingID: nil, me: "b", owner: "a",
                                                               until: ms + 7200000, members: [host, me]))
        let request = try TogetherService.request(.init(op: "preview", code: code), credentials: anonymous)
        precondition(request.url?.query == nil && request.httpShouldHandleCookies == false)
        precondition(request.value(forHTTPHeaderField: "X-Family-Session") == nil)
        precondition(request.httpMethod == "POST" && request.url?.path == "/api/package/family/invitations")
        for auth in [anonymous, Auth(token: "t", guest: code), Auth(token: "x\n", guest: nil)] {
            precondition((try? TogetherService.request(.init(op: "join", code: code, adult: true), credentials: auth)) == nil)
        }
        print("PASS Together QR scope, five pilgrim tabs, roster, deadlines, protected requests")
        guard CommandLine.arguments.contains("--worker") else { return }
        let fixture = try JSONDecoder().decode([String:String].self, from: FileHandle.standardInput.readDataToEndOfFile())
        guard let port = Int(fixture["port"] ?? ""), (1...65535).contains(port),
              let owner = fixture["owner"], let booking = fixture["travel"],
              let sender = fixture["sender"] else { fatalError("Missing local test fixture") }
        let actor = Auth(token: sender, guest: nil)
        let second = Auth(token: owner, guest: nil)
        let guest = Auth(token: nil, guest: try FamilyAccessRandom.secret())
        func call(_ cmd: TogetherCommand, _ identity: Auth) async throws -> TogetherResponse {
            var req = try TogetherService.request(cmd, credentials: identity)
            req.url = URL(string: "http://127.0.0.1:\(port)" + req.url!.path)!
            let (data, response) = try await URLSession.shared.data(for: req)
            return try TogetherService.decode(data, status: (response as! HTTPURLResponse).statusCode)
        }
        let key = try FamilyAccessRandom.secret()
        let issue = try await call(.init(op: "issue", bookingID: booking, requestKey: key), actor)
        precondition(issue.room?.bookingID == booking && issue.code == key)
        let preview = try await call(.init(op: "preview", code: key), anonymous)
        precondition(preview.host != nil && preview.room == nil && preview.expiresAt != nil)
        let accepted = try await call(.init(op: "join", label: "Али", code: key, adult: true), guest)
        let party = accepted.room!.visible(at: .now)!
        precondition(party.bookingID == nil && party.members.count == 2)
        let status = try await call(.init(op: "status", code: key), actor)
        precondition(status.claimed == true && status.room?.members.count == 2)
        let installation = try FamilyAccessRandom.secret()
        _ = try await call(.init(op: "push", enabled: true, installation: installation, revision: 1,
                                token: String(repeating: "b", count: 64), environment: "development", locale: "uz-cyrl"), guest)
        _ = try await call(.init(op: "push", enabled: false, installation: installation, revision: 2), anonymous)
        do {
            _ = try await call(.init(op: "resolve", eventID: UUID().uuidString), guest)
            preconditionFailure("Unknown receipts must fail closed")
        } catch let error as FamilyAccessError { precondition(error.code == "ACCESS_DENIED") }
        let next = try FamilyAccessRandom.secret()
        _ = try await call(.init(op: "issue", bookingID: booking, requestKey: next), actor)
        let other = try await call(.init(op: "join", code: next, adult: true), second)
        precondition(other.room?.members.count == 3 && other.room?.bookingID == nil)
        _ = try await call(.init(op: "meeting", roomID: party.id, label: "Вход", latitude: 21.42, longitude: 39.82), guest)
        let check = try await call(.init(op: "list"), actor)
        let actual = check.rooms!.first { $0.id == party.id }!
        precondition(actual.meeting?.label == "Вход" && actual.members.allSatisfy { $0.point == nil })
        _ = try await call(.init(op: "leave", roomID: party.id), actor)
        print("PASS Swift client ↔ local Worker, anonymous preview, separate booking, receipt, location off and meeting")
    }
}

extension TogetherSmoke {
    static func alertTests(now: Date, code: String, room: TogetherRoom) throws {
        let event = UUID().uuidString
        let item = TogetherAlertReceipt(["type": "family_together", "eventID": event, "roomID": "untrusted"], now: now)!
        let second = TogetherAlertReceipt(["type": "family_together", "eventID": UUID().uuidString], now: now)!
        precondition(item.event == event.lowercased())
        precondition(TogetherAlertReceipt(["type": "family_event", "eventID": event]) == nil)
        for value in [code, "?", event + "/a", "iumrah://family", event + "\n"] {
            precondition(TogetherAlertReceipt(["type": "family_together", "eventID": value]) == nil)
        }
        var inbox = TogetherAlertInbox()
        precondition(inbox.open(item))
        precondition(!inbox.open(item))
        precondition(inbox.open(second))
        inbox.clear(item)
        precondition(inbox.pending == second)
        inbox.clear(second)
        precondition(inbox.pending == nil)
        var roster = room
        let ms = now.timeIntervalSince1970 * 1000
        roster.members[1].nearbyFrom = "a"
        roster.members[1].nearbyAt = ms
        func projection(_ kind: String, after delta: Double) -> TogetherRoom? {
            item.room(from: .init(ok: true, claimed: nil, rooms: nil, room: roster, code: nil, expiresAt: nil,
                                  host: nil, peer: nil, kind: kind), now: now.addingTimeInterval(delta))
        }
        precondition(projection("askNearby", after: 119)?.id == "r")
        precondition(projection("askNearby", after: 120) == nil)
        precondition(projection("askSound", after: 1) == nil)
        precondition(projection("help", after: 1) == nil)
        roster.members[0].signal = "help"
        precondition(projection("help", after: 1) != nil)
        precondition(projection("help", after: 600) == nil)
        precondition(projection("start", after: 1) == nil)
        roster.members[1].nearbyFrom = "b"
        precondition(projection("askNearby", after: 1) == nil)
        roster.members[1].nearbyFrom = "a"
        roster.members[1].nearbyAt = ms + 60_000
        precondition(projection("askNearby", after: 1) == nil)

        let path = FileManager.default.temporaryDirectory.appendingPathComponent(event)
        defer { try? FileManager.default.removeItem(at: path) }
        var ledger = TogetherAlertLedger(installation: code)
        ledger.optIn("scope")
        let old = try ledger.issue()
        ledger.optOut()
        let cancel = try ledger.issue()
        ledger.acknowledge(old)
        try ledger.persist(path)
        guard var restored = try TogetherAlertLedger.load(path) else { preconditionFailure() }
        precondition(restored.revoking && restored.subscriber == nil && restored.revision > old)
        restored.acknowledge(cancel)
        precondition(!restored.revoking)
        let anonymous = Auth(token: nil, guest: nil)
        let disable = TogetherCommand(op: "push", enabled: false, installation: code, revision: cancel)
        let req = try TogetherService.request(disable, credentials: anonymous)
        precondition(req.url?.query == nil && req.value(forHTTPHeaderField: "Authorization") == nil)
        let payload = try JSONSerialization.jsonObject(with: req.httpBody!) as! [String:Any]
        precondition(Set(payload.keys) == ["action", "op", "installation", "revision", "enabled"])
        for action in [TogetherCommand(op:"push", enabled:true, installation:code, revision:1),
                       .init(op:"push", enabled:false, installation:code, revision:2, token:code),
                       .init(op:"resolve", eventID:item.event)] {
            precondition((try? TogetherService.request(action, credentials: anonymous)) == nil)
        }
        precondition((1...8).map { TogetherCadence.retry($0, jitter: 0) } == [2,4,8,16,32,60,60,60])
        for visible in [false, true] {
            let normal = TogetherCadence.poll(nearby:false, visible:visible, sending:false, lowPower:false)
            precondition(TogetherCadence.poll(nearby:false, visible:visible, sending:false, lowPower:true) > normal)
        }
        print("PASS Family 08 receipts, strict expiry, dedup, revocation journal, authenticated transport and retry")
    }
}
