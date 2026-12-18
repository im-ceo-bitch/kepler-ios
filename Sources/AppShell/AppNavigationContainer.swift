import SwiftUI

private struct IumrahRootNavigationSuppressedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var iumrahRootNavigationSuppressed: Bool {
        get { self[IumrahRootNavigationSuppressedKey.self] }
        set { self[IumrahRootNavigationSuppressedKey.self] = newValue }
    }
}

struct AppNavigationContainer<Content: View>: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var bookings: BookingStore

    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed

    let tab: AppTab?
    let content: Content

    init(tab: AppTab? = nil, @ViewBuilder content: () -> Content) {
        self.tab = tab
        self.content = content()
    }

    private var isActiveTab: Bool { !suppressed && (tab == nil || chrome.currentTab == tab) }

    private var isESIMDestinationActive: Binding<Bool> {
        Binding(
            get: { isActiveTab && chrome.isESIMPresented },
            set: { newValue in
                if isActiveTab && !newValue { chrome.isESIMPresented = false }
            }
        )
    }

    private var isNotificationsDestinationActive: Binding<Bool> {
        Binding(
            get: { isActiveTab && chrome.isNotificationsPresented },
            set: { newValue in
                if isActiveTab && !newValue { chrome.isNotificationsPresented = false }
            }
        )
    }

    private var isPrayerDestinationActive: Binding<Bool> {
        Binding(get: { isActiveTab && chrome.isPrayerNotificationDestinationPresented }, set: { if isActiveTab && !$0 { chrome.isPrayerNotificationDestinationPresented = false } })
    }

    var body: some View {
        ZStack {
            // The root status area belongs to the signature header, not the page.
            Color.iumrahSignatureBlack.ignoresSafeArea(edges: .top)
            Color.iumrahPageBackground

            // CRITICAL: Always retain ONE NavigationStack identity. Previously
            // setImmersive(true) swapped two branches, dismissing Umrah Flow right
            // after the language picker and occasionally resetting other routes.
            navigationStack
                .id(tab == .booking ? chrome.bookingRouteRevision : (tab == .care ? chrome.chatRouteRevision : 0))
                .iumrahAdaptiveReadableWidth(unconstrained: chrome.isImmersiveMode)
                .environment(\.iumrahTabIsActive, isActiveTab)
        }
    }

    private var navigationStack: some View {
        NavigationStack {
            content
                // Native TabView owns the ONE bottom bar on compact layouts.
                // Do not insert a custom capsule or hide the system bar here:
                // that combination caused duplicated navigation on iOS 26.
                // Detail destinations can still hide the tab bar individually.
                .toolbar(.hidden, for: .navigationBar)
                .background(Color.iumrahPageBackground.ignoresSafeArea(edges: .bottom))
                .navigationDestination(isPresented: isESIMDestinationActive) {
                    ESIMView()
                        .environmentObject(settings)
                        .environmentObject(chrome)
                        .environmentObject(bookings)
                        .toolbar(.hidden, for: .tabBar)
                }
                .navigationDestination(isPresented: isPrayerDestinationActive) { IumrahPrayerTimesView().toolbar(.hidden, for: .tabBar) }
                .navigationDestination(isPresented: isNotificationsDestinationActive) {
                    AccountNotificationsView().toolbar(.hidden, for: .tabBar)
                }
        }
    }
}
