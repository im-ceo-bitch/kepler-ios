#if IUMRAH_AI_PILOT
import Foundation

enum TripFeed07Source: String, Hashable {
    case journey, reservation
}

/// A local presentation value, deliberately not Codable or a model tool result.
/// No bearer proof, identity, notes, contacts, wallet content or raw trip object.
struct TripFeed07Event: Identifiable, Hashable {
    let id: String
    let dateLocal: String
    let timeLocal: String?
    let title: String
    let location: String
    let kind: String?
    let executionState: String?
}

struct TripFeed07Snapshot: Hashable {
    let source: TripFeed07Source
    let numberLabel: String
    let phase: IumrahJourneyPhase
    let startDate: String
    let endDate: String
    let observedAt: Date
    /// Re-project at this instant, including when a fresh view becomes cached.
    let validUntil: Date
    let isFresh: Bool
    let itineraryObservedAt: Date?
    let itineraryFresh: Bool
    let events: [TripFeed07Event]
}

enum TripFeed07Policy {
    // In-memory only. Never outlive the booking proof, even when offline.
    static let fresh: TimeInterval = 180
    static let retained: TimeInterval = 3600

    struct Programme {
        let observedAt: Date
        let online: Bool
        let items: [BookingItineraryItem]
    }

    static func snapshot(source: TripFeed07Source, id: String, number: Int, phase: IumrahJourneyPhase,
                         startDate: String, endDate: String, observedAt: Date, deadline: Date,
                         online: Bool, programme: Programme?, now: Date) -> TripFeed07Snapshot? {
        guard number > 0, !id.isEmpty, id != "account", phase != .discovery,
              source != .reservation || phase == .verification,
              day(startDate), day(endDate), startDate <= endDate,
              admissible(observedAt, now: now), now < deadline, observedAt < deadline,
              deadline.timeIntervalSince(observedAt) <= retained + 60 else { return nil }

        // Tolerate limited clock skew for a labelled cache, never for advice.
        let statusFresh = online && observedAt <= now && now.timeIntervalSince(observedAt) < fresh
        var until = min(deadline, observedAt.addingTimeInterval(statusFresh ? fresh : retained))
        var checked: Date?
        var live = false
        var events = [TripFeed07Event]()
        if source == .journey, phase == .travel || phase == .ready,
           let programme, admissible(programme.observedAt, now: now), programme.observedAt < deadline,
           let rows = project(programme.items, id: id, start: startDate, end: endDate) {
            checked = programme.observedAt
            live = statusFresh && programme.online && programme.observedAt <= now && now.timeIntervalSince(programme.observedAt) < fresh
            until = min(until, programme.observedAt.addingTimeInterval(live ? fresh : retained))
            events = rows
        }
        return .init(source: source, numberLabel: String(format: "#%04lld", Int64(number)), phase: phase,
                     startDate: startDate, endDate: endDate, observedAt: observedAt, validUntil: until,
                     isFresh: statusFresh, itineraryObservedAt: checked, itineraryFresh: live, events: events)
    }

    private static func admissible(_ date: Date, now: Date) -> Bool {
        let age = now.timeIntervalSince(date)
        return age >= -60 && age < retained
    }

    /// Fixed-width ASCII, Gregorian dates only. Avoid allocating a DateFormatter
    /// per row or ever applying the phone's preferred calendar to a server day.
    private static func day(_ value: String) -> Bool {
        let parts = value.utf8.split(separator: 45, omittingEmptySubsequences: false)
        guard value.utf8.count == 10, parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy { (48...57).contains($0) } }) else { return false }
        let values = parts.map { $0.reduce(0) { $0 * 10 + Int($1 - 48) } }
        let year = values[0], month = values[1], date = values[2]
        guard year > 0, (1...12).contains(month) else { return false }
        let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        let lengths = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return (1...lengths[month-1]).contains(date)
    }

    private static func clock(_ value: String) -> Bool {
        guard value.utf8.count == 5 || value.utf8.count == 8 else { return false }
        let parts = value.utf8.split(separator: 58, omittingEmptySubsequences: false)
        return parts.enumerated().allSatisfy { index, part in
            guard part.count == 2, part.allSatisfy({ (48...57).contains($0) }) else { return false }
            return part.reduce(0) { $0 * 10 + Int($1 - 48) } < (index == 0 ? 24 : 60)
        }
    }

    private static func safe(_ text: String, max: Int) -> Bool {
        text.utf8.count <= max && text.unicodeScalars.allSatisfy {
            !$0.properties.isBidiControl && $0.properties.generalCategory != .control &&
            $0.properties.generalCategory != .lineSeparator && $0.properties.generalCategory != .paragraphSeparator
        }
    }

    /// Invalid scope or ambiguous rows invalidate the entire schedule, not the
    /// verified booking. Never silently move a cancelled event to a new time.
    private static func project(_ items: [BookingItineraryItem], id: String,
                                start: String, end: String) -> [TripFeed07Event]? {
        guard items.count <= 512 else { return nil }
        var seen = Set<String>()
        var result = [(Int, TripFeed07Event)]()
        for item in items {
            guard item.bookingID == id, !item.id.isEmpty, safe(item.id, max: 256),
                  seen.insert(item.id).inserted else { return nil }
            switch item.executionState {
            case nil, "planned", "confirmed", "in_progress": break
            case "completed", "cancelled", "canceled", "delayed", "rescheduled": continue
            default: return nil
            }
            guard day(item.dateLocal), start <= item.dateLocal, item.dateLocal <= end,
                  item.timeLocal.map(clock) != false,
                  safe(item.title, max: 768), safe(item.location, max: 512),
                  item.kind.map({ safe($0, max: 100) }) != false else { return nil }
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            let event = TripFeed07Event(id: item.id, dateLocal: item.dateLocal,
                timeLocal: item.timeLocal.map { String($0.prefix(5)) }, title: title,
                location: item.location.trimmingCharacters(in: .whitespacesAndNewlines),
                kind: item.kind, executionState: item.executionState)
            result.append((item.sortOrder, event))
        }
        result.sort { a, b in
            let left = (a.1.dateLocal, a.1.timeLocal ?? "24:00", a.0, a.1.id)
            let right = (b.1.dateLocal, b.1.timeLocal ?? "24:00", b.0, b.1.id)
            return left < right
        }
        return result.map { $0.1 }
    }
}
#endif
