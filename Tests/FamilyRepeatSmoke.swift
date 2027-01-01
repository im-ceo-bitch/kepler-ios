import Foundation

@main enum FamilyRepeatSmoke {
    typealias Draft = FamilyRepeatDraft
    typealias Policy = FamilyRepeatPolicy
    typealias Row = CuratedFlightRecommendation
    static let now = Date(timeIntervalSince1970: 1_893_499_200)
    static func day(_ date: Date) -> String {
        IumrahDiscoveryPolicy.dayKey(date, timeZone: Draft.calendar.timeZone)
    }

    static func offer(_ id: String, _ draft: Draft, role: String = "complete",
                      shift: Int = 0, number: String = "HY333",
                      destination: String? = nil, stops: Int = 0) -> Row {
        let start = day(Draft.add(shift, to: draft.departure))
        let end = day(Draft.add(shift, to: draft.back))
        let out = Row.Leg(airline: "Uzbekistan Airways", flightNumber: number, airlineCode: "HY",
                          origin: draft.origin, destination: destination ?? draft.arrival,
                          departureAt: start + "T04:00:00Z", arrivalAt: start + "T10:00:00Z",
                          durationMinutes: 360, stops: stops, cabinClass: "economy")
        let back = Row.Leg(airline: "Uzbekistan Airways", flightNumber: "HY334", airlineCode: "HY",
                           origin: draft.returnAirport, destination: draft.origin,
                           departureAt: end + "T10:00:00Z", arrivalAt: end + "T16:00:00Z",
                           durationMinutes: 360, stops: 0, cabinClass: "economy")
        return Row(id: id, outboundDate: role == "return" ? end : start, inboundDate: role == "complete" ? end : nil,
                   cabinClass: "economy", airlineCodes: ["HY"], airlineNames: [out.airline],
                   flightNumbers: [number], observedAt: day(now), outbound: role == "return" ? back : out,
                   inbound: role == "complete" ? back : nil, nonstop: stops == 0, recommendationLabel: "",
                   offerType: nil, journeyRole: role)
    }

    static func main() throws {
        let decoder = JSONDecoder()
        let raw = """
        {"route":["TAS","JED","MED"],"nights":12,"flights":[{"direction":"outbound","number":"HY333",
        "airline":"Uzbekistan Airways","status":"landed","departureAt":"2028-10-12","passengers":["secret"]}],
        "hotels":[{"city":"makkah","name":"Safa Hotel","nights":7,"token":"secret"}],"transfers":["haramain","vip"],
        "extras":["meals"],"totalCents":998877,"price":2500,"bookingID":"secret","location":{"latitude":45},
        "documents":["secret"],"startDate":"2028-10-12","children":3,"adults":4}
        """
        let template = try decoder.decode(FamilyPackageTemplate.self, from: Data(raw.utf8))
        let serialized = String(decoding: try JSONEncoder().encode(template), as: UTF8.self)
        for forbidden in ["secret", "status", "landed", "departureAt", "passenger", "token", "2028", "location",
                          "bookingID", "totalCents", "998877", "price", "children", "adults", "documents"] {
            precondition(!serialized.contains(forbidden))
        }
        for value in ["{}", #"{"guide":1}"#, #"{"nights":3}"#, #"{"transfers":["private"]}"#,
                      #"{"route":["TAS","JED","490"]}"#, #"{"flights":[{"direction":"outbound","number":"SECRET"}]}"#,
                      #"{"hotels":[{"city":"makkah","name":"test@example.com"}]}"#,
                      #"{"hotels":[{"city":"madinah","name":"IUM-2099-SECRET"}]}"#,
                      #"{"extras":["esim","esim"]}"#, #"{"route":["TAS","JED","MED"],"nights":121}"#] {
            precondition((try? decoder.decode(FamilyPackageTemplate.self, from: Data(value.utf8))) == nil)
        }
        let draft = Draft(template: template, now: now)
        precondition(draft.valid(now: now) && draft.days == 12 && draft.origin == "TAS")
        precondition(draft.adults == 1 && draft.party == 1 && draft.ages.isEmpty && draft.rooms == 1)
        precondition(draft.meals && draft.train && draft.vehicle == "yukon" && draft.preferHotels)
        precondition(draft.returnAirport == "MED" && draft.arrival == "JED")
        precondition(Draft.distance(now, draft.departure) > 0)
        let changes: [(inout Draft) -> Void] = [
            { $0.setDeparture(Draft.add(2, to: $0.departure)) },
            { $0.back = Draft.add(1, to: $0.back) }, { $0.origin = "SKD" },
            { $0.adults = 2 }, { $0.ages = [5] }, { $0.train.toggle() },
            { $0.vehicle = "carnival" }, { $0.meals.toggle() }, { $0.preferHotels = false },
            { $0.setScope(both: false) }, { $0.tier = "comfort" }
        ]
        let changed = changes.map { change -> Draft in
            var revised = draft
            change(&revised)
            precondition(revised.valid(now: now))
            return revised
        }
        precondition(Set([draft] + changed).count == changes.count + 1)
        var invalid = draft
        invalid.ages = [0, 1]
        precondition(!invalid.valid(now: now))
        invalid.ages = []
        invalid.adults = 6
        precondition(!invalid.valid(now: now))
        invalid.adjustRooms()
        precondition(invalid.valid(now: now) && invalid.rooms == 2)
        invalid.back = draft.departure
        precondition(!invalid.valid(now: now))
        let candidates = [
            offer("wrong-city", draft, destination: "MED"), offer("stops", draft, stops: 1),
            offer("earlier", draft, shift: -1), offer("another", draft, number: "HY123"),
            offer("later", draft, shift: 2), offer("later-copy", draft, shift: 2), offer("best", draft)
        ]
        let pairs = Policy.pairs(candidates, draft: draft, template: template, now: now)
        precondition(pairs.map(\.outID).prefix(2) == ["best", "another"] && pairs.count == 5)
        precondition(pairs.first?.backID == nil && draft.matches(pairs[0].dates))
        let alternatives = Policy.alternatives(pairs, draft: draft)
        precondition(alternatives.count == 2 && !alternatives.contains(where: draft.matches))
        let singles = [offer("out", draft, role: "outbound"), offer("in", draft, role: "return")]
        let joined = Policy.pairs(singles, draft: draft, template: template, now: now)
        precondition(joined.count == 1 && joined[0].outID == "out" && joined[0].backID == "in")
        precondition(Policy.pairs([singles[0]], draft: draft, template: template, now: now).isEmpty)
        precondition(Policy.pairs(singles, draft: changed[2], template: template, now: now).isEmpty)
        precondition(!changed[0].matches(joined[0].dates))
        print("PASS repeat: sanitized snapshot, new party, dates, airport, services, quote identity, exact pairs and alternatives")
    }
}
