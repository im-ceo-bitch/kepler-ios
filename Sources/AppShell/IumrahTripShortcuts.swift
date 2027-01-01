import SwiftUI

/// Inline content under the Trips header. The airport and family panels
/// remain available even when a booking isn't required.
enum IumrahTripPanel: Hashable, CaseIterable {
    case status, package, airport, lovedOnes, schedule

    static func available(hasActiveBooking: Bool) -> [Self] {
        hasActiveBooking ? [.status, .package, .airport, .lovedOnes, .schedule] : [.lovedOnes, .airport]
    }

    func title(_ language: AppSettingsStore.Language) -> String {
        switch self {
        case .status:
            return IumrahNavigationCopy.text(language, "Статус", "Status", "Holat", "Ҳолат",
                                             "الحالة", "Durum", "Status", "Status")
        case .package:
            return IumrahNavigationCopy.text(language, "Состав поездки", "Trip details", "Safar tarkibi", "Сафар таркиби",
                                             "تفاصيل الرحلة", "Seyahat içeriği", "Detail perjalanan", "Butiran perjalanan")
        case .airport: return IumrahNavigationCopy.airport(language)
        case .lovedOnes:
            return IumrahNavigationCopy.text(language, "Близкие", "Loved ones", "Yaqinlar", "Яқинлар",
                                             "الأحباء", "Yakınlar", "Orang terdekat", "Orang tersayang")
        case .schedule:
            return IumrahNavigationCopy.text(language, "Расписание", "Schedule", "Jadval", "Жадвал",
                                             "الجدول", "Program", "Jadwal", "Jadual")
        }
    }

    var symbol: String {
        switch self {
        case .status: return "clock"
        case .package: return "suitcase"
        case .airport: return "airplane"
        case .lovedOnes: return "person.2"
        case .schedule: return "calendar"
        }
    }
}

struct IumrahTripRoute: Equatable {
    // A nil id scopes the selection to the empty Trips screen.
    let id: String?
    let panel: IumrahTripPanel

    func panel(for bookingID: String?) -> IumrahTripPanel {
        guard id == bookingID, IumrahTripPanel.available(hasActiveBooking: id != nil).contains(panel) else {
            return .status
        }
        return panel
    }

    /// Guests can tap the same service again to return to the empty state.
    static func selecting(_ panel: IumrahTripPanel, bookingID: String?, current: IumrahTripPanel) -> Self? {
        if bookingID == nil && current == panel { return nil }
        return Self(id: bookingID, panel: panel)
    }
}

/// These two actions push independent flows. All other pills select panels.
enum IumrahTripShortcut: Hashable {
    case find, saved

    func title(_ language: AppSettingsStore.Language) -> String {
        switch self {
        case .find:
            return IumrahNavigationCopy.text(language, "Найти бронь", "Find booking", "Bronni topish", "Бронни топиш",
                                             "البحث عن حجز", "Rezervasyon bul", "Cari pesanan", "Cari tempahan")
        case .saved: return IumrahNavigationCopy.saved(language)
        }
    }

    var symbol: String {
        switch self {
        case .find: return "magnifyingglass"
        case .saved: return "bookmark"
        }
    }
}

extension IumrahHeaderPills {
    init(hasActiveBooking: Bool, language: AppSettingsStore.Language,
         selection: IumrahTripPanel, onPanel: @escaping (IumrahTripPanel) -> Void,
         onShortcut: @escaping (IumrahTripShortcut) -> Void) {
        let shortcuts: [IumrahTripShortcut] = hasActiveBooking ? [] : [.find, .saved]
        let panels = IumrahTripPanel.available(hasActiveBooking: hasActiveBooking)
        self.init(
            labels: shortcuts.map { $0.title(language) } + panels.map { $0.title(language) },
            symbols: shortcuts.map(\.symbol) + panels.map(\.symbol),
            selection: panels.firstIndex(of: selection).map { shortcuts.count + $0 }
        ) { index in
            if shortcuts.indices.contains(index) {
                onShortcut(shortcuts[index])
            } else if index >= shortcuts.count && panels.indices.contains(index - shortcuts.count) {
                onPanel(panels[index - shortcuts.count])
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
