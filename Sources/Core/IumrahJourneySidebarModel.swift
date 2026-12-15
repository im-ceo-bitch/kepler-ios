import Foundation

/// Sidebar projection, not a second booking store. All input must already be scoped.
enum IumrahSidebarGroup: Hashable {
    case phase(IumrahJourneyPhase), unknown, inactive
    static let order: [Self] = [.phase(.travel), .phase(.ready), .phase(.preparation), .phase(.payment), .phase(.verification), .unknown, .phase(.completed), .inactive]
    var title: String {
        switch self {
        case .phase(let phase): return phase == .completed ? "Завершённые поездки" : phase.title
        case .unknown: return "Требуется уточнение статуса"
        case .inactive: return "Неактивные бронирования"
        }
    }
    init?(status: IumrahJourneyBookingStatus) {
        switch status {
        case .phase(.discovery): return nil
        case .phase(let phase): self = .phase(phase)
        case .unknown: self = .unknown
        case .inactive: self = .inactive
        }
    }
}

struct IumrahSidebarIndex {
    let candidates: [IumrahJourneyCandidate]
    init(_ candidates: [IumrahJourneyCandidate]) {
        var seen = Set<String>()
        self.candidates = candidates.sorted { a, b in
            if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt }
            if a.startDate != b.startDate { return a.startDate < b.startDate }
            return a.id < b.id
        }.filter { seen.insert($0.id).inserted }
    }
    func members(of group: IumrahSidebarGroup) -> [IumrahJourneyCandidate] {
        candidates.filter { IumrahSidebarGroup(status: $0.status) == group }.sorted { a, b in
            switch group {
            case .phase(.completed), .inactive: if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt }
            default:
                if a.startDate.isEmpty != b.startDate.isEmpty { return !a.startDate.isEmpty }
                if a.startDate != b.startDate { return a.startDate < b.startDate }
                if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt }
            }
            return a.id < b.id
        }
    }
    var nonemptyGroups: [IumrahSidebarGroup] { IumrahSidebarGroup.order.filter { !members(of: $0).isEmpty } }
    func pinnedIDs(where contains: (String) -> Bool) -> [String] {
        candidates.map(\.id).filter(contains)
    }
}

/// The preview is informational only. It contains no real booking ID or payload.
struct IumrahSidebarPreviewCopy: Equatable {
    let title: String
    let subtitle: String
    let sections: [String]
    init(phase: IumrahJourneyPhase) {
        switch phase {
        case .discovery:
            title = "Ваше путешествие начинается здесь."
            subtitle = "Индивидуальная умра для всей семьи."
            sections = ["Конфигуратор", "Динамические пакеты", "Отели и рейсы"]
        case .verification:
            title = "Проверяем вашу поездку."
            subtitle = "Уточняем доступность выбранных услуг."
            sections = ["Проверка наличия", "Состав поездки", "Последние обновления"]
        case .payment:
            title = "Ваша поездка подтверждена."
            subtitle = "Завершите оформление индивидуальной умры."
            sections = ["Данные паломников", "Условия бронирования", "Оплата"]
        case .preparation:
            title = "Готовим вашу умру."
            subtitle = "Подготовка документов и услуг."
            sections = ["Оформление виз", "Выписка билетов", "Подготовка к умре"]
        case .ready:
            title = "Ваша умра готова."
            subtitle = "Ваше путешествие уже близко."
            sections = ["Ближайший рейс", "Документы", "Перед отправлением"]
        case .travel:
            title = "Ассаляму алейкум."
            subtitle = "Сосредоточьтесь на поклонении."
            sections = ["Сегодня", "Маршрут", "Время молитв и погода"]
        case .completed:
            title = "Пусть Аллах примет вашу умру."
            subtitle = "Ваше путешествие завершено."
            sections = ["История путешествия", "Архив документов", "Обратная связь"]
        }
    }
}

/// Injectable digest so persistence and isolation can be tested without an Apple SDK.
struct IumrahSidebarPinPreferences {
    let defaults: UserDefaults
    let digest: (String) -> String
    private func key(_ owner: String) -> String { "iumrah.sidebar.pins.v1." + digest(owner) }
    private func entry(_ id: String, _ owner: String) -> String { digest(owner + "\u{0}" + id) }
    func contains(_ id: String, owner: String?) -> Bool {
        guard let owner else { return false }
        return (defaults.stringArray(forKey: key(owner)) ?? []).contains(entry(id, owner))
    }
    @discardableResult
    func toggle(_ id: String, owner: String?, allowedIDs: Set<String>) -> Bool {
        guard let owner, allowedIDs.contains(id) else { return false }
        var entries = Set(defaults.stringArray(forKey: key(owner)) ?? [])
        let value = entry(id, owner)
        if entries.contains(value) { entries.remove(value) } else { entries.insert(value) }
        defaults.set(entries.sorted(), forKey: key(owner))
        return true
    }
}
