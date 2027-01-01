import SwiftUI

/// Shared by discovery, an explicitly selected booking, and all journey phases.
/// The phase's primary actions can change without shifting a shortcut's meaning.
enum IumrahTripShortcut: Hashable, CaseIterable {
    case find, saved, lovedOnes, airport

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
    init(tripActions: [(title: String, symbol: String)], language: AppSettingsStore.Language,
         selection: Int? = nil, onPrimary: @escaping (Int) -> Void,
         onShortcut: @escaping (IumrahTripShortcut) -> Void) {
        let shortcuts = IumrahTripShortcut.allCases
        self.init(
            labels: tripActions.map { $0.title } + shortcuts.map { $0.title(language) },
            symbols: tripActions.map { $0.symbol } + shortcuts.map(\.symbol),
            selection: selection
        ) { index in
            if tripActions.indices.contains(index) {
                onPrimary(index)
            } else if shortcuts.indices.contains(index - tripActions.count) {
                onShortcut(shortcuts[index - tripActions.count])
            }
        }
    }
}
