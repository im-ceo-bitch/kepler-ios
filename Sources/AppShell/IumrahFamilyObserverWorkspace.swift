import SwiftUI

private struct FamilySwitchKey: EnvironmentKey {
    static let defaultValue: ((FamilyMode) -> Void)? = nil
}
private struct FamilyOpenInvitationKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}
extension EnvironmentValues {
    var familyOpenInvitation: (() -> Void)? {
        get { self[FamilyOpenInvitationKey.self] }
        set { self[FamilyOpenInvitationKey.self] = newValue }
    }

    var familySwitch: ((FamilyMode) -> Void)? {
        get { self[FamilySwitchKey.self] }
        set { self[FamilySwitchKey.self] = newValue }
    }
}

enum IumrahFamilyObserverSection: String, CaseIterable, Identifiable {
    case overview, packages, locator, support, profile
    var id: String { rawValue }

    // The observer has its own chrome. The third slot is an adapter for existing
    // tab activity / toolbar APIs only; booking intents go to the pilgrim router.
    var slot: AppTab {
        switch self {
        case .overview: return .home
        case .packages: return .hotels
        case .locator: return .booking
        case .support: return .care
        case .profile: return .account
        }
    }

    func label(_ language: AppSettingsStore.Language) -> String {
        self == .locator ? FamilyModeCopy.locator(language) : slot.title(for: language)
    }

    var symbol: String { self == .locator ? "location.circle" : slot.systemImage }
}

struct IumrahFamilyObserverWorkspace: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @StateObject private var home = FamilyHomeRoutes()
    let openInvitation: () -> Void

    var body: some View {
        IumrahAdaptiveAppShell {
            tabs
        } detail: { _ in
            tabs
        }
        .modifier(FamilyHomeLifecycle(home: home))
        .environmentObject(home)
        .environment(\.iumrahObserverNavigation, true)
        .environment(\.familyOpenInvitation, openInvitation)
        .onChange(of: chrome.requestedTab) { _, requested in
            guard let requested else { return }
            chrome.closeSidebar()
            chrome.currentTab = requested
            chrome.requestedTab = nil
        }
    }

    private var tabs: some View {
        TabView(selection: $chrome.currentTab) {
            ForEach(IumrahFamilyObserverSection.allCases) { section in
                AppNavigationContainer(tab: section.slot) {
                    page(section)
                }
                .tabItem {
                    Label(section.label(settings.language), systemImage: section.symbol)
                }
                .tag(section.slot)
            }
        }
        .tint(.primary)
        .toolbar((chrome.isImmersiveMode || chrome.isInternalNavigationActive) ? .hidden : .visible, for: .tabBar)
        .id(account.iumrahID)
    }

    @ViewBuilder private func page(_ section: IumrahFamilyObserverSection) -> some View {
        switch section {
        case .overview: FamilyObserverLanding(openInvitation: openInvitation)
        case .packages: HotelsHomeView()
        case .locator: FamilyObserverLocator(openInvitation: openInvitation)
        case .support: CareHomeView()
        case .profile: IumrahAccountView()
        }
    }
}
