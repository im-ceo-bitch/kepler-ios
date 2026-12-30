#!/usr/bin/env python3
"""Run production guest editing, occupancy and room repricing with a local supplier."""
from pathlib import Path
import subprocess
import tempfile

sources = Path(__file__).resolve().parents[1] / "Sources"


def read(name):
    return (sources / name).read_text()


def section(text, start, stop):
    begin = text.index(start)
    return text[begin:text.index(stop, begin)]


store = read("State/JourneyStore.swift")
local = read("Models/LocalJourneySelection.swift")
models = read("Models/NuiteeHotelModels.swift")
scope = read("Services/NuiteeRateSnapshotStore.swift")
guest = read("Views/Package/TripSummarySupport.swift")

production = [
    section(models, "struct NuiteeHotel:", "struct NuiteeHotelListEnvelope:"),
    section(models, "struct NuiteeCancellationDeadline:", "struct NuiteeSelectedStay:"),
    local[local.index("struct HotelMealChoices:"):],
    section(local, "struct LocalJourneyRoom:", "struct LocalJourneyPriceLine:"),
    section(local, "extension LocalJourneyRoom {", "    var bookingSelection:") + "}",
    section(scope, "struct NuiteeRateScope:", "struct NuiteeRateSnapshot {"),
    read("Models/ConfiguratorRepricingPolicy.swift"),
    section(guest, "struct TripSummaryGuestDraft {", "@MainActor\nfinal class TripSummaryEditSession"),
    "@MainActor extension JourneyStore {",
    section(store, "    func applyTripSummaryGuests(", "    func tripSummaryEditingCopy("),
    section(local, "    func repricePendingJourneyRooms(", "    func markLocalRoomsForReprice("),
    "}",
]

mock = r'''import Foundation
struct TripDraft: Equatable {
    var adults = 2, children = 0, infants = 0, rooms = 1
    var travelerCount: Int { adults + children + infants }
}
enum TransferVehicleKind { case carnival; var passengerCapacity: Int { 7 } }
@MainActor final class JourneyStore {
    var trip = TripDraft()
    var localJourneyRooms: [String: LocalJourneyRoom] = [:]
    var tripSummaryChildAges: [Int] = []
    var tripSummaryRoomAlternatives: Set<String> = []
    var tripSummaryRevision: UInt64 = 0
    var usesLocalJourney = true
    var hotelPriceSnapshot: String?
    var selectedTransferVehicle: TransferVehicleKind? = .carnival
    var transferSelectionConfirmed = true
    var haramainTrainSelected = false, haramainAdultTickets = 2, haramainChildTickets = 0
    func invalidateTripSummaryQuote() { tripSummaryRevision &+= 1 }
    func cancelHotelPricePrefetch() {}
}

@MainActor struct NuiteeHotelService {
    static var calls = 0, forced = 0
    static var available = true, mismatchedChildren = false
    static var duringRequest: (() -> Void)?
    static func dateText(_ d: Date) -> String { String(d.timeIntervalSince1970) }
    func rates(hotelID: String, checkin: Date, checkout: Date, adults: Int,
               childrenAges: [Int] = [], language: String = "en", smartTimeout: Bool = false,
               forceRefresh: Bool = false, interactive: Bool = true) async throws -> NuiteeRatesEnvelope {
        Self.calls += 1
        if forceRefresh { Self.forced += 1 }
        Self.duringRequest?()
        var rates = [makeRate("wrong", "other", 99)]
        if Self.available {
            rates += [makeRate("fresh-\(adults)", "double", Double(adults * 100)),
                      makeRate("expensive", "double", 999)]
        }
        return .init(ok: true, sandbox: false, checkin: Self.dateText(checkin),
                     checkout: Self.dateText(checkout), adults: adults, rates: rates, cached: false,
                     hotelId: hotelID, children: Self.mismatchedChildren ? [] : childrenAges)
    }
}
func makeRate(_ offer: String, _ room: String, _ price: Double) -> NuiteeRoomRate {
    // The provider can change an ID while keeping an equivalent room name.
    // Deliberately use a different name as well for the wrong-category offer.
    .init(offerId: offer, roomId: room, roomName: room == "double" ? "Double" : "Suite",
          mealPlan: "Room only", price: price, currency: "USD", refundable: false,
          cancellationTag: "", cancellationDescription: "", cancellationDeadlines: [], chargeOnArrival: [])
}
'''

test = r'''
@main struct Check {
    @MainActor static func main() async throws {
        let j = JourneyStore()
        let date = Date(timeIntervalSince1970: 1_800_000_000), end = date.addingTimeInterval(86400)
        for city in ["makkah", "madinah"] {
            let key = city + ":0", id = "hotel-" + city
            let hotel = NuiteeHotel(id: id, name: "Hotel", city: city, address: nil, stars: 4,
                rating: nil, reviewCount: nil, coverImageURL: nil, previewImages: nil,
                latitude: nil, longitude: nil,
                minimumRate: .init(hotelId: id, price: 200, currency: "USD", offerId: nil))
            j.localJourneyRooms[key] = .init(id: key, city: city, hotel: hotel,
                rate: makeRate("original", "double", 200), checkin: date, checkout: end,
                adults: 2, childrenAges: [], meals: .init(breakfast: true))
        }

        var next = j.trip
        next.adults = 5
        j.applyTripSummaryGuests(next, ages: [])
        precondition(j.localJourneyRooms.count == 2 && j.localJourneyRooms.values.allSatisfy {
            $0.requiresRateRefresh == true && $0.adults == 5 && $0.hotel.minimumRate == nil && $0.rate.roomId == "double"
        })
        await j.repricePendingJourneyRooms()
        precondition(j.localJourneyRooms.values.allSatisfy {
            $0.requiresRateRefresh == false && $0.rate.offerId == "fresh-5" && $0.meals?.breakfast == true
        })

        var draft = TripSummaryGuestDraft(journey: j)
        draft.adults = 6
        next = draft.trip(from: j.trip)
        precondition(next.rooms == 2)
        j.applyTripSummaryGuests(next, ages: [])
        precondition(j.localJourneyRooms.count == 4 && j.localJourneyRooms.values.allSatisfy {
            $0.adults == 3 && $0.requiresRateRefresh == true
        })
        NuiteeHotelService.available = false
        await j.repricePendingJourneyRooms()
        precondition(j.localJourneyRooms.count == 4 && j.localJourneyRooms.values.allSatisfy {
            $0.requiresRateRefresh == true && $0.hotel.id == "hotel-" + $0.city && $0.rate.offerId == "fresh-5"
        })
        NuiteeHotelService.available = true
        await j.repricePendingJourneyRooms(forceRefresh: true)
        // Same occupancy for both rooms in each city should share one request per hotel.
        precondition(NuiteeHotelService.forced == 2 && NuiteeHotelService.calls == 6)
        precondition(j.localJourneyRooms.values.allSatisfy {
            $0.requiresRateRefresh == false && $0.rate.offerId == "fresh-3" && $0.meals?.breakfast == true
        })
        await j.repricePendingJourneyRooms()
        precondition(NuiteeHotelService.calls == 6)

        // Only the first room in each city changes occupancy. Neither a response
        // for the old party nor one from a previous revision may clear that flag.
        draft.ages = [8]
        j.applyTripSummaryGuests(draft.trip(from: j.trip), ages: draft.ages)
        NuiteeHotelService.mismatchedChildren = true
        await j.repricePendingJourneyRooms()
        precondition(j.localJourneyRooms.values.allSatisfy {
            $0.requiresRateRefresh == $0.id.hasSuffix(":0") && $0.childrenAges == ($0.id.hasSuffix(":0") ? [8] : [])
        })
        NuiteeHotelService.mismatchedChildren = false
        NuiteeHotelService.duringRequest = { j.invalidateTripSummaryQuote() }
        await j.repricePendingJourneyRooms()
        precondition(j.localJourneyRooms.values.filter { $0.requiresRateRefresh == true }.count == 2)
        NuiteeHotelService.duringRequest = nil
        await j.repricePendingJourneyRooms()
        precondition(j.localJourneyRooms.values.allSatisfy { $0.requiresRateRefresh == false })

        let encoded = try JSONEncoder().encode(j.localJourneyRooms["makkah:0"]!)
        var old = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        old.removeValue(forKey: "requiresRateRefresh")
        let decoded = try JSONDecoder().decode(LocalJourneyRoom.self, from: JSONSerialization.data(withJSONObject: old))
        precondition(decoded.requiresRateRefresh == nil)
        print("PASS: 2→5→6 guests, two rooms per city, meals, unavailable category, grouped force refresh, child scope, stale revision, legacy decoding")
    }
}
'''

with tempfile.TemporaryDirectory() as tmp:
    swift = Path(tmp) / "Check.swift"
    binary = Path(tmp) / "check"
    swift.write_text("\n".join([mock, *production, test]))
    subprocess.run(["swiftc", "-parse-as-library", str(swift), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
