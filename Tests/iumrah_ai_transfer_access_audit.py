"""Compile real transfer context and policy with isolated, synthetic dependencies."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

src = Path(__file__).resolve().parents[1] / "Sources"
travel = src / "iumrah AI/Travel"
for name in ("IumrahAITravelAdvice", "IumrahAITravelDraft"):
    view = (travel / (name + ".swift")).read_text()
    assert "@ObservedObject private var network = IumrahConnectivityMonitor.shared" in view
    assert "network.status == .online" in view

fixture = r"""
import Foundation
struct UserDefaults {
    static let standard = UserDefaults()
    func bool(forKey: String) -> Bool { true }
    func double(forKey: String) -> Double { 0 }
}
enum IumrahTravelWalletVault {
    static func scope(account:String, booking:String) -> String { String((account+booking).hashValue) }
}
struct AppSettingsStore { enum Language:Hashable { case ru }; let language = Language.ru }
struct IumrahAccountStore {
    let isRestoring = false, isAuthenticated = false
    let iumrahID: String? = nil, bearerToken: String? = nil
}
final class IumrahConnectivityMonitor {
    enum Status { case checking, offline, online }
    static let shared = IumrahConnectivityMonitor()
    var status = Status.online
}
let id = "IUM-2099-ABCDEFG"
let now = Date()
struct StoredBookingSession {
    struct Booking { var id: String }
    struct Candidate { let status = IumrahJourneyBookingStatus("IN_TRIP") }
    let hasServerIdentity = true, journeyCandidate = Candidate()
    var id = "IUM-2099-ABCDEFG"
    var booking = Booking(id:"IUM-2099-ABCDEFG")
    var accessToken = String(repeating:"z", count:43)
}
struct BookingItineraryItem {
    struct Stamp { let date = now.addingTimeInterval(5400) }
    let bookingID = idOfTrip, id = "meeting", location = "JED", kind = "airport_pickup"
    let executionState = "confirmed", travelEvent = Stamp()
}
let idOfTrip = id
func fixture() -> IumrahFlightDetailResult {
    let fmt = ISO8601DateFormatter()
    let date = fmt.string(from:now.addingTimeInterval(-30))
    let fields = ["status":"EnRoute","updatedAt":date,
                  "arrivalEstimatedUTC":fmt.string(from:now.addingTimeInterval(7200))]
    let bytes = try! JSONSerialization.data(withJSONObject:fields)
    let detail = try! JSONDecoder().decode(IumrahFlightOperationalDetail.self,from:bytes)
    return .init(detail: detail,reason:nil,observedAt:date)
}
struct IumrahJourneyFlight: Equatable {
    struct Leg: Equatable { let destination = "JED", stops = 0, verifiedNumber = "AB123" }
    let leg = Leg(), id = "air", outbound = true
    let departureDate = now.addingTimeInterval(-3600), arrivalDate = now.addingTimeInterval(3600)
    static func all(_ trip: StoredBookingSession) -> [Self] { [Self()] }
    func fetch(force:Bool) async -> IumrahFlightDetailResult { fixture() }
}
@MainActor final class BookingStore {
    var pilotGuestDeadline:Date? = now.addingTimeInterval(1800)
    var journeyOperationalSession:StoredBookingSession? = StoredBookingSession()
    var itineraryObservedAt = [id:now], journeyVerifiedAt = [id:now]
    var itineraryOffline = Set<String>(), journeySyncState = IumrahJourneySyncState.current
    var travelOperationalResults = [id:["air":fixture()]]
    var refreshes = 0, reads = 0, writes = 0, disconnect = false
    func journeySnapshot(accountToken:String?) -> IumrahJourneySnapshot? {
        .init(actualBookingID:id, actualPhase:.travel,actualStatus:.phase(.travel),unavailableReason:nil,
              previewPhase:nil,syncState:journeySyncState,lastVerifiedAt:journeyVerifiedAt[id])
    }
    func journeySessions(accountToken:String?) -> [StoredBookingSession] { [StoredBookingSession()] }
    func canUseCareChat(for id:String) -> Bool { true }
    func careChatKey(for id:String) -> String { id }
    func cachedItinerary(for id:String,language:AppSettingsStore.Language) -> [BookingItineraryItem]? { [.init()] }
    func refreshJourneyStatuses() async { refreshes += 1; journeyVerifiedAt[id] = Date() }
    func loadItinerary(for id:String,language:AppSettingsStore.Language,force:Bool) async throws -> [BookingItineraryItem] {
        reads += 1
        if disconnect { IumrahConnectivityMonitor.shared.status = .offline }
        return [.init()]
    }
    func recordTravelFlight(id:String,flightID:String,result:IumrahFlightDetailResult) { writes += 1 }
}
@main struct Verify {
    @MainActor static func main() async {
        let store = BookingStore()
        let context = IumrahAITravelContext(bookings:store,account:.init(),settings:.init())
        let scope = context.scope(observer:false)!
        let advice = context.advice(scope)!
        let review = IumrahAITravelReview(scope:scope,reason:advice.reason)
        precondition(context.current(review) && context.scope(observer:true) == nil)
        for state in [IumrahConnectivityMonitor.Status.checking,.offline] {
            IumrahConnectivityMonitor.shared.status = state
            precondition(!context.current(review) && context.advice(scope) == nil)
            let result = await context.refresh(scope,force:true)
            precondition(!result && store.refreshes == 0 && store.reads == 0 && store.writes == 0)
        }
        IumrahConnectivityMonitor.shared.status = .online
        store.journeyOperationalSession?.id = "other"
        precondition(context.advice(scope) == nil)
        store.journeyOperationalSession = .init()
        store.journeyOperationalSession?.booking.id = "other"
        precondition(context.advice(scope) == nil)
        store.journeyOperationalSession = .init()
        store.journeyOperationalSession?.accessToken = String(repeating:"a", count:43)
        precondition(context.advice(scope) == nil)
        store.journeyOperationalSession = .init()
        store.pilotGuestDeadline = now
        precondition(context.scope(observer:false) == nil)
        store.pilotGuestDeadline = now.addingTimeInterval(900)
        store.disconnect = true
        let interrupted = await context.refresh(scope,force:true)
        precondition(!interrupted && store.reads == 1 && store.writes == 0)
        IumrahConnectivityMonitor.shared.status = .online
        store.disconnect = false
        let ok = await context.refresh(scope,force:true)
        precondition(ok && store.refreshes == 2 && store.reads == 2 && store.writes == 1)
        print("PASS transfer context: real Swift checks with synthetic stores, network state, grant, identity rollover, interrupted read, reconnect")
    }
}
"""
with TemporaryDirectory() as folder:
    probe = Path(folder) / "Verify.swift"
    probe.write_text(fixture)
    output = Path(folder) / "check"
    subprocess.run(["swiftc", "-swift-version", "5", "-parse-as-library", "-warnings-as-errors",
                    "-D", "IUMRAH_AI_PILOT", probe, src / "Core/IumrahJourneyState.swift",
                    src / "Core/IumrahFlightIntelligencePolicy.swift", travel / "IumrahAIPilotAccess.swift",
                    travel / "IumrahAITransferPolicy.swift", travel / "IumrahAITravelContext.swift",
                    "-o", output], check=True)
    subprocess.run([output], check=True, timeout=10)
