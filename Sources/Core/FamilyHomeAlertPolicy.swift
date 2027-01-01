import Foundation

enum FamilyAlertCategory: String, CaseIterable, Identifiable, Sendable {
    case reminders, changes, messages, arrivals
    var id: Self { self }

    func permits(_ item: FamilyAccessItem) -> Bool {
        guard item.state == "active", !item.paused, item.access.allows(.notifications) else { return false }
        let grant = item.access
        switch self {
        case .reminders:
            return grant.allows(.nextEvents) && grant.allows(.route) &&
                (grant.allows(.flights) || grant.allows(.hotels) || grant.allows(.transfers))
        case .changes: return grant.allows(.pastEvents) && grant.allows(.flights) && grant.allows(.route)
        case .messages: return grant.allows(.signals)
        case .arrivals: return grant.allows(.arrivals)
        }
    }
}

struct FamilyAlertPlan: Equatable, Sendable {
    let reminders: [FamilyHomeEvent]
    let updates: [FamilyHomeEvent]
    var all: [FamilyHomeEvent] { updates + reminders }

    static func make(_ snapshot: FamilyHomeSnapshot,
                     subscribed: (String, FamilyAlertCategory) -> Bool) -> Self {
        func accepts(_ event: FamilyHomeEvent, _ category: FamilyAlertCategory) -> Bool {
            guard event.notificationAllowed else { return false }
            return event.alertOwners.contains { id in
                guard let person = snapshot.person(id: id), category.permits(person.item),
                      subscribed(id, category) else { return false }
                if category == .reminders, let end = person.item.deadline, end <= event.at { return false }
                return true
            }
        }
        let upcoming = snapshot.upcoming.filter { accepts($0, .reminders) }
        let updates = (snapshot.help + snapshot.recent).filter { event in
            switch event.source {
            case .personal: return accepts(event, .messages)
            case .device: return accepts(event, .arrivals)
            case .carrier, .change: return accepts(event, .changes)
            case .schedule: return false
            }
        }
        return .init(reminders: upcoming, updates: updates)
    }

    // Keep room in the system's queue for prayer and other app notifications.
    // A reminder is generated only before an event, never as proof it happened.
    func scheduled(at now: Date) -> [(event: FamilyHomeEvent, fire: Date)] {
        reminders.compactMap { event in
            let fire = event.at.addingTimeInterval(-600)
            return fire.timeIntervalSince(now) >= 1 ? (event, fire) : nil
        }.prefix(12).map { $0 }
    }
}
