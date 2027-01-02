#!/usr/bin/env python3
"""Exercise real iOS wire models and BookingStore pilot code with Swift on Linux.
Optional first argument is a captured JSON body from /v1/booking/status.
"""
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone

SOURCE = Path(__file__).resolve().parents[1] / "Sources"
TRIP = SOURCE / "Intelligence/Travel/AITripRecord05.swift"
CORE = [SOURCE / "Core" / (n + ".swift") for n in ("IumrahJourneyState", "IumrahFlightIntelligencePolicy")]


def models():
    """Extract Swift declarations verbatim, omitting one unrelated UI initializer."""
    def extract(filename, name):
        src = (SOURCE / "Models" / (filename + ".swift")).read_text()
        result = re.search(r"(?ms)^(?:indirect )?(?:enum|struct) " + name + r"\b.*?^\}", src)
        assert result, name
        return result.group()

    names = """RemoteBooking ClientTripSnapshot BookingInputRecord BookingTravelers BookingRoute
        BookingStay BookingHotelNames BookingPilgrimProfile BookingCustomization BookingGeneratorTrace
        BookingGeneratorFlightSnapshot BookingGeneratorFlightSegmentSnapshot BookingGeneratorHotelSnapshot
        BookingNuiteeRoomSelection BookingMealBundlePayload""".split()
    parts = ["import Foundation"] + [extract("BookingModels", name) for name in names]
    parts += [extract("LocalJourneySelection", "HotelMealChoices"), extract("HotelModels", "IumrahRoomCategory")]
    parts += [extract("HotelModels", "BookingHotelSelectionSnapshot").split("\n    init(", 1)[0] + "\n}"]
    return "\n\n".join(parts) + "\n"


def synthetic():
    now = int(time.time())
    seen = datetime.fromtimestamp(now, tz=timezone.utc).isoformat().replace("+00:00", "Z")
    booking_id, start, end = "IUM-2099-ABCDEFG", "2099-01-01", "2099-01-06"
    quote_id = "00000000-0000-4000-8000-000000000004"
    booking = dict(
        id=booking_id, status="AVAILABILITY_CHECK", planId="pilot", totalUsd=200, perPilgrimUsd=100,
        flight="DM101", createdAt=seen, updatedAt=seen, hotelNames=dict(makkah="Demo", madinah=""),
        input=dict(startDate=start, endDate=end, **{"from": "TAS"}, originCode="TAS", arrivalAirportCode="JED",
                   includeMadinah=False, travelers=dict(adults=2, children=0, infants=0, rooms=1)),
        route=dict(originCode="TAS", outboundDestination="JED", returnOrigin="JED"),
        stay=dict(totalDays=6, totalNights=5, makkahNights=5, makkahCheckIn=start, makkahCheckOut=end),
        generatorTrace=dict(quoteId=quote_id,
                            outbound=dict(airline="Demo", flightNumbers="DM101", origin="TAS", destination="JED",
                                          departureAt=seen, arrivalAt=seen, source="pilot"),
                            makkahHotel=dict(hotelId="demo", hotelName="Demo", city="Makkah")))
    return dict(v=1, sandbox=True, state="booked", requestId="00000000-0000-4000-8000-000000000001",
                draftId="00000000-0000-4000-8000-000000000002", receiptId="00000000-0000-4000-8000-000000000003",
                revision=1, offerId="demo", quoteId=quote_id, currency="USD", totalCents=20000,
                perPersonCents=10000, bookingID=booking_id, booking=booking, observedAt=seen, pilotExpiresAt=now+3600,
                trip=dict(bookingID=booking_id, tripID="demo", bookingNumber=1, bookingDisplayNumber="#0001",
                          status="availability_check", startDate=start, endDate=end))


def store():
    src = (SOURCE / "State/BookingStore.swift").read_text()
    code = src.split("// MARK: - Paired device reservations", 1)[1].split("// End paired device reservations.", 1)[0]
    assert not any(k in code for k in ("StoredBookingSession(", "sessions.append", "sessions =", "UserDefaults",
                                       "chatService", "persist()", "AppStorage(", "openBooking(", "openChat("))
    return r"""
import Foundation
@propertyWrapper struct Published<T> { var wrappedValue: T }
@MainActor struct IumrahAIStorage {
    let scope: String
    static var current: AIGrant?
    func load() throws -> AIGrant? { Self.current }
}
@MainActor final class AppChromeStore {
    var care: Bool?
    func openAIPilotSection05(care: Bool) { self.care = care }
}
@MainActor final class IumrahAIConnection {
    static let shared = IumrahAIConnection()
    var rows: [AITripRecord05] = []
    var fail: String?
    var lists = 0, statuses = 0
    var pending = 0, peak = 0
    func snapshot() async throws -> [AITripRecord05] {
        pending += 1
        peak = max(peak, pending)
        defer { pending -= 1 }
        let old = rows
        let error = fail
        // A cancelled response may still arrive.
        try? await Task.sleep(for: .milliseconds(40))
        if let error { throw AIFailure(error) }
        return old
    }
    func bookingStatus(id: String, grant: AIGrant) async throws -> AITripRecord05 {
        statuses += 1
        return try await snapshot()[0]
    }
    func bookingList(grant: AIGrant) async throws -> [AITripRecord05] {
        lists += 1
        return try await snapshot()
    }
}
@MainActor final class BookingStore {
    struct Presentation { var isPreview = false }
    struct Snapshot { var presentation = Presentation() }
    var journeySnapshot = Snapshot()
    var sessions: [RemoteBooking] = []
""" + code + "\n}\n"


MAIN = r"""
import Foundation
@main struct Exercise {
    @MainActor static func main() async throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let decoder = JSONDecoder()
        let payload = try decoder.decode(AITripRecord05.self, from: data)
        let observed = IumrahFlightIntelligencePolicy.date(payload.observedAt)!
        precondition(payload.isValid(at: observed))
        precondition(!payload.isValid(at: Date(timeIntervalSince1970: Double(payload.pilotExpiresAt))))
        precondition(payload.id == payload.booking.id && payload.trip.bookingID == payload.id)
        if let label = payload.trip.bookingDisplayNumber { precondition(payload.numberLabel == label) }
        if CommandLine.arguments.count > 2 {
            let actual = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
            let record = try decoder.decode(AITripRecord05.self, from: actual)
            precondition(record.isValid(at: IumrahFlightIntelligencePolicy.date(record.observedAt)!))
            precondition(record.trip.bookingDisplayNumber == record.numberLabel)
            print("PASS 05 captured gateway body decoded through RemoteBooking and ClientTripSnapshot")
        }
        let source = try JSONSerialization.jsonObject(with: data) as! [String:Any]
        func modified(_ key: String, _ value: Any, in parent: String? = nil) throws -> AITripRecord05 {
            var dict = source
            if let parent {
                var section = dict[parent] as! [String:Any]
                section[key] = value
                dict[parent] = section
            } else { dict[key] = value }
            return try decoder.decode(AITripRecord05.self, from: JSONSerialization.data(withJSONObject: dict))
        }
        for bad in try [modified("sandbox", false), modified("state", "pending"), modified("bookingID", "another"),
                        modified("bookingID", "other", in: "trip"), modified("bookingNumber", 0, in: "trip"),
                        modified("status", "NEW", in: "booking"), modified("bookingDisplayNumber", "#9999", in: "trip"),
                        modified("flight", "DM101\nDM102", in: "booking"),
                        modified("status", "PAYMENT_PENDING", in: "booking"), modified("status", "unknown", in: "trip"),
                        modified("startDate", "2098-01-01", in: "trip"), modified("quoteId", "other"),
                        modified("currency", "EUR"), modified("totalCents", 1), modified("perPersonCents", Int.max),
                        modified("pilotExpiresAt", payload.pilotExpiresAt+100), modified("observedAt", "bad")] {
            precondition(!bad.isValid())
        }
        let store = BookingStore(), nav = AppChromeStore(), service = IumrahAIConnection.shared
        let owner = IumrahAIStorage(scope: "guest")
        let grant = AIGrant(token: String(repeating: "a", count: 43), expiresAt: payload.pilotExpiresAt)
        let other = AIGrant(token: String(repeating: "b", count: 43), expiresAt: payload.pilotExpiresAt)
        store.bindAITrips(owner)
        IumrahAIStorage.current = grant
        func install(_ row: AITripRecord05, scope: String = "guest", proof: AIGrant) -> Bool {
            do { try store.installAITrip(row, scope: scope, grant: proof); return true }
            catch { return false }
        }
        precondition(!install(payload, scope: "other", proof: grant))
        precondition(!install(payload, proof: other))
        store.journeySnapshot.presentation.isPreview = true
        precondition(!install(payload, proof: grant))
        store.journeySnapshot.presentation.isPreview = false
        store.sessions = [payload.booking]
        precondition(!install(payload, proof: grant))
        store.sessions = []
        precondition(install(payload, proof: grant) && install(payload, proof: grant))
        precondition(store.aiTrips05 == [payload] && store.sessions.isEmpty)
        let mismatch = try modified("offerId", "different")
        precondition(!install(mismatch, proof: grant))
        precondition(!store.openAITrip(id: "other", chrome: nav))
        precondition(store.openAITrip(id: payload.id, chrome: nav) && nav.care == false)
        precondition(store.takeAITripNavigation05(care: true) == nil)
        precondition(store.takeAITripNavigation05(care: false)?.id == payload.id)
        precondition(store.takeAITripNavigation05(care: false) == nil)
        precondition(store.openAICare(id: payload.id, chrome: nav) && nav.care == true)
        precondition(store.takeAITripNavigation05(care: true)?.id == payload.id)
        precondition(store.openAITrip(id: nil, chrome: nav))
        precondition(store.takeAITripNavigation05(care: false) != nil)
        store.clearAITrips(scope: "different")
        precondition(store.aiTrips05.count == 1)
        store.clearAITrips(scope: "guest")
        precondition(store.aiTrips05.isEmpty && store.aiNavigation05 == nil)
        service.rows = [payload]
        async let a = store.refreshAITrips05()
        async let b = store.refreshAITrips05()
        let ready = await (a, b)
        precondition(ready == (true, true) && service.lists == 1 && store.aiTrips05 == [payload])
        await store.refreshAITrips05()
        precondition(service.lists == 1)
        store.pauseAITrips05()
        precondition(store.aiTrips05 == [payload])
        await store.refreshAITrips05()
        precondition(service.lists == 2)
        async let c = store.refreshAITrips05(force: true)
        async let d = store.refreshAITrips05(id: payload.id)
        async let e = store.refreshAITrips05(id: payload.id)
        let checked = await (c, d, e)
        precondition(checked == (true, true, true) && service.peak == 1 && !store.aiLoading05)
        service.rows = [payload, payload]
        let duplicate = await store.refreshAITrips05(force: true)
        precondition(!duplicate && store.aiRetry05 && store.aiTrips05 == [payload])
        service.rows = []
        let delayed = Task { await store.refreshAITrips05(force: true) }
        while !store.aiLoading05 { await Task.yield() }
        precondition(install(payload, proof: grant))
        let stale = await delayed.value
        precondition(!stale && store.aiTrips05 == [payload])
        service.rows = [payload]
        let moved = Task { await store.refreshAITrips05(force: true) }
        while !store.aiLoading05 { await Task.yield() }
        store.bindAITrips(IumrahAIStorage(scope: "next"))
        let prior = await moved.value
        precondition(!prior && store.aiTrips05.isEmpty && !store.aiLoading05)
        store.bindAITrips(owner)
        await store.refreshAITrips05()
        IumrahAIStorage.current = other
        precondition(!store.openAICare(id: payload.id, chrome: nav) && store.aiTrips05.isEmpty)
        IumrahAIStorage.current = grant
        await store.refreshAITrips05()
        service.fail = "unavailable"
        let offline = await store.refreshAITrips05(id: payload.id)
        precondition(!offline && store.aiRetry05 && store.aiTrips05.count == 1)
        for code in ["missing", "changed", "expired", "disabled"] {
            service.fail = code
            await store.refreshAITrips05(id: payload.id)
            precondition(store.aiTrips05.isEmpty && !store.aiRetry05)
            service.fail = nil
            await store.refreshAITrips05(force: true)
        }
        service.fail = "unpaired"
        await store.refreshAITrips05(force: true)
        precondition(store.aiTrips05.isEmpty && store.aiNavigation05 == nil)
        let short = try modified("pilotExpiresAt", Int(Date().timeIntervalSince1970) + 1)
        precondition(install(short, proof: grant))
        try await Task.sleep(for: .milliseconds(1150))
        precondition(store.aiTrips05.isEmpty && store.sessions.isEmpty)
        print("PASS 05 Swift projection, scoped installation, restoration, coalescing, race, navigation, revocation and expiry")
    }
}
"""


def main():
    surface = (TRIP.parent / "AITripSurface05.swift").read_text()
    for path in (TRIP, TRIP.parent / "AITripSurface05.swift"):
        contents = path.read_text().strip()
        assert contents.startswith("#if IUMRAH_AI_PILOT") and contents.endswith("#endif")
    assert "IumrahAICareDraftEditor(" in surface and "openAICare(" in surface
    assert not any(needle in surface for needle in ("openURL", "BookingChatView(", "UserDefaults",
                    ".send(", ".sendPhoto(", "checkout(", "StoredBookingSession", "URLSession"))
    assert "AITripDetail05(id: id, care: false)" in (SOURCE / "Views/Tabs/BookingsHomeView.swift").read_text()
    assert "AITripDetail05(id: id, care: true)" in (SOURCE / "Views/Tabs/CareHomeView.swift").read_text()
    assert "iumrah.pilot.access.ended" in (SOURCE / "Views/RootView.swift").read_text()
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        (work / "Models.swift").write_text(models())
        (work / "Store.swift").write_text(store())
        (work / "Exercise.swift").write_text(MAIN)
        binary = work / "trip"
        paths = [SOURCE / "Intelligence" / name for name in
                 ("Chat/IumrahAIJourney.swift", "Chat/IumrahAIProtocol.swift", "Catalog/IumrahAIHotel.swift")]
        subprocess.run(["swiftc", "-D", "IUMRAH_AI_PILOT", *CORE, *paths, TRIP, *work.glob("*.swift"),
                        "-o", binary], check=True)
        fixture = work / "fixture.json"
        fixture.write_text(json.dumps(synthetic()))
        subprocess.run([binary, fixture, *sys.argv[1:]], check=True, timeout=30)


if __name__ == "__main__":
    main()
