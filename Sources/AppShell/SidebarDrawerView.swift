import SwiftUI
import NavigationOverlayKit

/// One persistent overlay around all five compact root tabs. The library owns motion,
/// blur, edge gestures, accessibility focus and dismissal. No replacement TabView.
struct SidebarDrawerHost<Content: View>: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @State private var destination: SidebarDestination?
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    private var configuration: OverlayConfiguration {
        var value = OverlayConfiguration.reference
        // Leave native interactive Back and immersive ritual controls alone.
        value.edgeSwipeEnabled = !chrome.isInternalNavigationActive && !chrome.isImmersiveMode
        return value
    }

    var body: some View {
        NavigationOverlay(isPresented: $chrome.isSidebarOpen, configuration: configuration) {
            content
        } menu: {
            SidebarDrawerView(open: present)
        } closedControls: {
            EmptyView() // Existing native TabView retains ownership of its bar.
        } openControls: {
            EmptyView() // CTA belongs to the drawer's safe-area layout, never floats over rows.
        }
        // Status glyphs are white in the existing app. The drawer may blur
        // the header but must not wash out the real system status area.
        .overlay(alignment: .top) {
            if chrome.isSidebarOpen {
                GeometryReader { geometry in
                    Color.iumrahSignatureBlack
                        .frame(height: geometry.safeAreaInsets.top)
                        .offset(y: -geometry.safeAreaInsets.top)
                }
                .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .onChange(of: chrome.currentTab) { _, _ in chrome.closeSidebar() }
        .onChange(of: chrome.isImmersiveMode) { _, value in if value { chrome.closeSidebar() } }
        .onChange(of: account.bearerToken) { _, _ in destination = nil; chrome.closeSidebar() }
        .sheet(item: $destination) { route in
            NavigationStack {
                SidebarDestinationView(route: route)
                    .toolbar {
                        if route.id != "language" {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { destination = nil } label: { Image(systemName: "xmark") }
                                    .accessibilityLabel(IumrahNavigationCopy.close(settings.language))
                            }
                        }
                    }
            }
        }
    }

    private func present(_ route: SidebarDestination) {
        bookings.returnToActualJourney()
        chrome.closeSidebar()
        destination = route
    }
}

enum SidebarDestination: Identifiable {
    case saved(String?), hotel(HomeHotelVisit), airport, family, advisor, activity, balance, benefits, friends, language, appearance, security, data, about, prayer
    var id: String {
        switch self {
        case .saved(let id): return "saved:" + (id ?? "all")
        case .hotel(let visit): return "hotel:" + visit.id
        case .airport: return "airport"
        case .family: return "family"
        case .advisor: return "advisor"
        case .activity: return "activity"
        case .balance: return "balance"
        case .benefits: return "benefits"
        case .friends: return "friends"
        case .language: return "language"
        case .appearance: return "appearance"
        case .security: return "security"
        case .data: return "data"
        case .about: return "about"
        case .prayer: return "prayer"
        }
    }
}

struct SidebarDestinationView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    let route: SidebarDestination
    @ViewBuilder var body: some View {
        switch route {
        case .saved(let id): SavedJourneysView(initialPackageID: id)
        case .hotel(let visit):
            if HomePersonalizationStore.shared.snapshot(owner: HomePersonalizationStore.owner(account)).hotels.contains(where: { $0 == visit }) {
                HomeRecentHotelDestination(visit: visit)
            } else { EmptyView() }
        case .airport: IumrahAirportBoardScreen()
        case .family: IumrahFamilyCircleView()
        case .advisor: ScrollView { UmrahAdvisorHomeCard().padding(16) }.navigationTitle(IumrahNavigationCopy.guide(settings.language))
        case .activity: ScrollView { HomeWhyAndPreferencesSection(showsWhy: false).padding(16) }
        case .balance: if account.isAuthenticated { IumrahBalanceVisualPage(language: settings.language) }
        case .benefits: IumrahRewardsVisualPage(language: settings.language)
        case .friends: if account.isAuthenticated { IumrahFriendsVisualPage(language: settings.language) }
        case .language: IumrahLanguageSelectionSheet(currentLanguage: settings.language)
        case .appearance: IumrahAppearanceView()
        case .security: if account.isAuthenticated { IumrahAccountSecurityView() }
        case .data: if account.isAuthenticated { IumrahUserDataView() }
        case .about: WhyIumrahView()
        case .prayer: JourneyTravelInfoScreen(initialPage: .prayer)
        }
    }
}

/// Compact native-blur drawer. The fixed brand row and CTA never share
/// the scrolling list's geometry, so large text cannot hide a destination.
struct SidebarDrawerView: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @ObservedObject private var history = HomePersonalizationStore.shared
    @ObservedObject private var clientNotifications = ClientNotificationCenter.shared
    @State private var recentExpanded = false
    let largeScreen: Bool
    let open: (SidebarDestination) -> Void

    init(largeScreen: Bool = false, open: @escaping (SidebarDestination) -> Void) {
        self.largeScreen = largeScreen; self.open = open
    }
    private var recent: HomeActivitySnapshot { history.snapshot(owner: HomePersonalizationStore.owner(account)) }
    private var language: AppSettingsStore.Language { settings.language }
    private var inset: CGFloat { largeScreen ? 16 : IumrahDesign.pagePadding }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, inset).padding(.vertical, 12)
            Divider()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    section(IumrahNavigationCopy.navigation(language)) {
                        ForEach(IumrahAdaptivePages.tabs(nil), id: \.self) { tab in
                            IumrahSidebarRow(tab.title(for: language), symbol: tab.systemImage, selected: chrome.currentTab == tab) { navigate(tab) }
                        }
                    }
                    if !bookings.journeySessions(accountToken: account.bearerToken).isEmpty ||
                        bookings.journeySnapshot(accountToken: account.bearerToken)?.syncState == .failed ||
                        bookings.journeySnapshot(accountToken: account.bearerToken)?.syncState == .partial ||
                        bookings.journeySnapshot(accountToken: account.bearerToken)?.presentation.isPreview == true {
                        IumrahJourneySidebarSections()
                    }
                    section(IumrahNavigationCopy.services(language)) {
                        IumrahSidebarRow(IumrahNavigationCopy.airport(language), symbol: "list.bullet.rectangle") { open(.airport) }
                        IumrahSidebarRow(IumrahNavigationCopy.family(language), symbol: "person.2") { open(.family) }
                        IumrahFamilyTrackingIndicator()
                        IumrahSidebarRow(IumrahNavigationCopy.guide(language), symbol: "headphones") { open(.advisor) }
                        IumrahSidebarRow(IumrahNavigationCopy.prayer(language), symbol: "moon.stars") { open(.prayer) }
                        IumrahSidebarRow("iumrah eSIM", symbol: "simcard") {
                            bookings.returnToActualJourney(); chrome.closeSidebar(); chrome.presentESIM()
                        }
                    }
                    section(IumrahNavigationCopy.personal(language)) {
                        IumrahSidebarRow(IumrahNavigationCopy.saved(language), symbol: "bookmark") { open(.saved(nil)) }
                        IumrahSidebarRow(IumrahNavigationCopy.notifications(language) + (clientNotifications.unreadCount > 0 ? " · \(clientNotifications.unreadCount)" : ""), symbol: "bell") {
                            bookings.returnToActualJourney(); chrome.closeSidebar(); chrome.openNotifications()
                        }
                        IumrahSidebarRow(IumrahNavigationCopy.history(language), symbol: "clock.arrow.circlepath") {
                            bookings.returnToActualJourney(); chrome.closeSidebar(); chrome.openHomeActivity()
                        }
                        if recent.flightSearch != nil || recent.smart != nil || !recent.hotels.isEmpty {
                            DisclosureGroup(isExpanded: $recentExpanded) {
                                if let trip = recent.flightSearch {
                                    IumrahSidebarRow("\(trip.originCode) — \(trip.outboundDestinationCode)", symbol: "airplane") {
                                        bookings.returnToActualJourney(); chrome.resumeSidebarActivity(.flight(trip))
                                    }
                                }
                                if let draft = recent.smart {
                                    IumrahSidebarRow(IumrahNavigationCopy.smart(language), symbol: "sparkles") {
                                        bookings.returnToActualJourney(); chrome.resumeSidebarActivity(.smart(draft))
                                    }
                                }
                                ForEach(recent.hotels.prefix(3)) { visit in
                                    IumrahSidebarRow(visit.hotel.name, symbol: "bed.double") { open(.hotel(visit)) }
                                }
                            } label: {
                                Text(IumrahNavigationCopy.recent(language)).font(.subheadline.weight(.medium)).frame(minHeight: 44)
                            }
                            .padding(.horizontal, 10)
                        }
                        IumrahSidebarRow(language.title, symbol: "globe") { open(.language) }
                        IumrahSidebarRow(IumrahNavigationCopy.appearance(language), symbol: "circle.lefthalf.filled") { open(.appearance) }
                    }
                }
                .padding(.horizontal, inset).padding(.vertical, 16)
            }
            Divider()
            SidebarBottomControls()
                .padding(.horizontal, inset).padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            if reduceTransparency { Color.white }
            else { Rectangle().fill(.regularMaterial) }
        }
        .environment(\.colorScheme, .light)
        .tint(.black)
        .accessibilityIdentifier("iumrah.sidebar.content")
        .onChange(of: account.bearerToken) { _, _ in chrome.closeSidebar(); recentExpanded = false }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image("HeaderWordmarkLight")
                .resizable().renderingMode(.template).scaledToFit()
                .foregroundStyle(.black)
                .frame(maxWidth: 145, maxHeight: 46, alignment: .leading)
                .accessibilityLabel("iumrah")
            Spacer(minLength: 0)
            if !largeScreen {
                IumrahGlassIconButton(systemName: "xmark", accessibilityLabel: IumrahNavigationCopy.close(language)) { chrome.closeSidebar() }
            }
        }
        .frame(minHeight: 48)
    }

    private func section<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader).padding(.horizontal, 10).padding(.bottom, 4)
            rows()
        }
    }

    private func navigate(_ tab: AppTab) {
        if tab == .booking { chrome.requestedBookingID = nil }
        if tab == .care { chrome.requestedChatBookingID = nil }
        bookings.returnToActualJourney(); chrome.closeSidebar(); chrome.navigate(to: tab)
    }
}

struct IumrahSidebarRow: View {
    let title: String
    let symbol: String
    var selected: Bool
    let action: () -> Void
    init(_ title: String, symbol: String, selected: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.symbol = symbol; self.selected = selected; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 26).accessibilityHidden(true)
                Text(title)
                    .font(.system(.body, design: .default, weight: selected ? .semibold : .medium))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if selected { Image(systemName: "checkmark").font(.caption.weight(.semibold)).accessibilityHidden(true) }
            }
            .padding(.horizontal, 10).padding(.vertical, 10)
            .frame(minHeight: 48)
            .foregroundStyle(Color.black)
            .background(selected ? Color.black.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The same journey navigator is available in the native iPad split view.
struct IumrahLargeScreenSidebar: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @State private var destination: SidebarDestination?
    var body: some View {
        VStack(spacing: 0) {
            SidebarDrawerView(largeScreen: true) { route in
                bookings.returnToActualJourney(); destination = route
            }
        }
        .background(Color.iumrahCardBackground)
        .onChange(of: account.bearerToken) { _, _ in destination = nil }
        .sheet(item: $destination) { route in
            NavigationStack {
                SidebarDestinationView(route: route)
                    .toolbar {
                        if route.id != "language" {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { destination = nil } label: { Image(systemName: "xmark") }
                                    .accessibilityLabel(IumrahNavigationCopy.close(settings.language))
                            }
                        }
                    }
            }
        }
    }
}

private struct SidebarBottomControls: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var bookings: BookingStore
    var body: some View {
        Button {
            bookings.returnToActualJourney(); chrome.closeSidebar(); chrome.startNewTrip()
        } label: {
            Text(IumrahNavigationCopy.create(settings.language))
        }
        .buttonStyle(IumrahPrimaryButtonStyle())
        .accessibilityIdentifier("iumrah.sidebar.controls")
    }
}
