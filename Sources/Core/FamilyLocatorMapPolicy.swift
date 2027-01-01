import Foundation

enum FamilyLocatorMapLayer: String, CaseIterable {
    case position, plan, history
}

enum FamilyLocatorMapStatus {
    case closed, paused, unavailable, recent, stale
}

/// A rendering projection, always reconstructed from the currently authenticated
/// inbox. Never aggregate the grants of people on the same booking.
struct FamilyLocatorMapRow: Identifiable {
    let person: FamilyHomePerson
    let point: FamilySharedPoint?
    let status: FamilyLocatorMapStatus
    let places: [FamilyLocatorPlace]
    let signal: FamilySharedDetails.Signal?
    let sessionEnd: Date?
    var id: String { person.id }
    var item: FamilyAccessItem { person.item }

    init?(_ person: FamilyHomePerson, now: Date) {
        let item = person.item
        guard item.state == "active", (item.deadline ?? .distantFuture) > now,
              item.access.isValid else { return nil }
        self.person = person
        let grant = item.access
        let details = item.paused ? nil : item.details?.filtered(by: grant, now: now)
        places = details?.places ?? []
        signal = details?.signal
        let end = item.locationUntil.map { Date(timeIntervalSince1970: $0 / 1000) }
        let expired = end.map { $0 <= now } ?? false
        sessionEnd = !item.paused && grant.allows(.location) && !expired ? end : nil
        if item.paused || grant.locationPaused {
            status = .paused
        } else if !grant.allows(.location) {
            status = .closed
        } else if !expired, let fix = details?.location, fix.usable(at: now) {
            point = fix
            status = now.timeIntervalSince1970 - fix.measuredAt / 1000 < 300 ? .recent : .stale
            return
        } else {
            status = .unavailable
        }
        point = nil
    }

    static func current(_ rows: [Self], requested: String?, layer: FamilyLocatorMapLayer) -> Self? {
        // A withdrawn selection must not silently switch the recipient of a request.
        if let requested { return rows.first { $0.id == requested } }
        if layer == .plan, let route = rows.first(where: { !$0.places.isEmpty }) { return route }
        return rows.first { $0.signal?.kind == "help" } ?? rows.first { $0.point != nil } ?? rows.first
    }

    func permits(_ right: FamilyRight, now: Date) -> Bool {
        item.state == "active" && !item.paused && item.access.allows(right)
            && (item.deadline ?? .distantFuture) > now
    }

    func contact(_ right: FamilyRight, now: Date) -> URL? {
        guard right == .call || right == .message, permits(right, now: now),
              let value = item.details?.phone, value.first == "+",
              (8...16).contains(value.utf8.count), value.dropFirst().first != "0",
              value.utf8.dropFirst().allSatisfy({ (48...57).contains($0) }) else { return nil }
        return URL(string: (right == .call ? "tel:" : "sms:") + value)
    }

    /// Clearing the last fix, ending the live session or changing revision must
    /// tear down the old history view, even for the same invitation.
    func historyLease(now: Date) -> FamilyLocatorMapLease? {
        guard permits(.history, now: now), let point, point.usable(at: now),
              (sessionEnd ?? .distantFuture) > now, item.version != nil else { return nil }
        return FamilyLocatorMapLease(id: id, revision: item.revision, until: item.locationUntil)
    }

    func samples(_ points: [FamilySharedPoint], hours: Int, now: Date) -> [FamilySharedPoint] {
        guard [1, 8, 24].contains(hours), historyLease(now: now) != nil else { return [] }
        let oldest = (now.timeIntervalSince1970 - Double(hours) * 3600) * 1000
        var seen = Set<Double>()
        return points.compactMap { sample -> FamilySharedPoint? in
            guard sample.usable(at: now), sample.measuredAt > oldest,
                  seen.insert(sample.measuredAt).inserted else { return nil }
            var value = sample
            value.batteryPercent = nil
            return value
        }.sorted { $0.measuredAt < $1.measuredAt }
    }
}

struct FamilyLocatorMapLease: Hashable {
    let id: String
    let revision: Int
    let until: Double?
}

/// A limited number of dots on screen. Never draw a route through a gap,
/// interpolate missing fixes, or substitute a planned waypoint.
enum FamilyLocatorMapTrail {
    static func dots(_ sorted: [FamilySharedPoint], limit: Int = 80) -> [FamilySharedPoint] {
        guard limit >= 2 else { return [] }
        guard sorted.count > limit else { return sorted }
        return (0..<limit).map { sorted[$0 * (sorted.count - 1) / (limit - 1)] }
    }
}

struct FamilyLocatorMapAnchor {
    let latitude: Double
    let longitude: Double
    let radius: Double

    init(_ point: FamilySharedPoint) {
        latitude = point.latitude
        longitude = point.longitude
        radius = point.accuracyMeters
    }

    init(_ place: FamilyLocatorPlace) {
        latitude = place.latitude
        longitude = place.longitude
        radius = place.kind == "city" ? 8_000 : place.kind == "airport" ? 2_000 : 100
    }
}

struct FamilyLocatorMapBounds: Equatable {
    let latitude: Double
    let longitude: Double
    let latitudeDelta: Double
    let longitudeDelta: Double

    // Neutral regional overview, deliberately without a marker.
    static let overview = Self(latitude: 23.5, longitude: 42, latitudeDelta: 9, longitudeDelta: 8)

    static func fit(_ anchors: [FamilyLocatorMapAnchor]) -> Self? {
        guard !anchors.isEmpty else { return nil }
        var low = 90.0, high = -90.0, margin = 0.0
        var angles: [Double] = []
        for value in anchors {
            guard (-90...90).contains(value.latitude), (-180...180).contains(value.longitude),
                  (0...100_000).contains(value.radius) else { return nil }
            let spread = max(320, value.radius) / 111_000
            low = min(low, value.latitude - spread)
            high = max(high, value.latitude + spread)
            margin = max(margin, spread / max(0.02, cos(value.latitude * .pi / 180)))
            angles.append(value.longitude < 0 ? value.longitude + 360 : value.longitude)
        }
        // Complement of the largest empty arc handles families across the date line.
        angles.sort()
        var start = angles[0], gap = 0.0
        for i in angles.indices {
            let next = i + 1 == angles.count ? angles[0] + 360 : angles[i + 1]
            if next - angles[i] > gap {
                start = next
                gap = next - angles[i]
            }
        }
        let span = 360 - gap
        let center = (start + span / 2 + 180).truncatingRemainder(dividingBy: 360) - 180
        return .init(latitude: max(-85, min(85, (low + high) / 2)), longitude: center,
                     latitudeDelta: min(170, (high - low) * 1.55),
                     longitudeDelta: min(359, (span + margin * 2) * 1.4))
    }
}

enum FamilyLocatorMapDetent: Int, CaseIterable {
    case compact, middle, expanded

    func height(in available: Double, largeText: Bool) -> Double {
        let height = max(0, available)
        let compact = min(largeText ? 136 : 112, height * 0.45)
        let expanded = max(compact, height - min(90, height * 0.21))
        switch self {
        case .compact: return compact
        case .middle: return min(expanded, max(compact + 32, min(largeText ? 442 : 340, height * 0.53)))
        case .expanded: return expanded
        }
    }

    func target(in available: Double, largeText: Bool, translation: Double, predicted: Double) -> Self {
        let net = translation + min(165, max(-165, predicted - translation)) * 0.55
        let proposal = height(in: available, largeText: largeText) - net
        return Self.allCases.min {
            abs($0.height(in: available, largeText: largeText) - proposal)
                < abs($1.height(in: available, largeText: largeText) - proposal)
        } ?? self
    }
}
