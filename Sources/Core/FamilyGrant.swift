import Foundation

/// Raw values form a versioned, closed wire vocabulary. Unknown permissions must
/// invalidate a response rather than turn into an unrestricted fallback.
enum FamilyRight: String, CaseIterable, Codable, Hashable, Sendable {
    case status, route, pastEvents, nextEvents, sharedTrip
    case flights, hotels, transfers, guide, extras
    case total, breakdown
    case location, refreshLocation, history, battery, arrivals
    case signals, checkIn, call, message, notifications
    case saveTemplate, repeatTrip, summary

    static let locationChildren: Set<Self> = [.refreshLocation, .history, .battery, .arrivals]
}

enum FamilyDuration: String, CaseIterable, Codable, Hashable, Sendable {
    case day, week, trip
}

struct FamilyGrant: Codable, Hashable, Sendable {
    var rights: Set<FamilyRight>
    var duration: FamilyDuration
    var locationPaused: Bool = false
    static let standard = Self(rights: [.status, .route], duration: .trip)

    var isValid: Bool {
        !rights.isEmpty && (rights.contains(.location) ||
            (!locationPaused && rights.isDisjoint(with: FamilyRight.locationChildren)))
    }

    mutating func set(_ right: FamilyRight, enabled: Bool) {
        if enabled {
            guard !FamilyRight.locationChildren.contains(right) || rights.contains(.location) else { return }
            rights.insert(right)
        } else {
            rights.remove(right)
            if right == .location {
                rights.subtract(FamilyRight.locationChildren)
                locationPaused = false
            }
        }
    }

    func allows(_ right: FamilyRight) -> Bool {
        guard rights.contains(right) else { return false }
        if right == .location || FamilyRight.locationChildren.contains(right) {
            return rights.contains(.location) && !locationPaused
        }
        return true
    }
}

struct FamilySharedPoint: Codable, Equatable, Sendable {
    let latitude: Double
    let longitude: Double
    let accuracyMeters: Double
    let measuredAt: Double
    var batteryPercent: Int?

    func usable(at now: Date = .now, forSending: Bool = false) -> Bool {
        let age = now.timeIntervalSince1970 - measuredAt / 1000
        return (-90.0...90).contains(latitude) && (-180.0...180).contains(longitude)
            && (0.0...100_000).contains(accuracyMeters) && age >= -10 && age < (forSending ? 300 : 86_400)
    }
}

struct FamilyLocatorRequest: Codable, Equatable, Sendable {
    let kind: String
    let at: Double

    func visible(to grant: FamilyGrant, now: Date) -> Bool {
        let age = now.timeIntervalSince1970 - at / 1000
        guard age >= -10, age < 1800 else { return false }
        switch kind {
        case "refresh": return grant.allows(.refreshLocation)
        case "checkIn": return grant.allows(.checkIn)
        default: return false
        }
    }
}

struct FamilyLocatorPlace: Codable, Equatable, Sendable {
    let kind, code: String
    var name: String?
    let latitude, longitude: Double

    func projected(_ grant: FamilyGrant) -> Self? {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        var result = self
        result.name = nil
        switch kind {
        case "city":
            guard grant.allows(.route), ["makkah", "madinah"].contains(code) else { return nil }
        case "hotel":
            guard grant.allows(.hotels), ["makkah", "madinah"].contains(code) else { return nil }
            if let name, !name.isEmpty, name.count <= 160 { result.name = name }
        case "airport":
            guard grant.allows(.route), grant.allows(.flights), code.utf8.count == 3,
                  code.utf8.allSatisfy({ (65...90).contains($0) }) else { return nil }
        default: return nil
        }
        return result
    }
}

struct FamilyLocatorArrival: Codable, Equatable, Sendable {
    let kind, code: String
    let at: Double
}

/// A recipient has no booking object. No document, booking number, other
/// traveler, booking token, external URL or chat key can be decoded here.
struct FamilySharedDetails: Codable, Equatable, Sendable {
    struct Flight: Codable, Equatable {
        let direction: String
        var number, airline, origin, destination, departureAt, arrivalAt, status, updatedAt: String?
    }
    struct Hotel: Codable, Equatable {
        let city: String
        let name: String
        var nights: Int?
    }
    struct Cost: Codable, Equatable {
        let code: String
        let amountCents: Int
    }
    struct Event: Codable, Equatable {
        let kind: String
        let at: String
        let phase: String
        var source: String?
        var zone: String?
        var leg: String?
    }
    struct Signal: Codable, Equatable, Sendable {
        let kind: String
        let at: Double
        func valid(at now: Date) -> Bool {
            let age = now.timeIntervalSince1970 - at / 1000
            return ["arrived", "ok", "help"].contains(kind) && age >= -10 && age < 86400
        }
    }
    var route: [String]?
    var flights: [Flight]?
    var hotels: [Hotel]?
    var transfers: [String]?
    var guide: Bool?
    var extras: [String]?
    var totalCents: Int?
    var breakdown: [Cost]?
    var events: [Event]?
    var location: FamilySharedPoint?
    var signal: Signal?
    var places: [FamilyLocatorPlace]?
    var arrivals: [FamilyLocatorArrival]?
    var phone: String?

    func filtered(by grant: FamilyGrant, now: Date = .now) -> Self? {
        guard grant.isValid else { return nil }
        var safe = Self()
        if grant.allows(.route) {
            safe.route = route?.filter { $0.utf8.count == 3 && $0.utf8.allSatisfy { (65...90).contains($0) } }
            safe.events = events?.filter { event in
                guard (event.phase == "past" && grant.allows(.pastEvents)) ||
                      (event.phase == "next" && grant.allows(.nextEvents)) else { return false }
                switch event.kind {
                case "departure", "arrival": return grant.allows(.flights) && (event.source ?? "schedule") == "schedule"
                case "landed", "departed":
                    return grant.allows(.flights) && event.source == "carrier" && event.phase == "past"
                case "scheduleChanged":
                    guard event.source == "change" else { return false }
                    switch event.leg {
                    case "outbound", "inbound": return grant.allows(.flights)
                    case "makkah", "madinah": return grant.allows(.hotels)
                    case "transfer": return grant.allows(.transfers)
                    default: return false
                    }
                case "transfer": return grant.allows(.transfers)
                case "checkIn", "checkOut": return grant.allows(.hotels)
                default: return false
                }
            }
        }
        if grant.allows(.flights) {
            safe.flights = flights?.compactMap { value in
                var flight = value
                guard ["inbound","outbound"].contains(flight.direction) else { return nil }
                if !grant.allows(.route) {
                    flight.origin = nil
                    flight.destination = nil
                    flight.departureAt = nil
                    flight.arrivalAt = nil
                }
                return flight
            }
        }
        if grant.allows(.hotels) {
            safe.hotels = hotels?.compactMap { value in
                var hotel = value
                guard ["makkah", "madinah"].contains(hotel.city),
                      !hotel.name.isEmpty, hotel.name.count <= 160 else { return nil }
                if !grant.allows(.route) { hotel.nights = nil }
                return hotel
            }
        }
        if grant.allows(.guide) { safe.guide = guide }
        if grant.allows(.transfers) {
            safe.transfers = transfers?.filter { ["transfer","haramain","vip"].contains($0) }
        }
        if grant.allows(.extras) {
            safe.extras = extras?.filter { ["visa","meals","esim","ziyaratMakkah","ziyaratMadinah"].contains($0) }
        }
        if grant.allows(.total), let totalCents, totalCents >= 0 { safe.totalCents = totalCents }
        if grant.allows(.breakdown) {
            safe.breakdown = breakdown?.filter { part in
                guard let category = FamilyRight(rawValue: part.code),
                      [.flights, .hotels, .transfers, .guide, .extras].contains(category)
                else { return false }
                return grant.allows(category) && part.amountCents >= 0
            }
        }
        if grant.allows(.call) || grant.allows(.message), let phone,
           phone.first == "+", (8...16).contains(phone.utf8.count),
           phone.dropFirst().first != "0", phone.utf8.dropFirst().allSatisfy({ (48...57).contains($0) }) {
            safe.phone = phone
        }
        var seen = Set<String>()
        let plan = (places ?? []).prefix(32).compactMap { $0.projected(grant) }
            .filter { seen.insert($0.kind + "/" + $0.code).inserted }
        if !plan.isEmpty {
            safe.places = plan
            if grant.allows(.arrivals) {
                let events = (arrivals ?? []).prefix(64).filter { arrival in
                    let elapsed = now.timeIntervalSince1970 - arrival.at / 1000
                    return elapsed >= -10 && elapsed < 86400 &&
                        plan.contains { $0.kind == arrival.kind && $0.code == arrival.code }
                }
                if !events.isEmpty { safe.arrivals = events }
            }
        }
        if grant.allows(.signals), let signal, signal.valid(at: now) {
            safe.signal = signal
        }
        if grant.allows(.location), var point = location, point.usable(at: now) {
            if !grant.allows(.battery) || !(0...100).contains(point.batteryPercent ?? -1) {
                point.batteryPercent = nil
            }
            safe.location = point
        }
        return safe == Self() ? nil : safe
    }

    /// Never hydrate a completed summary from an active booking or a local
    /// cache. Strip live attributes even on an over-broad network response.
    func finished(by grant: FamilyGrant, now: Date) -> Self? {
        let rights = grant.rights.intersection([.route, .flights, .hotels, .transfers, .guide, .extras])
        guard grant.allows(.summary), !rights.isEmpty else { return nil }
        var safe = filtered(by: FamilyGrant(rights: rights, duration: .trip), now: now)
        let legs = safe?.flights?.map {
            Flight(direction: $0.direction, number: $0.number, airline: $0.airline, origin: $0.origin, destination: $0.destination)
        }
        safe?.flights = legs
        return safe
    }
}
