import Foundation

/// Presentation stages, never booking mutations or proof of a person's location.
/// In particular, .umrah describes the active trip, not a completed religious rite.
enum FamilyHomePhase: String, Sendable {
    case shared, preparation, outbound, umrah, returning, paused, completed
}

struct FamilyHomePerson: Identifiable, Equatable, Sendable {
    var id: String { item.id }
    let item: FamilyAccessItem
    let phase: FamilyHomePhase
    let day: Int?
    let countdown: Int?
    let point: FamilySharedPoint?
}

/// Retain each projection separately. Even a verified link between travelers
/// never authorizes combining the fields of their two grants.
struct FamilyHomeTrip: Identifiable, Equatable, Sendable {
    let id: String
    let people: [FamilyHomePerson]
    let primary: FamilyHomePerson
}

struct FamilyHomeEvent: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable {
        case departure, arrival, checkIn, checkOut, transfer
        case departed, landed, scheduleChanged
        case arrived, ok, help, nearby
    }
    enum Source: String, Sendable {
        case schedule, carrier, change, personal, device
    }

    /// Only for in-process navigation. Never put this value in a push body.
    let id: String
    let personID: String
    let tripID: String
    let at: Date
    let zone: TimeZone
    let observerZone: TimeZone?
    let kind: Kind
    let source: Source
    let leg: String?
    let flightNumber: String?
    let place: String?
    let notificationAllowed: Bool
    // In memory only. An opt-in on one grant can never stand in for another.
    var notificationPeople: [String] = []
    var alertOwners: [String] {
        notificationAllowed ? (notificationPeople.isEmpty ? [personID] : notificationPeople) : []
    }
}

struct FamilyHomeSnapshot: Equatable, Sendable {
    let people: [FamilyHomePerson]
    let trips: [FamilyHomeTrip]
    let completed: [FamilyHomeTrip]
    let pending: [FamilyAccessItem]
    let upcoming: [FamilyHomeEvent]
    let recent: [FamilyHomeEvent]
    let help: [FamilyHomeEvent]

    var next: FamilyHomeEvent? { upcoming.first }
    var events: [FamilyHomeEvent] { help + recent + upcoming }

    func person(id: String) -> FamilyHomePerson? {
        people.first { $0.id == id } ?? completed.lazy.flatMap(\.people).first { $0.id == id }
    }
    func trip(id: String) -> FamilyHomeTrip? {
        trips.first { $0.id == id } ?? completed.first { $0.id == id }
    }
    func event(id: String) -> FamilyHomeEvent? {
        help.first { $0.id == id } ?? recent.first { $0.id == id } ?? upcoming.first { $0.id == id }
    }
}

/// Build a new snapshot from the authenticated inbox. There is no retained
/// history or lookup by booking number. Removing a grant drops its events,
/// markers, trip membership and navigation targets together.
enum FamilyHomePolicy {
    private static let saudiZone = TimeZone(identifier: "Asia/Riyadh") ?? TimeZone(secondsFromGMT: 10_800)!
    private static let utc = TimeZone(secondsFromGMT: 0)!

    static func snapshot(_ items: [FamilyAccessItem], now: Date = .now,
                         observerZone: TimeZone = .current) -> FamilyHomeSnapshot {
        var people: [FamilyHomePerson] = []
        var archived: [FamilyHomePerson] = []
        var pending: [FamilyAccessItem] = []
        // Conflicting versions of one invitation in a list cannot establish
        // which is the effective consent. Ignore both until the next read.
        let counts = items.reduce(into: [String: Int]()) { $0[$1.id, default: 0] += 1 }
        for value in items where counts[value.id] == 1 {
            guard let item = try? value.projected(for: .recipient, now: now),
                  (item.deadline ?? .distantFuture) > now else { continue }
            switch item.state {
            case "pending":
                pending.append(item)
            case "completed" where !item.paused && item.access.allows(.summary):
                archived.append(.init(item: item, phase: .completed, day: nil, countdown: nil, point: nil))
            case "active" where item.paused:
                people.append(.init(item: item, phase: .paused, day: nil, countdown: nil, point: nil))
            case "active":
                let dates = progress(item, now: now)
                guard !dates.ended, let stage = phase(item, now: now) else { continue }
                let point = item.access.allows(.location) ? item.details?.location : nil
                people.append(.init(item: item, phase: stage, day: dates.day, countdown: dates.countdown,
                                    point: point?.usable(at: now) == true ? point : nil))
            default:
                continue
            }
        }
        let trips = groups(people.filter { !$0.item.paused })
        let completed = groups(archived).sorted {
            let a = $0.primary.item.endDate ?? ""
            let b = $1.primary.item.endDate ?? ""
            return a == b ? $0.id < $1.id : a > b
        }
        let feed = timeline(trips, now: now, observerZone: observerZone)
        return .init(people: people, trips: trips, completed: completed, pending: pending,
                     upcoming: feed.upcoming, recent: feed.recent, help: feed.help)
    }

    private static func groups(_ people: [FamilyHomePerson]) -> [FamilyHomeTrip] {
        var buckets: [String: [FamilyHomePerson]] = [:]
        var order: [String] = []
        for person in people {
            let key: String
            if person.item.access.allows(.sharedTrip), let token = person.item.groupKey {
                key = "group/" + token
            } else {
                key = "person/" + person.id
            }
            if buckets[key] == nil { order.append(key) }
            buckets[key, default: []].append(person)
        }
        return order.compactMap { key in
            guard let members = buckets[key], let first = members.first else { return nil }
            // The primary card is a single grant. Prefer a disclosed itinerary
            // to a point-only member, never infer membership from equal dates.
            let primary = members.first { $0.item.startDate != nil || $0.item.details?.route != nil }
                ?? members.first { $0.item.tripStatus != nil } ?? first
            let id = members.count > 1 ? key : "person/" + first.id
            return .init(id: id, people: members, primary: primary)
        }
    }

    private static func progress(_ item: FamilyAccessItem, now: Date)
        -> (day: Int?, countdown: Int?, ended: Bool) {
        // Travel dates use the same Saudi calendar as server grant expiration,
        // independently of locale, observer timezone and device calendar.
        guard item.access.allows(.route), let start = item.startDate, let end = item.endDate else {
            return (nil, nil, false)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = saudiZone
        func midnight(_ raw: String) -> Date? {
            let pieces = raw.split(separator: "-", omittingEmptySubsequences: false)
            guard raw.utf8.count == 10, pieces.count == 3, pieces[0].count == 4,
                  pieces[1].count == 2, pieces[2].count == 2,
                  let y = Int(pieces[0]), let m = Int(pieces[1]), let d = Int(pieces[2]),
                  (1...9999).contains(y), (1...12).contains(m), (1...31).contains(d),
                  let date = calendar.date(from: DateComponents(year: y, month: m, day: d)),
                  calendar.component(.day, from: date) == d else { return nil }
            return date
        }
        guard let first = midnight(start), let last = midnight(end), first <= last else {
            return (nil, nil, false)
        }
        let today = calendar.startOfDay(for: now)
        guard today <= last else { return (nil, nil, true) }
        guard let delta = calendar.dateComponents([.day], from: first, to: today).day else {
            return (nil, nil, false)
        }
        return delta < 0 ? (nil, -delta, false) : (delta + 1, nil, false)
    }

    private static func phase(_ item: FamilyAccessItem, now: Date) -> FamilyHomePhase? {
        let bookingPhase: FamilyHomePhase
        switch item.tripStatus {
        case nil where !item.access.allows(.status): bookingPhase = .shared
        case "PAID", "BOOKING_CONFIRMED", "DOCUMENTS_READY", "READY_TO_TRAVEL": bookingPhase = .preparation
        case "IN_TRIP": bookingPhase = .umrah
        default: return nil  // An invalid or terminal status cannot justify an active card.
        }
        // An elapsed departure or a scheduled landing is not a flight fact.
        // Only a recent verified carrier status may indicate a flight in progress.
        if item.access.allows(.flights) {
            let activeFlight = item.details?.flights?.compactMap { flight -> (Date, String)? in
                guard let stamp = timestamp(flight.updatedAt),
                      (-10...1_800).contains(now.timeIntervalSince(stamp)),
                      ["departed", "enroute", "inair", "active", "approaching"].contains(flight.status ?? "")
                else { return nil }
                return (stamp, flight.direction)
            }.max { $0.0 < $1.0 }
            if let flight = activeFlight { return flight.1 == "inbound" ? .returning : .outbound }
        }
        return bookingPhase
    }

    private static func timestamp(_ raw: String?) -> Date? {
        guard let raw, raw.utf8.count <= 48 else { return nil }
        return (try? Date(raw, strategy: .iso8601)) ??
            (try? Date(raw, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }

    private typealias Timeline = (upcoming: [FamilyHomeEvent], recent: [FamilyHomeEvent], help: [FamilyHomeEvent])

    private static func timeline(_ trips: [FamilyHomeTrip], now: Date, observerZone: TimeZone) -> Timeline {
        var unique: [String: FamilyHomeEvent] = [:]
        var observed: Set<String> = []
        for trip in trips {
            for person in trip.people {
                let item = person.item
                guard let details = item.details else { continue }
                if let signal = details.signal, item.access.allows(.signals), signal.valid(at: now),
                   let kind = FamilyHomeEvent.Kind(rawValue: signal.kind) {
                    // Signals are personal. Two people on one trip asking for
                    // help at the same time are two distinct requests.
                    let id = "signal/\(item.id)/\(kind.rawValue)/\(signal.at.bitPattern)"
                    let at = Date(timeIntervalSince1970: signal.at / 1000)
                    unique[id] = .init(id: id, personID: person.id, tripID: trip.id, at: at, zone: observerZone,
                        observerZone: nil, kind: kind, source: .personal, leg: nil,
                        flightNumber: nil, place: nil, notificationAllowed: item.access.allows(.notifications))
                }
                // A reading near a place is not evidence of meeting someone,
                // checking into a hotel or completing a scheduled journey.
                if item.access.allows(.arrivals) {
                    for arrival in details.arrivals ?? [] {
                        guard let place = details.places?.first(where: {
                            $0.kind == arrival.kind && $0.code == arrival.code
                        }) else { continue }
                        let id = "device/\(item.id)/\(arrival.kind)/\(arrival.code)/\(arrival.at.bitPattern)"
                        let at = Date(timeIntervalSince1970: arrival.at / 1000)
                        let zone = arrival.kind == "airport" ? (FlightReferenceCatalog.timeZone(for: arrival.code) ?? observerZone) : saudiZone
                        let other = zone.secondsFromGMT(for: at) == observerZone.secondsFromGMT(for: at) ? nil : observerZone
                        unique[id] = .init(id: id, personID: item.id, tripID: trip.id, at: at, zone: zone,
                            observerZone: other, kind: .nearby, source: .device, leg: arrival.kind,
                            flightNumber: nil, place: place.name ?? place.code, notificationAllowed: item.access.allows(.notifications))
                    }
                }
                for raw in details.events ?? [] {
                    guard let event = event(raw, person: person, tripID: trip.id, now: now, observerZone: observerZone)
                    else { continue }
                    if let leg = event.leg, event.source == .carrier {
                        observed.insert("\(trip.id)/\(leg)/\(event.kind.rawValue)")
                    }
                    // Keep exactly one projection. Only consented delivery
                    // targets can be combined for the observer's preferences.
                    if let previous = unique[event.id] {
                        let preferNew = previous.notificationAllowed == event.notificationAllowed
                            ? event.personID < previous.personID : event.notificationAllowed
                        var winner = preferNew ? event : previous
                        winner.notificationPeople = Set(previous.alertOwners + event.alertOwners).sorted()
                        unique[event.id] = winner
                    } else {
                        unique[event.id] = event
                    }
                }
            }
        }
        var result: Timeline = ([], [], [])
        for event in unique.values {
            if event.source == .schedule, let leg = event.leg {
                if (event.kind == .arrival || (event.kind == .departure && event.at > now)) &&
                    observed.contains("\(event.tripID)/\(leg)/landed") { continue }
                if event.kind == .departure && observed.contains("\(event.tripID)/\(leg)/departed") { continue }
            }
            if event.kind == .help { result.help.append(event) }
            else if event.source == .schedule && event.at > now { result.upcoming.append(event) }
            else { result.recent.append(event) }
        }
        result.upcoming.sort { $0.at == $1.at ? $0.id < $1.id : $0.at < $1.at }
        result.recent.sort { $0.at == $1.at ? $0.id < $1.id : $0.at > $1.at }
        result.help.sort { $0.at == $1.at ? $0.id < $1.id : $0.at > $1.at }
        return result
    }

    private static func event(_ raw: FamilySharedDetails.Event, person: FamilyHomePerson,
                              tripID: String, now: Date, observerZone: TimeZone) -> FamilyHomeEvent? {
        let item = person.item
        guard item.access.allows(.route), let at = timestamp(raw.at),
              let kind = FamilyHomeEvent.Kind(rawValue: raw.kind),
              let source = FamilyHomeEvent.Source(rawValue: raw.source ?? "schedule") else { return nil }
        // The server may have sent a permitted upcoming entry just before
        // departure. It must not become history unless that right also exists.
        if source == .schedule, at > now {
            guard raw.phase == "next", item.access.allows(.nextEvents) else { return nil }
        } else {
            guard item.access.allows(.pastEvents), at.timeIntervalSince(now) <= 10 else { return nil }
        }

        let leg = raw.leg
        let flightLeg = leg == "outbound" || leg == "inbound"
        let hotelLeg = leg == "makkah" || leg == "madinah"
        switch (kind, source) {
        case (.departure, .schedule), (.arrival, .schedule):
            guard item.access.allows(.flights), flightLeg || leg == nil else { return nil }
        case (.checkIn, .schedule), (.checkOut, .schedule):
            guard item.access.allows(.hotels), hotelLeg || leg == nil else { return nil }
        case (.transfer, .schedule):
            guard item.access.allows(.transfers), leg == "transfer" || leg == nil else { return nil }
        case (.departed, .carrier), (.landed, .carrier), (.scheduleChanged, .change):
            guard flightLeg, item.access.allows(.flights), raw.phase == "past" else { return nil }
        default:
            // Manual signals can never be produced from schedule entries.
            return nil
        }

        let flight = flightLeg ? item.details?.flights?.first { $0.direction == leg } : nil
        // An early arrival can precede the scheduled landing by several
        // minutes. Even a next-events-only observer should not be shown a
        // milestone as upcoming when the visible carrier report supersedes it.
        if source == .schedule, at > now, let updated = timestamp(flight?.updatedAt), updated <= now {
            switch flight?.status {
            case "landed", "arrived", "cancelled", "canceled", "diverted": return nil
            case "departed", "enroute", "inair":
                if kind == .departure { return nil }
            default: break
            }
        }
        let place: String?
        let zone: TimeZone
        let declaredZone = raw.zone.flatMap { $0.utf8.count <= 64 ? TimeZone(identifier: $0) : nil }
        switch kind {
        case .checkIn, .checkOut:
            place = leg
            zone = declaredZone ?? saudiZone
        case .transfer:
            place = nil
            zone = declaredZone ?? saudiZone
        default:
            let code = (kind == .arrival || kind == .landed) ? flight?.destination : flight?.origin
            place = code.flatMap { code in
                code.utf8.count == 3 && code.utf8.allSatisfy({ (65...90).contains($0) }) ? code : nil
            }
            zone = declaredZone ?? place.flatMap(FlightReferenceCatalog.timeZone(for:)) ?? utc
        }
        let sameTime = zone.secondsFromGMT(for: at) == observerZone.secondsFromGMT(for: at)
        let id = "\(tripID)/\(kind.rawValue)/\(leg ?? "-")/\(at.timeIntervalSince1970.bitPattern)"
        return FamilyHomeEvent(id: id, personID: item.id, tripID: tripID, at: at, zone: zone,
            observerZone: sameTime ? nil : observerZone, kind: kind, source: source, leg: leg,
            flightNumber: flight?.number, place: place, notificationAllowed: item.access.allows(.notifications))
    }
}
