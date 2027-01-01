import Foundation

/// Read one authenticated grant, even if Home grouped two members and deduplicated
/// their events. No booking lookup, inferred prices or neighboring permissions.
struct FamilyTripSummary {
    struct Route: Equatable {
        let origin: String
        let destination: String
        let returnOrigin: String

        init?(_ codes: [String]?) {
            // The third airport is where the traveler flies back FROM. It is
            // not a connection or a guarantee of a transfer between airports.
            guard let codes, codes.count == 3, codes.allSatisfy(Self.airport) else { return nil }
            origin = codes[0]
            destination = codes[1]
            returnOrigin = codes[2]
        }

        static func airport(_ code: String) -> Bool {
            code.utf8.count == 3 && code.utf8.allSatisfy { (65...90).contains($0) }
        }
    }

    let member: FamilyHomePerson
    let route: Route?
    let flights: [FamilySharedDetails.Flight]
    let hotels: [FamilySharedDetails.Hotel]
    let transfers: [String]
    let guide: Bool?
    let extras: [String]
    let totalCents: Int?
    let amounts: [FamilySharedDetails.Cost]
    let urgent: [FamilyHomeEvent]
    let upcoming: [FamilyHomeEvent]
    let recent: [FamilyHomeEvent]

    var item: FamilyAccessItem { member.item }
    var active: Bool { item.state == "active" }

    init?(_ recipient: FamilyAccessItem, now: Date = .now, observerZone: TimeZone = .current) {
        guard !recipient.paused, recipient.state == "active" || recipient.state == "completed" else { return nil }
        let feed = FamilyHomePolicy.snapshot([recipient], now: now, observerZone: observerZone)
        guard let person = feed.person(id: recipient.id) else { return nil }

        member = person
        let data = person.item.details
        let airports = Route(data?.route)
        route = airports
        flights = (data?.flights ?? []).compactMap { leg in
            var flight = leg
            if let origin = leg.origin, !Route.airport(origin) { flight.origin = nil }
            if let destination = leg.destination, !Route.airport(destination) { flight.destination = nil }
            guard flight.number != nil || flight.airline != nil || flight.departureAt != nil ||
                    flight.arrivalAt != nil || (flight.origin != nil && flight.destination != nil) ||
                    (flight.status != nil && flight.updatedAt != nil) else { return nil }
            return flight
        }
        let stays = (data?.hotels ?? []).map { stay in
            var hotel = stay
            if let nights = stay.nights, !(1...120).contains(nights) { hotel.nights = nil }
            return hotel
        }
        if airports?.destination == "MED" {
            hotels = stays.filter { $0.city == "madinah" } + stays.filter { $0.city == "makkah" }
        } else {
            hotels = stays
        }
        transfers = data?.transfers ?? []
        guide = data?.guide
        extras = data?.extras ?? []
        totalCents = data?.totalCents
        // Show only the authorized rows, with no inferred subtotal, remainder,
        // ratios, unit costs or estimate of the observer's future price.
        let lines = data?.breakdown ?? []
        let unique = Set(lines.map(\.code)).count == lines.count
        amounts = unique ? lines : []
        urgent = feed.help
        upcoming = feed.upcoming
        recent = feed.recent
    }

    static func date(_ text: String?) -> Date? {
        guard let text, text.utf8.count <= 48 else { return nil }
        return (try? Date(text, strategy: .iso8601)) ??
            (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }
}
