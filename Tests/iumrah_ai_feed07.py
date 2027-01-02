#!/usr/bin/env python3
"""Host Swift tests of the production trip projection, pilot itinerary method
and paired store methods. Optional positional args: local workerd flight.json
and booking.json. Never print any received booking, token, or free text.
"""
from pathlib import Path
import json
import re
import subprocess
import sys
import tempfile
from iumrah_ai_trip05 import SOURCE, CORE, TRIP, models, store, synthetic

companions = sorted((SOURCE / "Intelligence/Companion").glob("TripFeed07*.swift"))
assert len(companions) >= 2
for path in companions:
    data = path.read_text().strip()
    assert data.startswith("#if IUMRAH_AI_PILOT") and data.endswith("#endif")
    assert not any(word in data for word in (
        "UserDefaults", "URLSession", "AITurnRequest", "IumrahAIConnection", ".notes",
        "JSONEncoder", ".send(", "openURL", "documentURL", "logger.", "print("))

def wire():
    booking = (SOURCE / "Models/BookingModels.swift").read_text()
    result = models() + "struct PackageStayPlan: Decodable {}\n"
    for name in ("BookingItineraryItem", "BookingItineraryResponse"):
        result += re.search(r"(?ms)^struct " + name + r"\b.*?^\}", booking).group() + "\n"
    service = (SOURCE / "Services/BookingService.swift").read_text()
    selected = re.search(r"(?ms)^    func fetchItinerary\(.*?^    \}", service).group()
    pilot = selected.split("#if IUMRAH_AI_PILOT")[1].split("#else")[0]
    assert "api/package" not in pilot and "try?" not in pilot and pilot.count("api.get(") == 1
    return result + r"""
enum APIError: Error { case invalidResponse, denied }
@MainActor final class ItineraryAPI {
    var next: BookingItineraryResponse?
    var reads = 0
    func get(_ path: String, query: [URLQueryItem], headers: [String:String]) async throws -> BookingItineraryResponse {
        precondition(path.hasPrefix("/api/catalog/hotels/client/trips/") && path.hasSuffix("/itinerary"))
        precondition(query == [URLQueryItem(name:"lang",value:"ru")] && headers["x-booking-token"] == "test")
        reads += 1
        guard let next else { throw APIError.denied }
        return next
    }
}
@MainActor struct BookingService {
    let api = ItineraryAPI()
""" + selected + "\n}\n"

# No real device vault, UI, network requests or credentials are available on
# Linux. Reuse the exact block 05 paired BookingStore implementation as well as
# the app's state reducer. Substitute only their framework/service boundaries.
stubs = r"""
@MainActor final class AppSettingsStore {
    enum Language: String { case russian = "ru", arabic = "ar" }
    var language = Language.russian
}
@MainActor final class IumrahAccountStore {
    var bearerToken: String?
    var iumrahID: String?
    var isAuthenticated = false
    var isRestoring = false
}
enum IumrahTravelWalletVault {
    static func scope(account: String, booking: String) -> String {
        String((account + "|" + booking).hashValue)
    }
}
struct StoredBookingSession {
    let booking: RemoteBooking
    let bookingNumber: Int?
    var hasServerIdentity = true
    var accessToken = String(repeating:"A",count:43)
    var id: String { booking.id }
    var journeyCandidate: IumrahJourneyCandidate {
        .init(id: id, status: .init(booking.status), startDate: booking.input.startDate, updatedAt: booking.updatedAt)
    }
}
"""
mock = r"""
    var pilotGuestDeadline: Date?
    var sessions = [StoredBookingSession]()
    var machine = IumrahJourneyStateMachine()
    var journeySyncState = IumrahJourneySyncState.current
    var journeyVerifiedAt = [String:Date]()
    var itineraryOffline = Set<String>()
    var itineraryObservedAt = [String:Date]()
    var rows = [BookingItineraryItem]()
    var statuses = 0, schedules = 0
    var denyItinerary = false
    var journeySnapshot: IumrahJourneySnapshot {
        machine.snapshot(candidates:sessions.map(\.journeyCandidate), sync:journeySyncState, verifiedAt:journeyVerifiedAt,emptyIsKnown:true)
    }
    func journeySnapshot(accountToken token: String?) -> IumrahJourneySnapshot? {
        token == nil ? journeySnapshot : nil
    }
    func journeySessions(accountToken token: String?) -> [StoredBookingSession] { token == nil ? sessions : [] }
    var journeyOperationalSession: StoredBookingSession? { sessions.first { $0.id == journeySnapshot.operationalBookingID } }
    func aiVisibleScope05(_ account: IumrahAccountStore) -> String? { aiStorage05?.scope }
    func canUseCareChat(for id: String) -> Bool { id == journeySnapshot.operationalBookingID }
    func cachedItinerary(for id: String, language: AppSettingsStore.Language) -> [BookingItineraryItem]? {
        language == .russian ? rows : nil
    }
    func refreshJourneyStatuses() async {
        statuses += 1
        try? await Task.sleep(for:.milliseconds(30))
        if let id = journeySnapshot.operationalBookingID { journeyVerifiedAt[id] = .now }
        journeySyncState = .current
    }
    func loadItinerary(for id: String, language: AppSettingsStore.Language, force: Bool) async throws -> [BookingItineraryItem] {
        schedules += 1
        if denyItinerary { itineraryOffline.insert(id); throw APIError.invalidResponse }
        itineraryOffline.remove(id)
        itineraryObservedAt[id] = .now
        return rows
    }
"""

def test_store():
    code = store()
    old = code[code.index("    struct Presentation"):code.index("    struct AITripNavigation05")]
    return stubs + code.replace(old, mock)

exercise = r"""
import Foundation
struct TripRead: Decodable {
    let agenda: BookingItineraryResponse
    struct Booking: Decodable { let booking: RemoteBooking }
    struct Trip: Decodable { let trip: ClientTripSnapshot }
    let booking: Booking
    let trip: Trip
}

@main struct Exercise {
    @MainActor static func main() async throws {
        let decoder = JSONDecoder()
        let files = try CommandLine.arguments.dropFirst().map { try Data(contentsOf: URL(fileURLWithPath: $0)) }
        let guest = try decoder.decode(TripRead.self, from:files[0])
        let agenda = guest.agenda, id = guest.agenda.bookingID
        let source = guest.booking.booking
        precondition(source.id == id && guest.trip.trip.bookingID == id && guest.trip.trip.status == "in_trip")
        let paired = try decoder.decode(AITripRecord05.self, from:files[1])
        let captured = try decoder.decode(AITripRecord05.self, from:files[2])
        let observed = IumrahFlightIntelligencePolicy.date(captured.observedAt)!
        precondition(captured.isValid(at: observed))
        let pre = TripFeed07Policy.snapshot(source:.reservation, id:captured.id,
            number:captured.trip.bookingNumber!, phase:IumrahJourneyBookingStatus(captured.trip.status).phase!,
            startDate:captured.booking.input.startDate,endDate:captured.booking.input.endDate,
            observedAt:observed, deadline:Date(timeIntervalSince1970:Double(captured.pilotExpiresAt)),
            online:true, programme:nil, now:observed)
        precondition(pre?.isFresh == true && pre?.phase == .verification && pre?.events.isEmpty == true)
        precondition(pre?.itineraryFresh == false && pre?.numberLabel == captured.numberLabel)
        let service = BookingService()
        func read(_ response: BookingItineraryResponse?) async throws -> [BookingItineraryItem] {
            service.api.next = response
            return try await service.fetchItinerary(id:id, headers:["x-booking-token":"test"],language:.russian)
        }
        let rows = try await read(agenda)
        precondition(!rows.isEmpty)
        let valid = rows[0]
        func item(_ key: String, day: String? = nil, time: String? = "12:30", owner: String? = nil,
                  state: String? = "planned", title: String = "Meeting", order: Int = 1) -> BookingItineraryItem {
            .init(id:key, bookingID:owner ?? id, dateLocal:day ?? valid.dateLocal, sortOrder:order,
                  title:title,subtitle:"private",icon:"car",location:"JED",notes:"private",
                  createdAt:"",updatedAt:"",timeLocal:time,endTimeLocal:nil,kind:nil,executionState:state)
        }
        func envelope(_ items: [BookingItineraryItem],ok: Bool = true,zone: String? = "Asia/Riyadh",
                      key: String? = nil, managed: Bool = true) -> BookingItineraryResponse {
            .init(ok:ok,bookingID:key ?? id,timezone:zone,stayPlan:nil,items:items,managed:managed)
        }
        for invalid in [envelope(rows,ok:false), envelope(rows,zone:nil), envelope(rows,zone:"Asia/Tashkent"),
                        envelope(rows,key:"foreign"),envelope(rows,managed:false),envelope([valid,valid]),
                        envelope([valid,item("other",owner:"other")]),envelope([])] {
            do { _ = try await read(invalid); preconditionFailure() } catch APIError.invalidResponse {}
        }
        do { _ = try await read(nil); preconditionFailure() } catch APIError.denied {}
        let empty = try await read(envelope([],managed:false))
        precondition(service.api.reads == 11 && empty.isEmpty)
        print("PASS pilot GET, zone and identity, managed and empty response, duplicate IDs, no fallback on denial")

        let now = Date()
        let expires = now.addingTimeInterval(1200)
        func project(_ values:[BookingItineraryItem], phase:IumrahJourneyPhase = .travel,
                     live:Bool = true, age:TimeInterval = 0, delay:TimeInterval = 0,
                     status:Bool = true, from:String? = nil, to:String? = nil) -> TripFeed07Snapshot? {
            let agenda = TripFeed07Policy.Programme(observedAt:now.addingTimeInterval(-delay),online:live,items:values)
            return TripFeed07Policy.snapshot(source:.journey,id:id,number:3456,phase:phase,
                startDate:from ?? source.input.startDate, endDate:to ?? source.input.endDate,
                observedAt:now.addingTimeInterval(-age),deadline:expires,online:status,programme:agenda,now:now)
        }
        let actual = project(rows)!
        precondition(actual.isFresh && actual.itineraryFresh && !actual.events.isEmpty)
        precondition(actual.events.contains { $0.title == valid.title && $0.dateLocal == valid.dateLocal &&
            $0.timeLocal == valid.timeLocal.map { String($0.prefix(5)) } && $0.executionState == valid.executionState })
        precondition(!String(describing:project([item("a")])).contains("private"))
        precondition(project(rows,phase:.discovery) == nil)
        for stage in IumrahJourneyPhase.bookingPhases {
            let s = project(rows,phase:stage)!
            precondition(s.phase == stage && s.itineraryFresh == [.travel,.ready].contains(stage))
        }
        let sorted = project([item("late",time:nil,state:nil),item("second",time:"12:30:04",state:"confirmed"),
            item("first",time:"03:25",state:"in_progress"),item("gone",state:"cancelled"),
            item("hidden",state:"rescheduled"),item("past",state:"completed"),item("delay",state:"delayed")])!
        precondition(sorted.events.map(\.id) == ["first","second","late"])
        precondition(sorted.events[1].timeLocal == "12:30" && sorted.events.last!.timeLocal == nil)
        for bad in [item("foreign",owner:"other"),item("bad",time:"12:70"),item("bad",time:"12:10:65"),
                    item("bad",time:"24:00"),item("bad",time:"8:00"),item("bad",state:"unsupported"),
                    item("bad",title:"\u{202E}bad"),item("bad",title:"\n"),item(""),item(valid.id),
                    item("bad",day:"2099-04-31"),item("bad",day:"1900-01-01")] {
            let projected = project([valid,bad])!
            precondition(!projected.itineraryFresh && projected.events.isEmpty && projected.itineraryObservedAt == nil)
        }
        precondition(project([],from:"2028-02-29",to:"2028-03-01") != nil)
        for bad in ["1900-02-29","2027-02-29","2028-04-31","2028-03-03","2028-2-03","0000-01-01"] {
            precondition(project([],from:bad,to:"2028-03-01") == nil)
        }
        precondition(project(rows,age:-20)?.isFresh == false && project(rows,delay:-20)?.itineraryFresh == false)
        let maximum = (0..<512).map { item("item-\($0)") }
        precondition(project(maximum)?.events.count == 512 && project(maximum + [item("extra")])?.itineraryFresh == false)
        print("PASS rollback never grants live advice. 512 unique events accepted. Oversized schedule suppressed.")
        precondition(project(rows,live:false)?.itineraryFresh == false)
        precondition(project(rows,age:180)?.isFresh == false && project(rows,age:179)?.isFresh == true)
        precondition(project(rows,delay:180)?.itineraryFresh == false && project(rows,delay:179)?.itineraryFresh == true)
        precondition(project(rows,age:-61) == nil && project(rows,delay:-61)?.events.isEmpty == true)
        precondition(project(rows,delay:3600)?.events.isEmpty == true)
        precondition(project(rows,age:3600) == nil)
        precondition(project(rows,status:false)?.validUntil == expires)
        precondition(project(rows,delay:179)?.validUntil == now.addingTimeInterval(1))
        print("PASS six booking phases, eligibility, Gregorian dates, local schedule order, terminal rows, stale and offline labels")

        let b = BookingStore(), account = IumrahAccountStore(), language = AppSettingsStore()
        let feed = TripFeed07(bookings:b, account:account, settings:language)
        precondition(feed.scope(observer:false) == nil)
        let grant = AIGrant(token:String(repeating:"B",count:43),expiresAt:Int(now.timeIntervalSince1970)+1400)
        IumrahAIStorage.current = grant
        b.bindAITrips(IumrahAIStorage(scope:"demo"))
        try b.installAITrip(paired,scope:"demo",grant:grant)
        IumrahAIConnection.shared.rows = [paired]
        let reservation = feed.scope(observer:false)!
        precondition(reservation.source == .reservation && !reservation.canChat && reservation.bookingID == paired.id)
        precondition(feed.snapshot(reservation,online:true)?.phase == .verification)
        precondition(feed.snapshot(reservation,online:false)?.isFresh == false)
        let latest = await feed.refresh(reservation,force:true)
        precondition(latest && IumrahAIConnection.shared.statuses == 1 && b.schedules == 0)
        b.pilotGuestDeadline = expires
        b.sessions = [.init(booking: source,bookingNumber:guest.trip.trip.bookingNumber)]
        b.rows = rows
        b.journeyVerifiedAt[id] = now
        b.itineraryObservedAt[id] = now
        let scope = feed.scope(observer:false)!
        precondition(scope.source == .journey && scope.canChat && scope.bookingID == id)
        precondition(feed.snapshot(reservation,online:true) == nil)
        precondition(feed.scope(observer:true) == nil)
        precondition(feed.snapshot(scope,online:true) == actual)
        let retained = feed.snapshot(scope,online:false)!
        precondition(!retained.isFresh && !retained.itineraryFresh && !retained.events.isEmpty && retained.validUntil == expires)
        precondition(feed.snapshot(scope,online:true,now:expires) == nil)
        let used = await feed.refresh(scope)
        precondition(used && b.statuses == 0 && b.schedules == 0)
        b.denyItinerary = true
        let failed = await feed.refresh(scope,force:true)
        precondition(!failed && feed.snapshot(scope,online:true)?.itineraryFresh == false)
        b.denyItinerary = false
        let retried = await feed.refresh(scope)
        precondition(retried && b.statuses == 1 && b.schedules == 2)
        b.machine.showPreview(.travel)
        precondition(feed.scope(observer:false) == nil && feed.snapshot(scope,online:true) == nil)
        b.machine.returnToActual()
        account.isRestoring = true
        precondition(feed.scope(observer:false) == nil)
        account.isRestoring = false
        account.bearerToken = "changed"
        account.isAuthenticated = true
        precondition(feed.scope(observer:false) == nil)
        account.bearerToken = nil
        account.isAuthenticated = false
        let delayed = Task { await feed.refresh(scope,force:true) }
        try await Task.sleep(for:.milliseconds(6))
        language.language = .arabic
        let outcome = await delayed.value
        precondition(!outcome && b.schedules == 2 && feed.snapshot(scope,online:true) == nil)
        language.language = .russian
        b.sessions[0].accessToken = String(repeating:"C",count:43)
        precondition(feed.snapshot(scope,online:true) == nil)
        b.sessions[0].hasServerIdentity = false
        precondition(feed.scope(observer:false) == nil)
        b.sessions = []
        b.pilotGuestDeadline = nil
        b.clearAITrips()
        precondition(feed.scope(observer:false) == nil && feed.snapshot(reservation,online:true) == nil)
        print("PASS production Swift feed and paired store, guest priority, cached reads, forced refresh, account, language, preview, credentials, expiry and revocation")
    }
}
"""

def main():
    temp = synthetic()
    guest = synthetic()
    obj = guest["booking"]
    obj["status"] = "IN_TRIP"
    booking = obj["id"] = guest["trip"]["bookingID"] = "IUM-2099-BCDEFGH"
    guest["trip"].update(bookingNumber=3456,status="in_trip")
    row = dict(id="transfer",bookingID=booking,dateLocal=obj["input"]["startDate"],timeLocal="13:20",sortOrder=1,
               title="Airport pickup",location="JED",subtitle="",notes="",icon="car",createdAt="",updatedAt="",executionState="planned")
    wireData = dict(agenda=dict(ok=True,bookingID=booking,timezone="Asia/Riyadh",managed=True,items=[row]),
                    booking=dict(booking=obj),trip=dict(trip=guest["trip"]))
    with tempfile.TemporaryDirectory() as path:
        folder = Path(path)
        (folder/"Wire.swift").write_text(wire())
        (folder/"TestStore.swift").write_text(test_store())
        (folder/"Exercise.swift").write_text(exercise)
        paths = [SOURCE / "Intelligence" / name for name in
                 ("Chat/IumrahAIJourney.swift", "Chat/IumrahAIProtocol.swift", "Catalog/IumrahAIHotel.swift")]
        binary = folder/"feed"
        subprocess.run(["swiftc","-swift-version","5","-warnings-as-errors","-D","IUMRAH_AI_PILOT",*CORE,*paths,TRIP,
                        TRIP.parent/"IumrahAIPilotAccess.swift",*companions,*folder.glob("*.swift"),"-o",binary],check=True)
        standard = folder/"paired.json"
        standard.write_text(json.dumps(temp))
        sample = folder/"guest.json"
        sample.write_text(json.dumps(wireData))
        guest = Path(sys.argv[1]) if len(sys.argv)>1 else sample
        captured = Path(sys.argv[2]) if len(sys.argv)>2 else SOURCE.parent/"Tests/Checkout05/booking.json"
        subprocess.run([binary,guest,standard,captured],check=True,timeout=20)
        if len(sys.argv)>1:
            print("PASS local workerd guest agenda and verified reservation decoded in the feed test")
if __name__=="__main__":
    main()
