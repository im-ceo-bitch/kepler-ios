#if IUMRAH_AI_PILOT
import Foundation

/// Civil dates are the published departure dates, never device-local instants.
/// The form uses a Gregorian calendar in Tashkent even on a phone set to Hijri.
enum AIJourneyDays {
    static let calendar: Calendar = {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "Asia/Tashkent") ?? TimeZone(secondsFromGMT: 5 * 3600)!
        return result
    }()

    static func day(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    static func date(_ day: String) -> Date? {
        let pieces = day.split(separator: "-", omittingEmptySubsequences: false)
        guard day.utf8.count == 10, pieces.count == 3,
              let year = Int(pieces[0]), (2000...2099).contains(year),
              let month = Int(pieces[1]), let number = Int(pieces[2]),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: number)),
              Self.day(date) == day else { return nil }
        return date
    }

    static func nights(_ start: String, _ end: String) -> Int? {
        guard let a = date(start), let b = date(end),
              let n = calendar.dateComponents([.day], from: a, to: b).day, (1...30).contains(n) else { return nil }
        return n
    }
}

enum AIJourneyRoute: String, CaseIterable, Codable, Sendable {
    case makkah, makkahFirst, madinahFirst

    var destination: String { self == .madinahFirst ? "MED" : "JED" }
    var returnOrigin: String { self == .makkahFirst ? "MED" : "JED" }
}

enum AIJourneyAmenity: String, Codable, Sendable { case wifi, parking, shuttle }

enum AIJourneyBudget: String, Codable, Sendable { case group, person }

struct AIJourneyQuery: Codable, Equatable, Sendable {
    static let origins = ["TAS", "SKD", "BHK", "UGC", "NMA", "FEG", "NCU", "TMJ", "KSQ", "AZN", "NAV"]
    let origin: String
    let start: String
    let end: String
    let adults: Int
    let children: Int
    let infants: Int
    let rooms: Int
    let route: AIJourneyRoute
    let direct: Bool
    let budgetUsd: Int?
    let medinaNights: Int?
    let train: Bool?
    var budgetScope: AIJourneyBudget?
    var amenity: AIJourneyAmenity?
    var minStars: Int?
    var hotelName: String?
    var maxWalkMeters: Int?
    var needsAccessibleRoom: Bool?

    static func validParty(_ adults: Int, _ children: Int, _ infants: Int, _ rooms: Int) -> Bool {
        (1...9).contains(adults) && (0...8).contains(children) && (0...adults).contains(infants)
        && adults + children + infants <= 9 && (1...adults).contains(rooms) && adults <= 5 * rooms
    }

    static func validHotelName(_ name: String?) -> Bool {
        guard let name else { return true }
        return name.utf16.count <= 64 && !name.trimmingCharacters(in: .whitespaces).isEmpty
            && name.range(of: #"\A[\p{L}\p{M}\p{N} &’'.·-]+\z"#, options: .regularExpression) != nil
    }

    func isValid(after today: String? = nil) -> Bool {
        guard Self.origins.contains(origin),
              Self.validParty(adults, children, infants, rooms),
              let n = AIJourneyDays.nights(start, end),
              today.map({ start > $0 }) ?? true,
              budgetUsd.map({ (1...1_000_000).contains($0) }) ?? true,
              minStars.map({ (1...5).contains($0) }) ?? true,
              maxWalkMeters.map({ (1...20_000).contains($0) }) ?? true,
              Self.validHotelName(hotelName) else { return false }
        if route == .makkah { return (medinaNights ?? 0) == 0 && train != true }
        return n > 1 && (1..<n).contains(medinaNights ?? 0)
    }
}

struct AIJourneyInput: Encodable, Sendable {
    let render = 1
    let v = 1
    let context: String?
    let query: AIJourneyQuery?
    let controls: Int?

    init(context: String?, query: AIJourneyQuery?) {
        self.context = context
        self.query = query
        // A submitted form is deterministic. Only a chat can suggest a screen.
        controls = query == nil ? 1 : nil
    }
}

/// Only these fields are used to seed the manual editor. The opaque context
/// itself is replayed unchanged, with no prices, selected IDs or user identity.
struct AIJourneyFields: Decodable, Sendable {
    let revision: Int
    let draftId: String
    let durationDays: Int?
    let origin: String?
    let start: String?
    let end: String?
    let adults: Int?
    let children: Int?
    let infants: Int?
    let rooms: Int?
    let route: AIJourneyRoute?
    let direct: Bool?
    let budgetUsd: Int?
    let medinaNights: Int?
    let train: Bool?
    var budgetScope: AIJourneyBudget?
    var amenity: AIJourneyAmenity?
    var minStars: Int?
    var hotelName: String?
    var maxWalkMeters: Int?
    var needsAccessibleRoom: Bool?
    var valid: Bool {
        guard (1...1_000_000).contains(revision), UUID(uuidString: draftId) != nil,
              draftId.range(of: #"\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z"#,
                            options: .regularExpression) != nil,
              origin.map({ AIJourneyQuery.origins.contains($0) }) ?? true,
              start.map({ AIJourneyDays.date($0) != nil }) ?? true,
              end.map({ AIJourneyDays.date($0) != nil }) ?? true,
              durationDays.map({ (2...31).contains($0) }) ?? true,
              adults.map({ (1...9).contains($0) }) ?? true,
              rooms.map({ (1...9).contains($0) }) ?? true,
              children.map({ (0...8).contains($0) }) ?? true,
              infants.map({ (0...8).contains($0) }) ?? true,
              medinaNights.map({ (0...29).contains($0) }) ?? true,
              budgetUsd.map({ (1...1_000_000).contains($0) }) ?? true,
              minStars.map({ (1...5).contains($0) }) ?? true,
              maxWalkMeters.map({ (1...20_000).contains($0) }) ?? true else { return false }
        return AIJourneyQuery.validHotelName(hotelName)
    }

    func matches(_ q: AIJourneyQuery) -> Bool {
        guard origin == q.origin, start == q.start, end == q.end, route == q.route,
              adults == q.adults, children == q.children, infants == q.infants, rooms == q.rooms,
              direct == q.direct, (medinaNights ?? 0) == (q.medinaNights ?? 0),
              (train ?? false) == (q.train ?? false), budgetUsd == q.budgetUsd,
              (budgetScope ?? .group) == (q.budgetScope ?? .group) else { return false }
        return amenity == q.amenity && minStars == q.minStars && hotelName == q.hotelName && maxWalkMeters == q.maxWalkMeters
            && (needsAccessibleRoom ?? false) == (q.needsAccessibleRoom ?? false)
    }
}

struct AIJourneyOffer: Codable, Sendable, Equatable, Identifiable {
    let id: String
    let origin: String
    let destination: String
    let returnOrigin: String
    let start: String
    let end: String
    let adults: Int
    let children: Int
    let infants: Int
    let rooms: Int
    let makkahNights: Int
    let medinaNights: Int
    let outbound: String
    let inbound: String
    let stops: Int
    let makkahHotel: String
    let medinaHotel: String?
    let totalCents: Int
    let perPersonCents: Int
    let expiresAt: Int

    var route: AIJourneyRoute {
        if medinaNights == 0 { return .makkah }
        return destination == "MED" ? .madinahFirst : .makkahFirst
    }

    private static func safe(_ value: String, _ maximum: Int) -> Bool {
        (1...maximum).contains(value.unicodeScalars.count)
        && value == value.trimmingCharacters(in: .whitespacesAndNewlines)
        && value.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
    }

    func isValid(_ fields: AIJourneyFields, at observedAt: Int) -> Bool {
        guard (1...80).contains(id.utf8.count),
              id.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0)
                  || (48...57).contains($0) || $0 == 45 || $0 == 95 }),
              AIJourneyQuery.origins.contains(origin),
              AIJourneyQuery.validParty(adults, children, infants, rooms),
              let nights = AIJourneyDays.nights(start, end), (1...nights).contains(makkahNights),
              medinaNights == nights - makkahNights,
              destination == route.destination, returnOrigin == route.returnOrigin,
              Self.safe(outbound, 48), Self.safe(inbound, 48), (0...64).contains(stops),
              Self.safe(makkahHotel, 120), (medinaHotel == nil) == (medinaNights == 0),
              medinaHotel.map({ Self.safe($0, 120) }) ?? true,
              (1...1_000_000_000_000).contains(totalCents), (1...totalCents).contains(perPersonCents),
              expiresAt > observedAt, expiresAt < 253402300800 else { return false }
        let party = adults + children + infants
        return abs(perPersonCents * party - totalCents) <= party
            && origin == (fields.origin ?? origin) && route == (fields.route ?? route)
            && start == (fields.start ?? start) && end == (fields.end ?? end)
            && adults == (fields.adults ?? adults) && children == (fields.children ?? children)
            && infants == (fields.infants ?? infants) && rooms == (fields.rooms ?? rooms)
            && medinaNights == (fields.medinaNights ?? medinaNights)
            && (fields.direct != true || stops == 0)
    }
}

struct AIJourneyResult: Codable, Sendable, Equatable {
    enum Status: String, Codable, Sendable {
        case ready, clarify, partial, empty, overBudget, unavailable, stale
    }
    enum Source: String, Codable, Sendable { case pilot, kepler }

    let v: Int
    let context: String
    let revision: Int
    let status: Status
    let source: Source
    let observedAt: Int
    let expiresAt: Int?
    let offers: [AIJourneyOffer]
    private(set) var rich: AIRichTrip? = nil
    let forkedFromRevision: Int?

    var cutoff: Int? { (offers.map(\.expiresAt) + [expiresAt].compactMap { $0 }).min() }

    func expired(at time: Date) -> Bool {
        status == .stale || (cutoff.map { Double($0) <= time.timeIntervalSince1970 } ?? false)
    }

    var fields: AIJourneyFields? {
        try? JSONDecoder().decode(AIJourneyFields.self, from: Data(context.utf8))
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        v = try box.decode(Int.self, forKey: .v)
        context = try box.decode(String.self, forKey: .context)
        revision = try box.decode(Int.self, forKey: .revision)
        status = try box.decode(Status.self, forKey: .status)
        source = try box.decode(Source.self, forKey: .source)
        observedAt = try box.decode(Int.self, forKey: .observedAt)
        expiresAt = try box.decodeIfPresent(Int.self, forKey: .expiresAt)
        offers = try box.decode([AIJourneyOffer].self, forKey: .offers)
        forkedFromRevision = try box.decodeIfPresent(Int.self, forKey: .forkedFromRevision)
        if let forkedFromRevision, revision != 1 || !(1...1_000_000).contains(forkedFromRevision) {
            throw AIFailure("incomplete")
        }
        guard v == 1, (1...2048).contains(context.utf8.count), revision >= 1,
              let fields, fields.revision == revision, fields.valid,
              observedAt > 0, observedAt < 253402300800,
              offers.count <= 3, Set(offers.map(\.id)).count == offers.count,
              offers.allSatisfy({ $0.isValid(fields, at: observedAt) }),
              (status == .ready || status == .overBudget) == !offers.isEmpty,
              status != .overBudget || offers.count == 1
        else { throw AIFailure("incomplete") }
        if let extra = try? box.decode(AIRichTrip.self, forKey: .rich), extra.valid(fields, offers: offers) {
            rich = extra
        }
        if !offers.isEmpty {
            guard let origin = fields.origin, let route = fields.route, let start = fields.start, let end = fields.end,
                  fields.adults != nil, fields.rooms != nil, fields.children != nil, fields.infants != nil,
                  fields.direct != nil, fields.medinaNights != nil, fields.maxWalkMeters == nil,
                  fields.needsAccessibleRoom != true, !origin.isEmpty, AIJourneyDays.nights(start, end) != nil,
                  route != .makkah || fields.train != true else { throw AIFailure("incomplete") }
            for item in offers {
                let units = fields.budgetScope == .person ? item.adults + item.children + item.infants : 1
                let above = fields.budgetUsd.map { item.totalCents > $0 * 100 * units } ?? false
                guard (status == .overBudget) == above else { throw AIFailure("incomplete") }
            }
        }
        if let expiresAt, !(expiresAt > 0 && expiresAt < 253402300800 && (offers.isEmpty || expiresAt > observedAt)) {
            throw AIFailure("incomplete")
        }
    }
}

// Render data is an optional enhancement. Legacy answers and future schemas
// remain readable, but can never obtain a selection control by fallback.
struct AIRichTrip: Codable, Equatable, Sendable {
    struct Leg: Codable, Equatable, Sendable, Identifiable {
        let id: String
        let dep: Int
        let arr: Int
        let stops: Int
        let carrier: String?
        let baggage: String?

        func valid(day: String, offset: Int) -> Bool {
            guard AIRichTrip.safeID(id, limit: 200), (0...3).contains(stops),
                  (946684800...4102444800).contains(dep), arr > dep, arr <= dep + 48 * 3600,
                  AIRichTrip.safeLabel(carrier, 80), AIRichTrip.safeLabel(baggage, 120) else { return false }
            return AIJourneyDays.day(Date(timeIntervalSince1970: Double(dep + (offset - 5) * 3600))) == day
        }
    }

    struct Stay: Codable, Equatable, Sendable, Identifiable {
        let id: String
        let city: String
        let stars: Int
        let capacity: Int
        let distanceMeters: Int?
        let photo: String?
        let room: String?
        func valid(_ expected: String, _ item: AIJourneyOffer) -> Bool {
            guard AIRichTrip.safeID(id), id != "team", id != "client", city == expected,
                  (1...5).contains(stars), (1...100).contains(capacity),
                  capacity * item.rooms >= item.adults + item.children + item.infants,
                  distanceMeters.map({ (1...100_000).contains($0) }) ?? true,
                  AIRichTrip.safeLabel(room, 96) else { return false }
            if let photo {
                let prefix = "/api/catalog/hotels/" + id + "/images/"
                guard photo.hasPrefix(prefix), AIRichTrip.safeID(String(photo.dropFirst(prefix.count))) else { return false }
            }
            return true
        }
    }

    struct Line: Codable, Equatable, Sendable, Identifiable {
        let kind: String
        let cents: Int
        var id: String { kind }
        static let kinds: Set<String> = [
            "flight_roundtrip","flight_outbound","makkah_hotel","madinah_hotel","visa","meals","transfers",
            "vip_transfer_upgrade","haramain_train_addon","accompaniment","ziyarat_makkah","ziyarat_madinah",
            "support","payment","rounding"
        ]
    }

    struct Item: Codable, Equatable, Sendable, Identifiable {
        let id: String
        let legs: [Leg]
        let stays: [Stay]
        let lines: [Line]
        let linesUnavailable: Bool?
        var flightSeconds: Int { legs.reduce(0) { $0 + ($1.arr - $1.dep) } }

        func valid(for item: AIJourneyOffer, train: Bool) -> Bool {
            guard id == item.id, legs.count == 2, legs[0].id != legs[1].id,
                  legs[0].valid(day: item.start, offset: 5), legs[1].valid(day: item.end, offset: 3),
                  legs[0].arr < legs[1].dep,
                  legs[0].stops + legs[1].stops == item.stops,
                  stays.count == (item.medinaNights > 0 ? 2 : 1),
                  stays[0].valid("Makkah", item),
                  stays.count == 1 || (stays[1].valid("Madinah", item) && stays[1].id != stays[0].id)
            else { return false }
            if lines.isEmpty { return linesUnavailable == true }
            let keys = Set(lines.map(\.kind))
            guard linesUnavailable != true, lines.count <= 16, keys.count == lines.count,
                  keys.isSubset(of: Line.kinds), keys.contains("flight_roundtrip"), !keys.contains("flight_outbound"),
                  keys.contains("makkah_hotel"), keys.contains("madinah_hotel") == (item.medinaNights > 0),
                  keys.contains("haramain_train_addon") == train,
                  lines.allSatisfy({ (-1_000_000_000_000...1_000_000_000_000).contains($0.cents)
                      && ($0.cents >= 0 || $0.kind == "rounding") }) else { return false }
            return lines.reduce(0) { $0 + $1.cents } == item.totalCents
        }
    }

    let v: Int
    let draftId: String
    let revision: Int
    let items: [Item]

    static func safeID(_ id: String, limit: Int = 180) -> Bool {
        (1...limit).contains(id.utf8.count) && !id.contains("..") &&
        id.range(of: #"\A[A-Za-z0-9_-][A-Za-z0-9_.~-]*\z"#, options: .regularExpression) != nil
    }

    static func safeLabel(_ text: String?, _ limit: Int) -> Bool {
        guard let text else { return true }
        return (1...limit).contains(text.unicodeScalars.count) &&
            text.trimmingCharacters(in: .whitespacesAndNewlines) == text &&
            text.range(of: #"[\p{Cc}\p{Cf}\p{Zl}\p{Zp}<>]"#, options: .regularExpression) == nil
    }

    func valid(_ fields: AIJourneyFields, offers: [AIJourneyOffer]) -> Bool {
        v == 1 && draftId == fields.draftId && revision == fields.revision &&
        !offers.isEmpty && items.count == offers.count &&
        zip(items, offers).allSatisfy { $0.valid(for: $1, train: fields.train == true) }
    }
}

struct AIChoiceRequest: Encodable, Sendable {
    let v = 1
    let draftId: String
    let revision: Int
    let offerId: String
    let requestId: String
    let context: String
}

struct AIChoiceReceipt: Codable, Equatable, Sendable {
    let v: Int
    let draftId: String
    let revision: Int
    let offerId: String
    let requestId: String
    let receiptId: String
    let totalCents: Int
    let expiresAt: Int
}

struct AIChoice: Codable, Equatable, Sendable {
    let offerID: String
    let requestID: String
    var receipt: AIChoiceReceipt?
    init(offerID: String) {
        self.offerID = offerID
        requestID = UUID().uuidString.lowercased()
    }

    func valid(_ result: AIJourneyResult) -> Bool {
        guard let rich = result.rich, let item = result.offers.first(where: { $0.id == offerID }),
              Self.uuid(requestID) else { return false }
        guard let receipt else { return true }
        return receipt.v == 1 && receipt.draftId == rich.draftId && receipt.revision == rich.revision &&
            receipt.requestId == requestID && receipt.offerId == offerID && Self.uuid(receipt.receiptId) &&
            receipt.totalCents == item.totalCents && receipt.expiresAt == item.expiresAt
    }

    private static func uuid(_ id: String) -> Bool {
        id.utf8.count == 36 && id.range(of: #"\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z"#,
                                      options: .regularExpression) != nil
    }

    func request(for result: AIJourneyResult, now: Date) -> AIChoiceRequest? {
        guard let rich = result.rich, valid(result), receipt == nil, !result.expired(at: now) else { return nil }
        return AIChoiceRequest(draftId: rich.draftId, revision: rich.revision, offerId: offerID,
                               requestId: requestID, context: result.context)
    }
}

struct AITripOption: Identifiable, Sendable, Equatable {
    let offer: AIJourneyOffer
    let data: AIRichTrip.Item
    var id: String { offer.id }
    enum Sort: String, CaseIterable { case price, time, stars }

    static func list(_ result: AIJourneyResult, sort: Sort = .price) -> [Self] {
        guard let rich = result.rich else { return [] }
        return zip(result.offers, rich.items).map { Self(offer: $0, data: $1) }.sorted { a,b in
            switch sort {
            case .time:
                if a.data.flightSeconds != b.data.flightSeconds { return a.data.flightSeconds < b.data.flightSeconds }
            case .stars:
                if a.data.stays[0].stars != b.data.stays[0].stars { return a.data.stays[0].stars > b.data.stays[0].stars }
            case .price: break
            }
            return a.offer.totalCents < b.offer.totalCents
        }
    }

    func hotel(_ stay: AIRichTrip.Stay) -> String {
        stay.city == "Makkah" ? offer.makkahHotel : (offer.medinaHotel ?? "")
    }

    var orderedStays: [AIRichTrip.Stay] {
        offer.route == .madinahFirst ? Array(data.stays.reversed()) : data.stays
    }

    func dates(_ stay: AIRichTrip.Stay) -> (String, String) {
        guard let first = orderedStays.first, orderedStays.count == 2,
              let date = AIJourneyDays.date(offer.start),
              let change = AIJourneyDays.calendar.date(byAdding: .day,
                value: first.city == "Makkah" ? offer.makkahNights : offer.medinaNights, to: date)
        else { return (offer.start, offer.end) }
        let day = AIJourneyDays.day(change)
        return first.id == stay.id ? (offer.start, day) : (day, offer.end)
    }
}

/// Editable values are a proposal. Only submitted filters and checked Kepler
/// responses are recorded. Never infer an airport or choose dates on open.
struct AIJourneyEditor: Identifiable {
    let id = UUID()
    var origin = ""
    var start: Date?
    var end: Date?
    var adults = 1
    var children = 0
    var infants = 0
    var rooms = 1
    var route = AIJourneyRoute.makkah
    var direct = false
    var train = false
    var budget = ""
    var medinaNights = 1
    var budgetScope = AIJourneyBudget.group
    var amenity: AIJourneyAmenity?
    var minStars: Int?
    var hotelName: String?
    var maxWalkMeters: Int?
    var needsAccessibleRoom = false
    var requestedDays: Int?
    var extraFilters: Bool { amenity != nil || hotelName != nil || minStars != nil || maxWalkMeters != nil || needsAccessibleRoom }

    init(_ fields: AIJourneyFields? = nil) {
        guard let fields else { return }
        if let airport = fields.origin, AIJourneyQuery.origins.contains(airport) { origin = airport }
        start = fields.start.flatMap(AIJourneyDays.date)
        end = fields.end.flatMap(AIJourneyDays.date)
        adults = min(9, max(1, fields.adults ?? 1))
        children = min(8, max(0, fields.children ?? 0))
        infants = min(8, max(0, fields.infants ?? 0))
        rooms = min(9, max(1, fields.rooms ?? 1))
        route = fields.route ?? .makkah
        direct = fields.direct ?? false
        train = fields.train ?? false
        budgetScope = fields.budgetScope ?? .group
        amenity = fields.amenity
        minStars = fields.minStars
        hotelName = fields.hotelName
        maxWalkMeters = fields.maxWalkMeters
        needsAccessibleRoom = fields.needsAccessibleRoom ?? false
        requestedDays = fields.durationDays.flatMap { (2...31).contains($0) ? $0 : nil }
        budget = fields.budgetUsd.map { String($0) } ?? ""
        medinaNights = min(29, max(1, fields.medinaNights ?? 1))
    }

    var validParty: Bool { AIJourneyQuery.validParty(adults, children, infants, rooms) }
    var amount: Int? {
        // Accept localized decimal digits. Reject decimal points and signs
        // instead of changing an entered amount, e.g. 39.95 to 3995.
        let digits = budget.filter { !$0.isWhitespace }
        guard !digits.isEmpty, digits.count <= 7 else { return nil }
        var n = 0
        for digit in digits {
            guard digit.unicodeScalars.count == 1, let scalar = digit.unicodeScalars.first,
                  CharacterSet.decimalDigits.contains(scalar), let value = digit.wholeNumberValue else { return nil }
            n = n * 10 + value
        }
        return (1...1_000_000).contains(n) ? n : nil
    }
    var validBudget: Bool { budget.isEmpty || amount != nil }
    var nights: Int? {
        guard let start, let end else { return nil }
        return AIJourneyDays.nights(AIJourneyDays.day(start), AIJourneyDays.day(end))
    }
    func query(on now: Date) -> AIJourneyQuery? {
        guard let start, let end, validBudget else { return nil }
        let query = AIJourneyQuery(origin: origin, start: AIJourneyDays.day(start), end: AIJourneyDays.day(end),
                                   adults: adults, children: children, infants: infants, rooms: rooms,
                                   route: route, direct: direct, budgetUsd: amount,
                                   medinaNights: route == .makkah ? nil : medinaNights,
                                   train: route == .makkah ? nil : train,
                                   budgetScope: amount == nil ? nil : budgetScope,
                                   amenity: amenity, minStars: minStars,
                                   hotelName: hotelName, maxWalkMeters: maxWalkMeters,
                                   needsAccessibleRoom: needsAccessibleRoom ? true : nil)
        return query.isValid(after: AIJourneyDays.day(now)) ? query : nil
    }
}
#endif
