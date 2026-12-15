import Foundation

/// Read-only preparation facts. Neither a timer nor a local checklist can
/// advance the booking, or imply that a supplier has confirmed a service.
enum IumrahPreparationPolicy {
    struct Requirement: Equatable {
        let key: String
        let kind: String
        let ready: Bool
        let state: String?
    }
    enum Readiness: Equatable { case unknown, pending, ready, attention }
    struct Summary: Equatable {
        let total: Int
        let ready: Int
        let attention: Int
    }
    static func acceptsCheckout(phase: IumrahJourneyPhase, status: String?, ok: Bool) -> Bool {
        [.preparation, .ready].contains(phase) && ok && status.map { IumrahJourneyBookingStatus($0).phase == phase } == true
    }
    static func normalized(_ raw: String?) -> String {
        (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
    static func readiness(_ item: Requirement) -> Readiness {
        if ["refused", "rejected", "failed", "revoked", "cancelled", "canceled"].contains(normalized(item.state)) { return .attention }
        return item.ready ? .ready : .pending
    }
    static func unique(_ items: [Requirement]) -> [Requirement] {
        // A contradictory duplicate must not increase the readiness count.
        var result: [Requirement] = []
        for key in Set(items.map(\.key)).sorted() where !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let group = items.filter { $0.key == key }
            guard let first = group.first else { continue }
            if group.allSatisfy({ $0 == first }) { result.append(first) }
            else { result.append(.init(key: key, kind: first.kind, ready: false, state: "failed")) }
        }
        return result
    }
    static func summary(_ items: [Requirement]) -> Summary? {
        let values = unique(items)
        guard !values.isEmpty else { return nil }
        return .init(total: values.count, ready: values.filter { readiness($0) == .ready }.count,
                     attention: values.filter { readiness($0) == .attention }.count)
    }
    static func group(_ items: [Requirement], kind: String) -> Readiness {
        let keys = Set(items.filter { normalized($0.kind) == normalized(kind) }.map(\.key))
        let matching = unique(items).filter { keys.contains($0.key) }
        guard !matching.isEmpty else { return .unknown }
        if matching.contains(where: { readiness($0) == .attention }) { return .attention }
        return matching.allSatisfy { readiness($0) == .ready } ? .ready : .pending
    }
    static func nextFlight(outbound: Date?, inbound: Date?, now: Date) -> Bool? {
        // true = outbound, false = return; no future flight is not a countdown.
        let choices = [(true, outbound), (false, inbound)].compactMap { pair -> (Bool, Date)? in
            guard let date = pair.1, date.timeIntervalSince1970.isFinite, date > now else { return nil }
            return (pair.0, date)
        }
        return choices.min { $0.1 < $1.1 }?.0
    }
    static func countdown(_ date: Date, now: Date) -> Int? {
        let seconds = date.timeIntervalSince(now)
        guard seconds.isFinite, seconds > 0 else { return nil }
        return Int(min(ceil(seconds / 60), Double(Int32.max)))
    }
    enum ChecklistItem: String, CaseIterable {
        case documents, baggage, ihram, essentials, communication, meeting
        var title: String {
            switch self {
            case .documents: return "Проверить документы всех паломников"
            case .baggage: return "Уточнить нормы багажа и правила регистрации"
            case .ihram: return "Подготовить одежду для умры"
            case .essentials: return "Собрать личные вещи и необходимые лекарства"
            case .communication: return "Подготовить мобильную связь и зарядные устройства"
            case .meeting: return "Уточнить место встречи и контакты команды"
            }
        }
    }
    static func checklist(_ raw: String) -> Set<ChecklistItem> {
        Set(raw.split(separator: ",").compactMap { ChecklistItem(rawValue: String($0)) })
    }
    static func encodeChecklist(_ items: Set<ChecklistItem>) -> String {
        items.map(\.rawValue).sorted().joined(separator: ",")
    }
}
