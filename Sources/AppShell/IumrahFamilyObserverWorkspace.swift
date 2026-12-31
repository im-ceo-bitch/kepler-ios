import SwiftUI

enum IumrahFamilyObserverSection: String, CaseIterable, Identifiable {
    case overview, people, locator, support, profile
    var id: String { rawValue }
    var title: String {
        switch self { case .overview: return "Главная"; case .people: return "Близкие"; case .locator: return "Локатор"; case .support: return "Поддержка"; case .profile: return "Аккаунт" }
    }
    var symbol: String {
        switch self { case .overview: return "house"; case .people: return "person.2"; case .locator: return "location.circle"; case .support: return "heart"; case .profile: return "person.crop.circle" }
    }
}

/// Explicit separate navigation context; the original seven-state root and its
/// five tabs remain untouched. Dismissal restores the user's own journey.
struct IumrahFamilyObserverWorkspace: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @State private var selected: IumrahFamilyObserverSection = .overview
    private var authorized: Bool { account.isAuthenticated && account.bearerToken != nil && !bookings.journeySnapshot.presentation.isPreview }
    var body: some View {
        Group {
            if authorized {
                TabView(selection: $selected) {
                    ForEach(IumrahFamilyObserverSection.allCases) { section in
                        NavigationStack {
                            // Only the selected tab performs private network work.
                            Group {
                                if selected == section {
                                    switch section {
                                    case .overview, .people, .locator: IumrahFamilyCircleView(observerSection: section)
                                    case .support: CareHomeView()
                                    case .profile: IumrahAccountView()
                                    }
                                } else { Color.clear }
                            }
                            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Выйти") { dismiss() } } }
                        }.tabItem { Label(section.title, systemImage: section.symbol) }.tag(section)
                    }
                }.tint(.primary)
                .environment(\.iumrahObserverNavigation, true)
            } else { Button("Вернуться") { dismiss() } }
        }
        .onChange(of: account.bearerToken) { _, _ in dismiss() }
        .onChange(of: authorized) { _, value in if !value { dismiss() } }
    }
}
