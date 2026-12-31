#!/usr/bin/env python3
"""Compile the actual BookingStore read / hotel reconciliation methods against a deterministic transport."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
store = (root / 'Sources/State/BookingStore.swift').read_text()

def extract(start, end):
    i = store.index(start)
    return store[i:store.index(end, i)]

# Views are intentionally outside this Foundation-only test. No live bookings or API calls.
test = r'''
import Foundation
enum APIError: Error { case status(Int), server(Int,String), missingBookingToken, invalidResponse }
enum AppSettingsStore { enum Language { case english, russian } }
struct BookingItineraryItem { let bookingID: String }
enum HotelSelectionRole: Hashable { case makkah, madinah }
struct BookingHotelSelectionSnapshot: Equatable {
    let hotelId: String
    var roomId: String? = nil
    var roomCategory: String? = nil
}
struct StoredBookingSession {
    struct Booking {
        struct Input { var startDate = "A", endDate = "B" }
        var input = Input()
        var hotelSelection: BookingHotelSelectionSnapshot?
        var madinahHotelSelection: BookingHotelSelectionSnapshot?
    }
    struct Candidate {
        struct Status { enum Phase { case travel }; let phase = Phase.travel }
        let status = Status()
    }
    let id = "trip"
    var accessToken = "owner-A", effectiveStatus = "IN_TRIP"
    var booking = Booking()
    let journeyCandidate = Candidate()
    var hotelSelection: BookingHotelSelectionSnapshot? = .init(hotelId: "M")
    var madinahHotelSelection: BookingHotelSelectionSnapshot?
}
enum IumrahTravelWalletVault {
    struct Snapshot { let items: [BookingItineraryItem]; let observedAt: Date }
    static func saveTravelSnapshot(_ snapshot: Snapshot, scope: String) throws {}
    static func travelSnapshot(scope: String) throws -> Snapshot { throw APIError.invalidResponse }
    static func revoke(scope: String) {}
}
@MainActor final class Transport {
    var calls = 0, writes = 0
    var failure: APIError?
    var accepted = true
    struct Receipt { let ok: Bool? }
    func fetchItinerary(id: String, headers: [String:String], language: AppSettingsStore.Language) async throws -> [BookingItineraryItem] {
        calls += 1
        try await Task.sleep(for: .milliseconds(12))
        if let failure { throw failure }
        return [.init(bookingID: id)]
    }
    func updateHotelSelection(id: String, headers: [String:String], role: HotelSelectionRole, snapshot: BookingHotelSelectionSnapshot) async throws -> Receipt {
        writes += 1
        try await Task.sleep(for: .milliseconds(10))
        return .init(ok: accepted)
    }
}
@MainActor final class Store {
    var session = StoredBookingSession()
    var bookingScopeGeneration = UUID()
    var bookingService = Transport()
    var itineraries: [String:[BookingItineraryItem]] = [:]
    var itineraryObservedAt: [String:Date] = [:]
    var itineraryOffline = Set<String>()
    var travelContext = [String:Int](), travelContextObservedAt = [String:Int]()
    var travelOperationalResults = [String:Int](), travelSelections = [String:Int](), travelPersonalEvents = [String:Int]()
    func booking(id: String) -> StoredBookingSession? { id == session.id ? session : nil }
    func travelStorageScope(_ booking: StoredBookingSession) -> String? { nil }
    func clientHeaders(for booking: StoredBookingSession) -> [String:String] { ["x-booking-token": booking.accessToken] }
    func performWithClientAuthorization<T>(for booking: StoredBookingSession, operation: ([String:String]) async throws -> T) async throws -> (T, Bool) {
        (try await operation(clientHeaders(for: booking)), true)
    }
'''
test += extract('    private struct ItineraryScope:', '    @Published private(set) var itineraries:')
test += extract('    private func itineraryScope(for', '    private struct ChatCacheSnapshot:')
test += extract('    private func isAuthorizationFailure(', '    func canOpenBookingFromPush(')
test += extract('    private struct HotelSelectionKey:', '    func updateHotelSelection(')
test += extract('    private func syncHotelSelectionIfNeeded(', '    func deleteBooking(')
test += r'''
}
@main enum Test {
    @MainActor static func main() async throws {
        let store = Store()
        let transport = store.bookingService
        @Sendable func read(_ force: Bool = false) async throws -> [BookingItineraryItem] {
            try await store.loadItinerary(for: "trip", language: .english, force: force)
        }
        _ = try await read()
        for _ in 0..<20 { _ = try await read() }
        precondition(transport.calls == 1)
        print("PASS: initial schedule read + 20 identical returns = 1 transport call")
        async let first = read(true)
        async let second = read(true)
        _ = try await (first, second)
        precondition(transport.calls == 2)
        print("PASS: simultaneous explicit refreshes join a single in-flight request")
        transport.failure = .status(503)
        do { _ = try await read(true); fatalError("expected failure") } catch APIError.status(503) {}
        precondition(store.cachedItinerary(for: "trip", language: .english)?.count == 1)
        transport.failure = .status(403)
        do { _ = try await read(true); fatalError("expected denial") } catch APIError.status(403) {}
        precondition(store.cachedItinerary(for: "trip", language: .english) == nil)
        print("PASS: transient error preserves the last schedule, revoked access purges it")
        transport.failure = nil
        _ = try await read()
        precondition(store.cachedItinerary(for: "trip", language: .russian) == nil)
        store.session.effectiveStatus = "COMPLETED"
        precondition(store.cachedItinerary(for: "trip", language: .english) == nil)
        let calls = transport.calls
        let pending = Task { try await read() }
        while transport.calls == calls { await Task.yield() }
        store.bookingScopeGeneration = UUID()
        do { _ = try await pending.value; fatalError("stale schedule") } catch is CancellationError {}
        precondition(store.cachedItinerary(for: "trip", language: .english) == nil)
        _ = try await read()
        store.session.accessToken = "owner-B"
        precondition(store.cachedItinerary(for: "trip", language: .english) == nil)
        print("PASS: language, status, late response and booking proof isolated")
        async let updateA: Void = store.syncHotelSelectionIfNeeded(bookingID: "trip")
        async let updateB: Void = store.syncHotelSelectionIfNeeded(bookingID: "trip")
        _ = await (updateA, updateB)
        for _ in 0..<20 { await store.syncHotelSelectionIfNeeded(bookingID: "trip") }
        precondition(transport.writes == 1)
        store.session.hotelSelection?.roomId = "another-room"
        transport.accepted = false
        await store.syncHotelSelectionIfNeeded(bookingID: "trip")
        transport.accepted = true
        await store.syncHotelSelectionIfNeeded(bookingID: "trip")
        await store.syncHotelSelectionIfNeeded(bookingID: "trip")
        precondition(transport.writes == 3)
        print("PASS: confirmed selections do not replay, changed selections and failed writes recover")
    }
}
'''
with tempfile.TemporaryDirectory() as directory:
    swift_file = Path(directory) / 'Trips.swift'
    swift_file.write_text(test)
    binary = Path(directory) / 'trips'
    subprocess.run(['swiftc', '-swift-version', '5', '-parse-as-library', str(swift_file), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True, timeout=10)
