import SwiftUI

/// The panel belongs to a particular booking. Revealing a different trip
/// must never briefly mount the previous trip’s itinerary or checkout.
enum IumrahTripPanel: Hashable, CaseIterable {
    case status, package, schedule

    func title(_ language: AppSettingsStore.Language) -> String {
        switch self {
        case .status:
            return IumrahNavigationCopy.text(language, "Статус", "Status", "Holat", "Ҳолат",
                                             "الحالة", "Durum", "Status", "Status")
        case .package:
            return IumrahNavigationCopy.text(language, "Состав поездки", "Trip details", "Safar tarkibi", "Сафар таркиби",
                                             "تفاصيل الرحلة", "Seyahat içeriği", "Detail perjalanan", "Butiran perjalanan")
        case .schedule:
            return IumrahNavigationCopy.text(language, "Расписание", "Schedule", "Jadval", "Жадвал",
                                             "الجدول", "Program", "Jadwal", "Jadual")
        }
    }

    var symbol: String {
        switch self {
        case .status: return "list.bullet.circle"
        case .package: return "suitcase"
        case .schedule: return "calendar"
        }
    }
}

struct IumrahTripRoute: Equatable {
    let id: String
    let panel: IumrahTripPanel

    func panel(for bookingID: String?) -> IumrahTripPanel {
        id == bookingID ? panel : .status
    }
}

enum IumrahTripShortcut: Hashable {
    case find, saved, lovedOnes, airport

    static func available(hasActiveBooking: Bool) -> [Self] {
        hasActiveBooking ? [.airport, .lovedOnes] : [.find, .saved, .lovedOnes, .airport]
    }

    func title(_ language: AppSettingsStore.Language) -> String {
        switch self {
        case .find:
            return IumrahNavigationCopy.text(language, "Найти бронь", "Find booking", "Bronni topish", "Бронни топиш",
                                             "البحث عن حجز", "Rezervasyon bul", "Cari pesanan", "Cari tempahan")
        case .saved: return IumrahNavigationCopy.saved(language)
        case .lovedOnes:
            return IumrahNavigationCopy.text(language, "Близкие", "Loved ones", "Yaqinlar", "Яқинлар",
                                             "الأحباء", "Yakınlar", "Orang terdekat", "Orang tersayang")
        case .airport: return IumrahNavigationCopy.airport(language)
        }
    }

    var symbol: String {
        switch self {
        case .find: return "magnifyingglass"
        case .saved: return "bookmark"
        case .lovedOnes: return "person.2"
        case .airport: return "list.bullet.rectangle"
        }
    }
}

extension IumrahHeaderPills {
    init(hasActiveBooking: Bool, language: AppSettingsStore.Language,
         selection: IumrahTripPanel, onPanel: @escaping (IumrahTripPanel) -> Void,
         onShortcut: @escaping (IumrahTripShortcut) -> Void) {
        let panels = hasActiveBooking ? IumrahTripPanel.allCases : []
        let shortcuts = IumrahTripShortcut.available(hasActiveBooking: hasActiveBooking)
        self.init(
            labels: panels.map { $0.title(language) } + shortcuts.map { $0.title(language) },
            symbols: panels.map(\.symbol) + shortcuts.map(\.symbol),
            selection: panels.firstIndex(of: selection)
        ) { index in
            if panels.indices.contains(index) {
                onPanel(panels[index])
            } else if shortcuts.indices.contains(index - panels.count) {
                onShortcut(shortcuts[index - panels.count])
            }
        }
    }
}

extension IumrahJourneyBookingStatus {
    /// Creation precedes verification. Do not infer milestones from dates.
    var timelineIndex: Int? {
        switch self {
        case .phase(.verification): return 1
        case .phase(.payment): return 2
        case .phase(.preparation): return 3
        case .phase(.ready): return 4
        case .phase(.travel): return 5
        case .phase(.completed): return 6
        case .phase(.discovery), .inactive, .unknown: return nil
        }
    }
}
