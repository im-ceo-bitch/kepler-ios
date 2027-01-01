import Foundation

/// A reusable choice, never a quote or source booking. No free-form annotations,
/// dates of travel, party sizes, live status, owner credentials or identities.
struct FamilyPackageTemplate: Codable, Hashable, Sendable {
    struct Flight: Codable, Hashable, Sendable {
        let direction: String
        let number, airline, origin, destination: String?

        init(direction: String, number: String? = nil, airline: String? = nil,
             origin: String? = nil, destination: String? = nil) {
            self.direction = direction
            self.number = number
            self.airline = airline
            self.origin = origin
            self.destination = destination
        }
    }

    struct Hotel: Codable, Hashable, Sendable {
        let city, name: String
        let nights: Int?
        init(city: String, name: String, nights: Int? = nil) {
            self.city = city
            self.name = name
            self.nights = nights
        }
    }

    let route: [String]
    let nights: Int?
    let flights: [Flight]
    let hotels: [Hotel]
    let transfers: [String]
    let guide: Bool?
    let extras: [String]

    init(route: [String] = [], nights: Int? = nil, flights: [Flight] = [], hotels: [Hotel] = [],
         transfers: [String] = [], guide: Bool? = nil, extras: [String] = []) {
        self.route = route
        self.nights = nights
        self.flights = flights.sorted { $0.direction == "outbound" && $1.direction != "outbound" }
        self.hotels = hotels.sorted { $0.city < $1.city }
        self.transfers = transfers.sorted()
        self.guide = guide
        self.extras = extras.sorted()
    }

    private enum CodingKeys: String, CodingKey {
        case route, nights, flights, hotels, transfers, guide, extras
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(route: values.decodeIfPresent([String].self, forKey: .route) ?? [],
                      nights: values.decodeIfPresent(Int.self, forKey: .nights),
                      flights: values.decodeIfPresent([Flight].self, forKey: .flights) ?? [],
                      hotels: values.decodeIfPresent([Hotel].self, forKey: .hotels) ?? [],
                      transfers: values.decodeIfPresent([String].self, forKey: .transfers) ?? [],
                      guide: values.decodeIfPresent(Bool.self, forKey: .guide),
                      extras: values.decodeIfPresent([String].self, forKey: .extras) ?? [])
        guard valid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                     debugDescription: "Invalid package options"))
        }
    }

    var valid: Bool {
        func airport(_ code: String) -> Bool {
            code.utf8.count == 3 && code.utf8.allSatisfy { (65...90).contains($0) }
        }
        func duration(_ value: Int) -> Bool { (1...120).contains(value) }
        func name(_ raw: String) -> Bool {
            guard (2...80).contains(raw.unicodeScalars.count),
                  !raw.uppercased().contains("IUM-"), raw.contains(where: \.isLetter),
                  raw.unicodeScalars.filter({ (48...57).contains($0.value) }).count <= 3,
                  raw.split(separator: " ").allSatisfy({ $0.unicodeScalars.count <= 28 }) else { return false }
            return raw.unicodeScalars.allSatisfy {
                $0.properties.isAlphabetic || (48...57).contains($0.value) || " '’-&()·".unicodeScalars.contains($0)
            }
        }
        func flightNumber(_ raw: String) -> Bool {
            let list = raw.components(separatedBy: " · ")
            guard (1...4).contains(list.count) else { return false }
            return list.allSatisfy { code in
                let chars = Array(code.utf8)
                guard (3...8).contains(chars.count),
                      chars.allSatisfy({ (65...90).contains($0) || (48...57).contains($0) }) else { return false }
                return (2...3).contains { prefix in
                    guard chars.prefix(prefix).contains(where: { (65...90).contains($0) }) else { return false }
                    var tail = chars.dropFirst(prefix)
                    if let last = tail.last, (65...90).contains(last) { tail = tail.dropLast() }
                    return (1...4).contains(tail.count) && tail.allSatisfy { (48...57).contains($0) }
                }
            }
        }
        func allowed(_ values: [String], _ choices: Set<String>) -> Bool {
            Set(values).count == values.count && Set(values).isSubset(of: choices)
        }
        guard route.isEmpty || (route.count == 3 && route.allSatisfy(airport)),
              nights.map(duration) != false, nights == nil || !route.isEmpty,
              allowed(flights.map(\.direction), ["outbound", "inbound"]),
              allowed(hotels.map(\.city), ["makkah", "madinah"]),
              allowed(transfers, ["transfer", "haramain", "vip"]),
              allowed(extras, ["visa", "meals", "esim", "ziyaratMakkah", "ziyaratMadinah"]),
              hotels.allSatisfy({ name($0.name) && $0.nights.map(duration) != false }),
              !route.isEmpty || !flights.isEmpty || !hotels.isEmpty || !transfers.isEmpty || guide != nil || !extras.isEmpty
        else { return false }
        return flights.allSatisfy { item in
            (item.number != nil || item.airline != nil || item.origin != nil || item.destination != nil) &&
            item.origin.map(airport) != false && item.destination.map(airport) != false &&
            item.airline.map(name) != false && item.number.map(flightNumber) != false
        }
    }
}
