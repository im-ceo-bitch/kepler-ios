import SwiftUI

struct HotelConfiguratorDeepLink: Hashable {
    let hotelID: String
    var adults: Int? = nil
    var children: Int? = nil
    var infants: Int? = nil
    var rooms: Int? = nil
    var scope: JourneyScope? = nil
    var firstSaudiCity: SaudiArrivalAirport? = nil
    var mealSelection: PackageMealSelection? = nil
    var outboundOptionID: String? = nil
    var inboundOptionID: String? = nil
}

enum SidebarActivityRoute: Equatable {
    case smart(HomeSmartDraft)
    case flight(TripDraft)
}



/// Search hand-off from Home to the existing second tab. Only fields supported by
/// the current Nuitee hotel supplier are included; never promise multi-room rates.
struct IumrahHotelTabSearch: Equatable {
    let id = UUID()
    let city: String
    let checkin: Date
    let nights: Int
    let adults: Int
    var childrenAges: [Int] = []
}

final class AppChromeStore: ObservableObject {
    // Shared pages can open an actual purchase from the observer workspace.
    // That intent must not be confused with tapping its third tab (Locator).
    private weak var pilgrimRoutes: AppChromeStore?
    // Catalyst and hardware-keyboard commands follow the visible workspace.
    // The observer holds only a weak return route to the pilgrim.
    @Published var observerCommands: AppChromeStore?
    var activeCommands: AppChromeStore { observerCommands ?? self }

    init(initialTab: AppTab = .home, pilgrimRoutes: AppChromeStore? = nil) {
        self.pilgrimRoutes = pilgrimRoutes
        self.currentTab = initialTab
    }

    @Published var requestedTab: AppTab?
    var requestedContextBookingID: String?
    @Published var currentTab: AppTab = .home
    @Published var shouldStartTripBuilder = false
    @Published var shouldStartFlightFirstBuilder = false
    @Published private(set) var requestedTrip: IumrahTripRoute?
    func clearTripRequest() { requestedTrip = nil }
    @Published private(set) var bookingRouteRevision = 0
    @Published private(set) var chatRouteRevision = 0
    @Published var requestedChatBookingID: String?
    @Published var requestedHotelID: String?
    @Published var requestedHotelConfiguratorID: String?
    @Published var requestedHotelConfiguratorDeepLink: HotelConfiguratorDeepLink?
    @Published var requestedHotelsBoard: HotelsShowcaseBoard?
    @Published var requestedManualFlightDirection: Int?
    @Published var requestedManualHotelCity: String?
    @Published var manualBoardRevision = 0
    /// A new guided journey is distinct from ordinary browsing of the Flights board.
    @Published private(set) var guidedUmrahSearchRevision = 0
    @Published private(set) var isGuidedUmrahSearch = false
    @Published var requestedHotelTabSearch: IumrahHotelTabSearch?
    @Published var showsFamilyPackages = false
    @Published var requestedPackageID: String?
    @Published var isImmersiveMode = false
    @Published var isSidebarOpen = false
    @Published var isESIMPresented = false
    @Published var isNotificationsPresented = false
    @Published var isPrayerNotificationDestinationPresented = false
    @Published var shouldOpenUmrahPlan = false
    @Published var homeActivityRequested = false
    @Published var sidebarActivityRoute: SidebarActivityRoute?
    @Published private(set) var internalNavigationDepth = 0

    func navigate(to tab: AppTab) {
        if let pilgrimRoutes, tab == .booking || tab == .flights || tab == .documents { pilgrimRoutes.navigate(to: tab); return }
        requestedContextBookingID = nil
        if tab == .hotels, requestedHotelsBoard == nil { requestedHotelsBoard = .hotels }
        requestedTab = tab
        if IumrahAdaptivePages.tabs(nil).contains(tab) { currentTab = tab }
        IumrahHaptics.selection()
    }

    #if IUMRAH_AI_PILOT
    /// One scene-local, expiring envelope. A tap never submits the copy.
    @Published var pendingAIConfiguratorDraft: IumrahAIConfiguratorDraft?
    private var resumeSmartPackages = false
    func takeSmartPackagesReturn() -> Bool {
        defer { resumeSmartPackages = false }
        return resumeSmartPackages && requestedHotelsBoard == nil && requestedPackageID == nil
    }
    func resetConfiguratorHandoff() {
        pendingAIConfiguratorDraft = nil
        resumeSmartPackages = false
    }
    @MainActor
    func openConfiguratorDraft(_ draft: IumrahAIConfiguratorDraft, scope: String) {
        guard pilgrimRoutes == nil, observerCommands == nil,
              currentTab == .home || currentTab == .hotels,
              requestedChatBookingID == nil, draft.isCurrent(scope: scope) else { return }
        resumeSmartPackages = currentTab == .hotels
        pendingAIConfiguratorDraft = draft
        openAIPilotSection05(care: true)
        Task { @MainActor [weak self, id = draft.id] in
            try? await Task.sleep(for: .seconds(IumrahAIConfiguratorDraft.lifetime))
            if self?.pendingAIConfiguratorDraft?.id == id { self?.pendingAIConfiguratorDraft = nil }
        }
    }

    // Reuse the native tab stacks. Never hand a pilot ID to an ordinary
    // booking route, deep link, payment panel or Care chat request.
    func openAIPilotSection05(care: Bool) {
        isNotificationsPresented = false
        requestedContextBookingID = nil
        if care || currentTab == .care {
            requestedChatBookingID = nil
            chatRouteRevision &+= 1
        }
        if !care {
            requestedTrip = nil
            bookingRouteRevision &+= 1
        }
        let tab: AppTab = care ? .care : .booking
        currentTab = tab
        requestedTab = tab
        IumrahHaptics.selection()
    }
    #endif
    func openJourneyContext(_ tab: AppTab, bookingID: String) {
        if let pilgrimRoutes { pilgrimRoutes.openJourneyContext(tab, bookingID: bookingID); return }
        guard tab == .flights || tab == .documents else { return }
        requestedContextBookingID = bookingID
        requestedTab = tab
        IumrahHaptics.selection()
    }

    func openBooking(id: String, panel: IumrahTripPanel = .status) {
        if let pilgrimRoutes { pilgrimRoutes.openBooking(id: id, panel: panel); return }
        requestedTrip = IumrahTripRoute(id: id, panel: panel)
        isNotificationsPresented = false
        currentTab = .booking
        requestedTab = .booking
        bookingRouteRevision &+= 1
        IumrahHaptics.selection()
    }

    func openChat(bookingID: String) {
        isNotificationsPresented = false
        currentTab = .care
        requestedTab = .care
        requestedChatBookingID = bookingID
        chatRouteRevision &+= 1
    }

    func openHotel(
        id: String,
        openConfigurator: Bool = false,
        configuratorDeepLink: HotelConfiguratorDeepLink? = nil
    ) {
        requestedHotelsBoard = .hotels
        requestedHotelID = id
        requestedHotelConfiguratorID = openConfigurator ? id : nil
        requestedHotelConfiguratorDeepLink = openConfigurator
            ? (configuratorDeepLink ?? HotelConfiguratorDeepLink(hotelID: id))
            : nil
        currentTab = .hotels
        requestedTab = .hotels
        IumrahHaptics.selection()
    }

    /// Switch TabView to Hotels rather than pushing a duplicate results screen.
    func findHotels(_ search: IumrahHotelTabSearch) {
        requestedHotelTabSearch = search
        requestedHotelsBoard = .hotels
        navigate(to: .hotels)
    }

    // Keep the original tab identity for existing hotel links. A direct tap
    // on the second tab and the Home package shortcut share one catalogue.
    func selectPackages() {
        isGuidedUmrahSearch = false
        requestedHotelTabSearch = nil
        requestedManualFlightDirection = nil
        requestedManualHotelCity = nil
        requestedHotelsBoard = .packages
        manualBoardRevision &+= 1
    }

    func openPackages() {
        selectPackages()
        navigate(to: .hotels)
    }

    func openHotels(board: HotelsShowcaseBoard) {
        isGuidedUmrahSearch = false
        requestedHotelsBoard = board
        manualBoardRevision &+= 1
        currentTab = .hotels
        requestedTab = .hotels
        IumrahHaptics.selection()
    }

    func openGuidedUmrahSearch() {
        guidedUmrahSearchRevision &+= 1
        isGuidedUmrahSearch = true
        requestedHotelsBoard = .flights
        currentTab = .hotels
        requestedTab = .hotels
        IumrahHaptics.selection()
    }

    func closeGuidedUmrahSearch() {
        isGuidedUmrahSearch = false
        requestedHotelsBoard = .hotels
    }

    func openPackage(id: String) {
        selectPackages()
        requestedPackageID = id
        currentTab = .hotels
        requestedTab = .hotels
        IumrahHaptics.selection()
    }

    func startNewTrip() {
        // Every public “start a trip” entry point opens the same Home search.
        // Keep the legacy TripBuilder view for existing deep links, not new sessions.
        shouldStartTripBuilder = false
        shouldStartFlightFirstBuilder = false
        openUmrahPlan()
    }

    func startFlightFirstTrip() {
        if let pilgrimRoutes { pilgrimRoutes.startFlightFirstTrip(); return }
        shouldStartTripBuilder = false
        shouldStartFlightFirstBuilder = true
        currentTab = .booking
        requestedTab = .booking
        IumrahHaptics.selection()
    }

    func openUmrahPlan() {
        if let pilgrimRoutes { pilgrimRoutes.openUmrahPlan(); return }
        shouldOpenUmrahPlan = true
        currentTab = .home
        requestedTab = .home
        IumrahHaptics.selection()
    }

    func openHomeActivity() {
        homeActivityRequested = true
        navigate(to: .home)
    }

    func resumeSidebarActivity(_ route: SidebarActivityRoute) {
        closeSidebar()
        navigate(to: .home)
        sidebarActivityRoute = route
    }

    func openSidebar() {
        guard !isImmersiveMode else { return }
        isSidebarOpen = true // NavigationOverlayKit owns frame-by-frame motion.
        IumrahHaptics.selection()
    }

    func closeSidebar() { isSidebarOpen = false }

    func presentESIM() {
        closeSidebar()
        // eSIM is a normal destination in the Home NavigationStack. Keeping it out
        // of a modal preserves the system back button and interactive edge-swipe.
        currentTab = .home
        requestedTab = nil
        isESIMPresented = true
        IumrahHaptics.selection()
    }

    func openNotifications() {
        closeSidebar()
        isNotificationsPresented = true
        IumrahHaptics.selection()
    }

    func openPrayerNotificationsDestination() {
        closeSidebar()
        isNotificationsPresented = false
        isPrayerNotificationDestinationPresented = true
    }

    func closeNotifications() {
        isNotificationsPresented = false
    }

    var isInternalNavigationActive: Bool { internalNavigationDepth > 0 }

    func beginInternalNavigation() {
        internalNavigationDepth += 1
    }

    func endInternalNavigation() {
        internalNavigationDepth = max(0, internalNavigationDepth - 1)
    }

    func setImmersive(_ value: Bool) {
        guard isImmersiveMode != value else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            isImmersiveMode = value
        }
    }
}
