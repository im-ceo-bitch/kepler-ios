#!/usr/bin/env python3
"""Compile the production trip refresh methods with counted, offline service responses."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
store = (root / 'Sources/State/BookingStore.swift').read_text()
models = (root / 'Sources/Models/BookingModels.swift').read_text()
accounts = (root / 'Sources/Models/IumrahAccountModels.swift').read_text()


def declaration(source, marker):
    start = source.index(marker)
    end = source.index('{', start) + 1
    depth = 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end] + '\n'


def section(first, last):
    begin = store.index(first)
    return store[begin:store.index(last, begin)]


types = (
    'RemoteBooking BookingPilgrimProfile BookingInputRecord BookingTravelers '
    'BookingRoute BookingStay BookingHotelNames BookingCustomization ClientTripSnapshot '
    'StoredBookingSession BookingStatusHistoryEntry BookingGuideSnapshot ClientBookingAssignment '
    'ClientTripResponse'
)
swift = r'''
import Foundation
struct BookingGeneratorTrace: Codable, Hashable {}
struct BookingHotelSelectionSnapshot: Codable, Hashable {}
struct FlightOffer: Codable, Hashable {}
struct ClientESIMProfile: Decodable {}
enum TransferVehicleKind: String, Codable, Hashable { case car }
enum HotelSelectionRole { case makkah, madinah }
enum APIError: Error { case invalidResponse, status(Int), server(Int, String) }
'''
swift += ''.join(declaration(models, 'struct ' + name + ':') for name in types.split())
swift += declaration(accounts, 'struct IumrahAccountTripDetailResponse:')
swift += declaration(store, 'enum IumrahAccountTripsRestoreState:')
swift += r'''
@MainActor final class OfflineAPI {
    var lists = 0, details = 0, guests = 0, writes = 0, status = 0, registrations = 0
    var failDetails = false
    var onDetail: (() -> Void)?
    var tripStatus = "PAID"
    var listed = ["a"]
    func snapshot(_ id: String) throws -> ClientTripSnapshot {
        let fields: [String: Any] = ["tripID": "t", "bookingID": id, "status": tripStatus, "bookingNumber": 123, "pilgrimID": "42"]
        return try JSONDecoder().decode(ClientTripSnapshot.self, from: JSONSerialization.data(withJSONObject: fields))
    }
    func booking(_ id: String) throws -> RemoteBooking {
        let fields: [String: Any] = ["id": id, "status": tripStatus, "planId": "test",
            "totalUsd": 42, "perPilgrimUsd": 42,
            "input": ["startDate":"2026-11-24", "endDate":"2026-11-30", "from":"Tashkent",
                      "originCode":"TAS", "arrivalAirportCode":"MED", "includeMadinah":false,
                      "travelers":["adults":1,"children":0,"infants":0,"rooms":1]],
            "route": ["originCode":"TAS", "outboundDestination":"MED", "returnOrigin":"JED"],
            "stay": ["totalDays":7,"totalNights":6,"makkahCheckIn":"2026-11-24",
                     "makkahCheckOut":"2026-11-30","makkahNights":6],
            "hotelNames": ["makkah":"A","madinah":""], "flight":"TAS",
            "createdAt":"2026-11-17T00:00:00Z", "updatedAt":"2026-11-17T00:00:00Z",
            "pilgrimProfile": ["firstName":"Test","lastName":"Person","telegram":"","whatsapp":""]]
        return try JSONDecoder().decode(RemoteBooking.self, from: JSONSerialization.data(withJSONObject: fields))
    }
    func trips(token: String) async throws -> [ClientTripSnapshot] {
        lists += 1
        try await Task.sleep(for: .milliseconds(15))
        return try listed.map(snapshot)
    }
    func tripDetail(bookingID: String, token: String) async throws -> IumrahAccountTripDetailResponse {
        details += 1
        onDetail?()
        if failDetails { throw APIError.status(503) }
        return try .init(ok:true, trip:snapshot(bookingID), booking:booking(bookingID),
                         assignment:nil, esims:nil, statusHistory:nil)
    }
    func fetchBooking(id: String, accessToken: String) async throws -> RemoteBooking {
        guests += 1
        return try booking(id)
    }
    func syncBookingProfile(id: String, accessToken: String, profile: BookingPilgrimProfile) async throws -> ClientTripResponse {
        writes += 1
        return try .init(ok:true, trip:snapshot(id), assignment:nil, esims:nil, statusHistory:nil)
    }
    func fetchOperationalTrip(id: String, headers: [String:String]) async throws -> ClientTripResponse {
        status += 1
        return try .init(ok:true, trip:snapshot(id), assignment:nil, esims:nil, statusHistory:nil)
    }
    func register(deviceToken: String, bookingID: String, headers: [String:String], locale: String) async throws -> Bool? {
        registrations += 1
        try await Task.sleep(for: .milliseconds(10))
        return true
    }
}

@MainActor final class BookingStore {
    let accountService = OfflineAPI()
    var bookingService: OfflineAPI { accountService }
    var clientPushService: OfflineAPI { accountService }
    var accountToken: String? = "token"
    var careAccountOwner: String? = "42"
    var bookingScopeGeneration = UUID()
    var sessions: [StoredBookingSession] = []
    var journeyScopedSessions: [StoredBookingSession] { sessions }
    var journeyVerifiedAt = [String: Date]()
    var journeyAccountVerifiedIDs = Set<String>()
    var journeyAccountListLoaded = false
    var journeySyncState = IumrahJourneySyncState.notRequested
    var accountTripsRestoreState = IumrahAccountTripsRestoreState.notRequested
    var pushRegistrationReady: Bool?
    var pushRegistrationError: String?
    func persist() {}
    func reconcileJourneySelection() {}
    func purgeLocalBooking(id: String) { sessions.removeAll { $0.id == id } }
    func commitPricingReportWithRetry(id: String, accessToken: String, quoteProof: String) async -> Bool { true }
    func hydrateHotelSelectionIfNeeded(bookingID: String, role: HotelSelectionRole) async {}
    func mergeRemoteHotelSelection(_ value: BookingHotelSelectionSnapshot?, into: inout BookingHotelSelectionSnapshot?) {}
    func isAuthorizationFailure(_ error: Error) -> Bool { false }
    func isRemoteMissing(code: Int, message: String) -> Bool { false }
'''
swift += section('private var journeyRefreshTask:', '/// Keep the journey context')
swift += section('private enum JourneyRefreshKind', 'func setAccountToken(')
swift += section('func restoreAccountTrips(', 'func recordVerifiedContact(')
swift += section('private func mergeRemoteBooking(', 'private func hydrateHotelSelectionIfNeeded(')
swift += section('private func missingProfile(', 'private func upsert(')
swift += section('struct SubscriptionCredential:', 'func syncHotelSelectionIfNeeded(')
swift += declaration(store, 'private func pushHeaderCandidates(')
swift += r'''
}
@main struct RefreshTests {
    @MainActor static func main() async throws {
        let store = BookingStore(), api = store.accountService
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<20 { group.addTask { await store.refreshTrips() } }
        }
        precondition(api.lists == 1 && api.details == 1 && store.sessions.count == 1)
        // Handles both legacy guide-only assignments and explicit removal of trip contacts.
        var session = store.sessions[0]
        let team = try JSONDecoder().decode(ClientBookingAssignment.self, from: Data(#"""
        {"guide":{"id":"g","displayName":"Guide","roleTitle":"","phoneUZ":"","phoneSA":"+12025550123",
                  "telegram":"","whatsapp":"","bio":""},
         "driver":{"displayName":"Driver","phone":"+12025550124"},"agency":{"telegram":"@agency"}}
        """#.utf8))
        session.replaceTeam(team)
        session.mergeOperationalTrip(try api.snapshot("a"))
        precondition(session.guide?.id == "g" && session.driver?.phone == "+12025550124" && session.agency?.telegram == "@agency")
        let saved = try JSONEncoder().encode(session)
        let restored = try JSONDecoder().decode(StoredBookingSession.self, from: saved)
        precondition(restored.driver == session.driver && restored.agency == session.agency)
        let partial = try JSONDecoder().decode(ClientBookingAssignment.self,
            from: Data(#"{"driver":"pending","agency":{"phone":12345678}}"#.utf8))
        precondition(partial.driver == nil && partial.agency == nil)
        session.replaceTeam(.init(guide: team.guide))
        precondition(session.guide != nil && session.driver == nil && session.agency == nil)
        session.replaceTeam(nil)
        precondition(session.guide == nil && session.driver == nil && session.agency == nil)
        print("PASS legacy, partial, redacted and cleared team assignments")

        print("PASS 20 concurrent refresh callers share one account list and one detail")
        await store.refreshJourneyStatuses(restoringAccount:true)
        precondition(api.lists == 2 && api.details == 2 && api.writes == 0)
        print("PASS foreground reconciliation reads each resource once")
        api.tripStatus = "COMPLETED"
        await store.refreshJourneyStatuses()
        await store.refreshJourneyStatuses()
        precondition(api.details == 3 && store.sessions[0].operationStatus == "COMPLETED")
        print("PASS live statuses refresh without polling completed trips")
        api.tripStatus = "PAID"
        var guest = try StoredBookingSession(id:"guest", accessToken:"proof", booking:api.booking("guest"),
            travelerName:nil, telegram:nil, whatsapp:nil, outboundFlight:nil, inboundFlight:nil, hotelSelection:nil)
        guest.mergeOperationalTrip(try api.snapshot("guest"))
        store.sessions.append(guest)
        await store.refreshTrips()
        precondition(api.guests == 1 && api.status == 1 && api.writes == 0 && api.details == 4)
        print("PASS unlisted guest trip remains available without a redundant profile write")
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<20 { group.addTask { await store.syncPushSubscriptions(deviceToken:"d", locale:"en") } }
        }
        precondition(api.registrations == 2 && store.pushRegistrationReady == true)
        print("PASS 20 simultaneous push callers register each booking once")
        let before = store.sessions
        api.failDetails = true
        await store.refreshTrips()
        precondition(store.accountTripsRestoreState == .failed && store.sessions == before && api.details == 5)
        print("PASS failed account detail preserves the last valid snapshot")
        let changed = BookingStore()
        changed.accountService.onDetail = {
            changed.accountToken = "different"
            changed.bookingScopeGeneration = UUID()
        }
        await changed.refreshTrips()
        changed.accountService.onDetail = nil
        precondition(changed.sessions.isEmpty && changed.journeyVerifiedAt.isEmpty)
        print("PASS late responses cannot populate another account")
        let reassigned = BookingStore()
        await reassigned.refreshTrips()
        precondition(reassigned.sessions.count == 1)
        reassigned.accountService.onDetail = { reassigned.sessions[0].replaceTeam(team) }
        await reassigned.refreshTrips()
        reassigned.accountService.onDetail = nil
        precondition(reassigned.sessions[0].driver == team.driver && reassigned.sessions[0].guide == team.guide)
        await reassigned.refreshTrips()
        precondition(reassigned.sessions[0].driver == nil && reassigned.sessions[0].guide == nil)
        print("PASS stale response ignored during reassignment and next authorized removal applied")
    }
}
'''
with tempfile.TemporaryDirectory() as temp:
    program = Path(temp) / 'RefreshTests.swift'
    program.write_text(swift)
    executable = Path(temp) / 'refresh'
    subprocess.run(['swiftc', '-parse-as-library', root / 'Sources/Core/IumrahJourneyState.swift',
                    root / 'Sources/Core/IumrahSeamlessBookingPolicy.swift', program, '-o', executable], check=True)
    subprocess.run([executable], check=True)
