import Foundation

@main
private enum FamilyTripSummarySmoke {
    static let now = try! Date("2031-03-02T09:00:00Z", strategy: .iso8601)
    static let ms = now.timeIntervalSince1970 * 1000
    static let zone = TimeZone(identifier: "Asia/Tashkent")!

    static func invitation(_ rights: Set<FamilyRight>, state: String = "active", member: String = "mom") -> FamilyAccessItem {
        let fixture = FamilySharedDetails(
            route: ["TAS", "MED", "JED"],
            flights: [.init(direction: "outbound", number: "HY333", airline: "Air",
                origin: "TAS", destination: "MED", departureAt: "2031-03-02T03:00:00Z",
                arrivalAt: "2031-03-02T08:30:00Z", status: "landed", updatedAt: "2031-03-02T08:35:00Z")],
            hotels: [.init(city: "makkah", name: "First", nights: 3),
                     .init(city: "madinah", name: "Second", nights: 2)],
            transfers: ["haramain", "vip", "other"], guide: false, extras: ["visa", "esim", "other"],
            totalCents: 876543,
            breakdown: [.init(code: "flights", amountCents: 10000), .init(code: "hotels", amountCents: 20000),
                        .init(code: "vip", amountCents: 9000)],
            events: [
                .init(kind: "landed", at: "2031-03-02T08:35:00Z", phase: "past", source: "carrier", leg: "outbound"),
                .init(kind: "checkIn", at: "2031-03-02T14:00:00+03:00", phase: "next", leg: "madinah")
            ],
            location: .init(latitude: 21, longitude: 39, accuracyMeters: 6, measuredAt: ms),
            signal: .init(kind: "help", at: ms))
        return FamilyAccessItem(id: member, state: state, addressed: true, sender: member, expiresAt: ms + 5000,
            match: nil, verificationCode: "123456", bookingID: "never-display", tripStatus: "IN_TRIP",
            startDate: "2031-03-01", endDate: "2031-03-07", maskedContact: "never-display",
            label: "never-display", validUntil: ms + 50000, details: fixture,
            policy: .init(rights: rights.union([.sharedTrip]), duration: .trip), version: 3, suspended: false,
            groupKey: String(repeating: "g", count: 32))
    }

    static func read(_ item: FamilyAccessItem) -> FamilyTripSummary? {
        FamilyTripSummary(item, now: now, observerZone: zone)
    }

    static func grants() {
        let sections: [FamilyRight] = [.route, .flights, .hotels, .guide, .transfers, .extras, .total, .breakdown]
        for mask in 0 ..< (1 << sections.count) {
            let enabled = Set(sections.enumerated().compactMap { (i, key) in (mask & (1 << i)) != 0 ? key : nil })
            let result = read(invitation(enabled))!
            precondition(result.item.bookingID == nil && result.item.maskedContact == nil && result.item.label == nil)
            precondition(result.item.verificationCode == nil && result.item.tripStatus == nil)
            precondition((result.route != nil) == enabled.contains(.route))
            precondition((result.item.startDate != nil) == enabled.contains(.route))
            precondition(!result.flights.isEmpty == enabled.contains(.flights))
            precondition(!result.hotels.isEmpty == enabled.contains(.hotels))
            if !enabled.contains(.route) {
                precondition(result.flights.allSatisfy { $0.departureAt == nil && $0.origin == nil && $0.destination == nil })
                precondition(result.hotels.allSatisfy { $0.nights == nil })
            }
            precondition(result.guide == (enabled.contains(.guide) ? false : nil))
            precondition(result.transfers == (enabled.contains(.transfers) ? ["haramain", "vip"] : []))
            precondition(result.extras == (enabled.contains(.extras) ? ["visa", "esim"] : []))
            precondition(result.totalCents == (enabled.contains(.total) ? 876543 : nil))
            let costs: [FamilyRight] = [.flights, .hotels]
            precondition(result.amounts.map(\.code) == costs.filter { enabled.contains(.breakdown) && enabled.contains($0) }.map(\.rawValue))
            precondition(result.urgent.isEmpty && result.upcoming.isEmpty && result.recent.isEmpty && result.member.point == nil)
        }
    }

    static func lifetime() {
        let full = Set(FamilyRight.allCases)
        let active = invitation(full)
        let summary = read(active)!
        precondition(summary.route?.returnOrigin == "JED" && summary.route?.destination == "MED")
        precondition(summary.hotels.map(\.city) == ["madinah", "makkah"])
        precondition(summary.recent.first?.source == .carrier && summary.upcoming.first?.source == .schedule)
        precondition(summary.urgent.first?.source == .personal && summary.member.point != nil)
        let other = invitation([.guide, .summary], member: "dad")
        let home = FamilyHomePolicy.snapshot([active, other], now: now)
        precondition(home.trips.count == 1)
        let dad = read(home.person(id: "dad")!.item)!
        precondition(dad.route == nil && dad.amounts.isEmpty && dad.member.point == nil)
        precondition(dad.hotels.isEmpty && dad.flights.isEmpty && dad.urgent.isEmpty && dad.recent.isEmpty)
        precondition(read(invitation([], state: "completed")) == nil)
        let finished = read(invitation(full, state: "completed"))!
        precondition(!finished.active && finished.item.access.allows(.summary))
        precondition(!finished.item.access.allows(.saveTemplate) && !finished.item.access.allows(.repeatTrip))
        precondition(finished.flights.first?.number == "HY333" && finished.flights.first?.status == nil)
        precondition(finished.flights.first?.departureAt == nil && finished.member.point == nil)
        precondition(finished.totalCents == nil && finished.amounts.isEmpty && finished.recent.isEmpty)
        precondition(finished.upcoming.isEmpty && finished.urgent.isEmpty && finished.item.deadline == nil)
        for state in ["pending", "issued", "revoked", "expired", "declined"] {
            precondition(read(invitation(full, state: state)) == nil)
        }
        var item = active
        item.suspended = true
        precondition(read(item) == nil)
        item = active
        item.validUntil = ms
        precondition(read(item) == nil)
        item = active
        item.details?.breakdown?.append(.init(code: "hotels", amountCents: 1))
        precondition(read(item)?.amounts.isEmpty == true)
    }

    static func localization() {
        precondition(AppSettingsStore.Language.allCases.count == 8)
        for language in AppSettingsStore.Language.allCases {
            let copy = FamilyObserverCopy(language: language)
            precondition(!copy.summaryCompanions.isEmpty && !copy.summaryReturnAirport.isEmpty && !copy.summaryPriceNote.isEmpty)
            precondition(!copy.summaryUSD(123_456).isEmpty && copy.summaryUSD(101) != copy.summaryUSD(102))
            precondition(copy.summaryFlightTime(now, airport: "MED", observerZone: zone).contains("\n"))
            precondition(!copy.summaryFlightTime(now, airport: "TAS", observerZone: zone).contains("\n"))
            precondition(copy.summaryFlightTime(now, airport: nil, observerZone: zone).contains(copy.yourTime))
            let extras = ["vip", "transfer", "haramain", "esim", "visa", "meals", "ziyaratMakkah", "ziyaratMadinah"]
            precondition(Set(extras.compactMap(copy.summaryService)).count == extras.count)
            precondition(copy.summaryService("UNKNOWN") == nil && copy.summaryFlightState("UNKNOWN") == nil)
            precondition(copy.summaryFlightState("landed") == copy.landed)
            for key in ["booking_return_flight", "booking_outbound_flight", "hotel_detail_nights_short", "city_makkah",
                        "city_madinah", "step_transfer"] {
                precondition(L10n.text(key, language) != key)
            }
        }
        precondition(FamilyTripSummary.date("2031-03-02T09:00:00.000Z") == now)
        precondition(FamilyTripSummary.date("2031-03-02T09:00:00Z") == now)
        precondition(FamilyTripSummary.date("2031-03-02") == nil)
    }

    static func main() {
        grants()
        lifetime()
        localization()
        print("PASS Family Trip Summary · 256 grants, single-member events, completed summary, 8 languages and dual clocks")
    }
}
