import Foundation

/// Only choices for the *new* trip participate in availability or quote identity.
/// Calendar days are local components, not UTC instants copied from the pilgrim.
struct FamilyRepeatDraft: Hashable {
    var origin: String
    var arrival: String
    var returnAirport: String
    var both: Bool
    var departure: Date
    var back: Date
    var adults = 1
    var ages = [Int]()
    var rooms = 1
    var tier = "standard"
    var preferHotels: Bool
    var vehicle: String
    var train: Bool
    var business = false
    var meals: Bool

    static var calendar: Calendar { Calendar(identifier: .gregorian) }
    static func add(_ days: Int, to date: Date) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: days, to: start) ?? start
    }

    init(template: FamilyPackageTemplate, now: Date = .now) {
        let route = template.route
        let day = Self.add(21, to: now)
        departure = day
        origin = route.first.flatMap { Self.validOrigin($0) ? $0 : nil } ?? "TAS"
        arrival = route.count == 3 && route[1] == "MED" ? "MED" : "JED"
        let hasMadinah = template.hotels.contains { $0.city == "madinah" } ||
            template.extras.contains("ziyaratMadinah") || template.transfers.contains("haramain")
        both = hasMadinah || route.contains("MED") || (route.isEmpty && template.hotels.isEmpty)
        returnAirport = route.count == 3 && ["MED", "JED"].contains(route[2])
            ? route[2] : (both && arrival == "JED" ? "MED" : "JED")
        preferHotels = !template.hotels.isEmpty
        vehicle = template.transfers.contains("vip") ? "yukon" : "carnival"
        train = both && template.transfers.contains("haramain")
        meals = template.extras.contains("meals")
        let suggested = template.nights ?? 7
        back = Self.add(max(both ? 2 : 1, min(30, suggested)), to: day)
    }

    var party: Int { adults + ages.count }
    var minimumRooms: Int { max(1, (adults + 4) / 5) }
    var minimumStay: Int { both ? 2 : 1 }
    var days: Int { Self.distance(departure, back) }

    static func distance(_ from: Date, _ to: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from),
                                 to: calendar.startOfDay(for: to)).day ?? 0
    }
    static func validOrigin(_ code: String) -> Bool {
        code.utf8.count == 3 && code.utf8.allSatisfy { (65...90).contains($0) } && !["MED","JED"].contains(code)
    }

    func valid(now: Date = .now) -> Bool {
        guard Self.validOrigin(origin), ["JED","MED"].contains(arrival),
              ["JED","MED"].contains(returnAirport),
              both || (arrival == "JED" && returnAirport == "JED" && !train),
              (1...365).contains(Self.distance(now, departure)),
              (minimumStay...30).contains(days), (1...6).contains(adults), party <= 6,
              ages.allSatisfy({ (0...11).contains($0) }), ages.filter({ $0 < 2 }).count <= adults,
              rooms >= minimumRooms, rooms <= adults,
              ["economy","standard","comfort","luxury"].contains(tier)
        else { return false }
        switch vehicle {
        case "carnival", "yukon": return true
        case "malibu": return party <= 3
        default: return false
        }
    }

    mutating func setDeparture(_ date: Date) {
        let length = min(30, max(minimumStay, days))
        departure = Self.calendar.startOfDay(for: date)
        back = Self.add(length, to: departure)
    }

    mutating func setScope(both value: Bool) {
        guard both != value else { return }
        both = value
        arrival = "JED"
        returnAirport = value ? "MED" : "JED"
        if !value { train = false; business = false }
        if days < minimumStay { back = Self.add(minimumStay, to: departure) }
    }

    mutating func adjustRooms() {
        rooms = min(adults, max(rooms, minimumRooms))
        if vehicle == "malibu" && party > 3 { vehicle = "carnival" }
    }

    func matches(_ pair: FamilyRepeatDates) -> Bool {
        Self.calendar.isDate(departure, inSameDayAs: pair.out) && Self.calendar.isDate(back, inSameDayAs: pair.back)
    }
}

struct FamilyRepeatDates: Hashable {
    let out: Date
    let back: Date
}

struct FamilyRepeatPair: Equatable {
    let outID: String
    let backID: String?
    let dates: FamilyRepeatDates
    let rank: Int
}

/// Flight catalogue rows are hints only. The resolver must independently
/// confirm the exact two route codes and the airport-local days before quoting.
enum FamilyRepeatPolicy {
    static func key(_ value: String) -> String {
        value.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
                      locale: Locale(identifier: "en_US_POSIX")).filter { $0.isLetter || $0.isNumber }
    }

    static func preference(_ flight: FamilyPackageTemplate.Flight?, number: String, airline: String) -> Int {
        guard let flight else { return 0 }
        let missingNumber = flight.number.map { key($0) == key(number) ? 0 : 2 } ?? 0
        let missingAirline = flight.airline.map { key($0) == key(airline) ? 0 : 1 } ?? 0
        return missingNumber + missingAirline
    }

    static func pairs(_ rows: [CuratedFlightRecommendation], draft: FamilyRepeatDraft,
                      template: FamilyPackageTemplate, now: Date = .now) -> [FamilyRepeatPair] {
        let outbound = template.flights.first { $0.direction == "outbound" }
        let inbound = template.flights.first { $0.direction == "inbound" }
        let singles = rows.filter { row in
            row.nonstop && row.inbound == nil && row.effectiveJourneyRole == "return" &&
            row.outbound.origin == draft.returnAirport && row.outbound.destination == draft.origin
        }
        let calendar = FamilyRepeatDraft.calendar
        var days = [String:Date]()
        func day(_ raw: String) -> Date? {
            let key = String(raw.prefix(10))
            if let cached = days[key] { return cached }
            let parsed = IumrahDiscoveryPolicy.date(key, timeZone: calendar.timeZone)
            days[key] = parsed
            return parsed
        }
        var choices = [FamilyRepeatPair]()
        for row in rows where row.nonstop {
            let first = row.outbound
            guard first.origin == draft.origin, first.destination == draft.arrival,
                  let out = day(row.outboundDate), out > now,
                  abs(FamilyRepeatDraft.distance(draft.departure, out)) <= 21 else { continue }
            func add(_ second: CuratedFlightRecommendation.Leg, _ rawBack: String, _ id: String?) {
                guard second.origin == draft.returnAirport, second.destination == draft.origin,
                      first.stops == 0, second.stops == 0,
                      let back = day(rawBack), (draft.minimumStay...30).contains(FamilyRepeatDraft.distance(out, back)),
                      abs(FamilyRepeatDraft.distance(draft.back, back)) <= 21 else { return }
                let penalty = preference(outbound, number: first.flightNumber, airline: first.airline)
                    + preference(inbound, number: second.flightNumber, airline: second.airline)
                let shift = abs(FamilyRepeatDraft.distance(draft.departure, out)) +
                    abs(FamilyRepeatDraft.distance(draft.back, back))
                choices.append(.init(outID: row.id, backID: id, dates: .init(out: out, back: back),
                                     rank: 10 * shift + penalty))
            }
            if let second = row.inbound, row.effectiveJourneyRole == "complete" {
                add(second, row.inboundDate ?? second.departureAt, nil)
            } else if row.effectiveJourneyRole == "outbound" && row.inbound == nil {
                for single in singles { add(single.outbound, single.outboundDate, single.id) }
            }
        }
        return choices.sorted { $0.rank < $1.rank }
    }

    static func alternatives(_ pairs: [FamilyRepeatPair], draft: FamilyRepeatDraft) -> [FamilyRepeatDates] {
        var seen = Set<FamilyRepeatDates>()
        return pairs.compactMap { candidate -> FamilyRepeatDates? in
            guard !draft.matches(candidate.dates), seen.insert(candidate.dates).inserted else { return nil }
            return candidate.dates
        }.prefix(3).map { $0 }
    }
}
