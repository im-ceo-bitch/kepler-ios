import Foundation

enum FamilyLocationLength: Int, CaseIterable, Sendable {
    case hour = 1, eightHours = 8, day = 24

    func end(for item: FamilyAccessItem, at now: Date) -> Date? {
        guard let grantEnd = item.deadline, grantEnd > now else { return nil }
        let cap = min(grantEnd, now.addingTimeInterval(TimeInterval(rawValue * 3_600)))
        return Date(timeIntervalSince1970: floor(cap.timeIntervalSince1970 * 1_000) / 1_000)
    }
}

/// Ephemeral consent for one recipient. The wall deadline cannot outlive the
/// grant, and clock changes or suspension cannot extend the chosen duration.
struct FamilyLocationPermit {
    typealias Instant = ContinuousClock.Instant
    let id: String
    let revision: Int
    let grant: FamilyGrant
    let inBackground: Bool
    private(set) var until: Date
    private(set) var confirmedAt: Date?
    private(set) var lastDelivery: Date?
    private(set) var interrupted: Instant?
    private(set) var expires: Instant
    private var nextAttempt: Instant
    private var lastMeasurement: Double?

    init?(_ item: FamilyAccessItem, length: FamilyLocationLength, inBackground: Bool,
          now: Date = .now, clock: Instant = .now) {
        guard Self.allows(item, at: now), let version = item.version,
              (item.locationUntil ?? 0) <= now.timeIntervalSince1970 * 1_000,
              let end = length.end(for: item, at: now), end > now else { return nil }
        self.id = item.id
        self.revision = version
        self.grant = item.access
        self.inBackground = inBackground
        self.until = end
        self.expires = clock.advanced(by: .seconds(end.timeIntervalSince(now)))
        self.nextAttempt = clock
    }

    static func allows(_ item: FamilyAccessItem, at now: Date) -> Bool {
        item.state == "active" && !item.paused && item.canSendLocation == true &&
        item.access.isValid && item.access.allows(.location) && item.version != nil &&
        (item.deadline ?? .distantPast) > now
    }

    func matches(_ item: FamilyAccessItem, now: Date = .now, clock: Instant = .now) -> Bool {
        guard Self.allows(item, at: now), id == item.id, revision == item.version,
              grant == item.access, let end = item.deadline, until <= end,
              now < until, clock < expires else { return false }
        if confirmedAt != nil {
            guard let other = item.locationUntil else { return false }
            // Consecutive streams clipped to one trip end can differ by just one millisecond.
            return other == (until.timeIntervalSince1970 * 1_000).rounded()
        }
        return true
    }

    mutating func confirm(until end: Date, now: Date = .now, clock: Instant = .now) -> Bool {
        guard confirmedAt == nil, end > now, end.timeIntervalSince(until) <= 0.001,
              clock < expires else { return false }
        confirmedAt = now
        until = min(end, until)
        expires = min(expires, clock.advanced(by: .seconds(until.timeIntervalSince(now))))
        return true
    }

    /// One in-flight upload per link, no position queue or last coordinate cache.
    /// The battery sensor is sampled only for a permitted, dispatchable point.
    mutating func prepare(_ point: FamilySharedPoint, lowPower: Bool, now: Date = .now,
                          clock: Instant = .now, battery: () -> Int?) -> FamilySharedPoint? {
        guard let start = confirmedAt, now < until, clock < expires, clock >= nextAttempt,
              !timedOut(at: clock), point.usable(at: now, forSending: true),
              point.measuredAt > start.timeIntervalSince1970 * 1_000,
              point.measuredAt > (lastMeasurement ?? 0),
              point.measuredAt < until.timeIntervalSince1970 * 1_000,
              now.timeIntervalSince1970 - point.measuredAt / 1_000 < 60 else { return nil }
        nextAttempt = clock.advanced(by: .seconds(lowPower ? 90 : 30))
        lastMeasurement = point.measuredAt
        var filtered = point
        filtered.batteryPercent = nil
        if grant.allows(.battery), let value = battery(), (0...100).contains(value) {
            filtered.batteryPercent = value
        }
        return filtered
    }

    mutating func delivered(at time: Date) {
        interrupted = nil
        lastDelivery = time
    }

    mutating func interrupt(at clock: Instant = .now) {
        if interrupted == nil { interrupted = clock }
    }

    func timedOut(at clock: Instant = .now) -> Bool {
        if let interrupted { return clock - interrupted >= .seconds(300) }
        return false
    }
}
