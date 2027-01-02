import SwiftUI
import NavigationOverlayKit

/// One persistent overlay around all five compact root tabs. The library owns motion,
/// blur, edge gestures, accessibility focus and dismissal. No replacement TabView.
struct SidebarDrawerHost<Content: View>: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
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
            SidebarBottomControls()
                .padding(.horizontal, IumrahDesign.pagePadding).padding(.bottom, 8)
        }
        .onChange(of: chrome.currentTab) { _, _ in chrome.closeSidebar() }
        .onChange(of: chrome.isImmersiveMode) { _, value in if value { chrome.closeSidebar() } }
        .onChange(of: account.bearerToken) { _, _ in destination = nil; chrome.closeSidebar() }
        .onChange(of: suppressed) { _, hidden in if hidden { destination = nil } }
        .sheet(item: $destination) { route in
            NavigationStack {
                SidebarDestinationView(route: route)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) {
                        Button { destination = nil } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Закрыть")
                    } }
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
    case saved(String?), hotel(HomeHotelVisit), airport, family, advisor, activity, language, appearance, security, data, about, flights, ziyarats
    var id: String {
        switch self {
        case .saved(let id): return "saved:" + (id ?? "all")
        case .hotel(let visit): return "hotel:" + visit.id
        case .airport: return "airport"
        case .family: return "family"
        case .advisor: return "advisor"
        case .activity: return "activity"
        case .language: return "language"
        case .appearance: return "appearance"
        case .security: return "security"
        case .data: return "data"
        case .about: return "about"
        case .flights: return "flights"
        case .ziyarats: return "ziyarats"
        }
    }
}

struct SidebarDestinationView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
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
        case .advisor: ScrollView { UmrahAdvisorHomeCard().padding(16) }.navigationTitle("Гид по умре")
        case .activity: ScrollView { HomeActivityPreferences().padding(16) }
        case .language: IumrahLanguageSelectionSheet(currentLanguage: settings.language)
        case .appearance: IumrahAppearanceView()
        case .security: if account.isAuthenticated { IumrahAccountSecurityView() }
        case .data: if account.isAuthenticated { IumrahUserDataView() }
        case .about: WhyIumrahView()
        case .flights: IumrahFlightsView(preferredBookingID: bookings.preferredServiceTripID(for: account.bearerToken))
        case .ziyarats: ZiyaratJourneyView()
        }
    }
}

struct SidebarDrawerView: View {
    @Environment(\.familySwitch) private var switchMode
    @Environment(\.iumrahObserverNavigation) private var observer
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @ObservedObject private var history = HomePersonalizationStore.shared
    @ObservedObject private var clientNotifications = ClientNotificationCenter.shared
    @State private var saved: [TripSummarySavedReceipt] = []
    let largeScreen: Bool
    let open: (SidebarDestination) -> Void
    init(largeScreen: Bool = false, open: @escaping (SidebarDestination) -> Void) {
        self.largeScreen = largeScreen; self.open = open
    }
    private var recent: HomeActivitySnapshot { history.snapshot(owner: HomePersonalizationStore.owner(account)) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 0) {
                header.padding(.bottom, 16)
                if let switchMode {
                    modePicker(switchMode).padding(.bottom, 12)
                }
                if observer {
                    ForEach(IumrahFamilyObserverSection.allCases) { section in
                        OverlaySidebarRow(section.label(settings.language), systemImage: section.symbol) {
                            chrome.closeSidebar()
                            chrome.currentTab = section.slot
                        }
                    }
                } else {
                    pilgrimNavigation
                }
            }
            .padding(.horizontal, largeScreen ? 16 : 24).padding(.top, 18).padding(.bottom, largeScreen ? 24 : 104)
        }
        .environment(\.layoutDirection, settings.language.isRightToLeft ? .rightToLeft : .leftToRight)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityIdentifier("iumrah.sidebar.content")
        .onAppear(perform: loadSaved)
        .onChange(of: chrome.isSidebarOpen) { _, shown in if shown { loadSaved() } }
        .onChange(of: account.bearerToken) { _, _ in chrome.closeSidebar(); saved = []; loadSaved() }
    }

    @EnvironmentObject private var together: TogetherStore

    @ViewBuilder private var pilgrimNavigation: some View {
        if largeScreen {
            OverlaySidebarRow("Главная", systemImage: "house") { navigate(.home) }
        }
        let hasTogether = together.matches(account) && (together.hasMembership || together.bookingID != nil)
        if largeScreen || hasTogether {
            OverlaySidebarRow(AppTab.hotels.title(for: settings.language), systemImage: AppTab.hotels.systemImage) {
                bookings.returnToActualJourney()
                chrome.closeSidebar()
                chrome.openPackages()
            }
        }
        if hasTogether {
            OverlaySidebarRow(AppTab.together.title(for: settings.language), systemImage: AppTab.together.systemImage) {
                navigate(.together)
            }
        } else if !bookings.journeySnapshot.presentation.isPreview {
            OverlaySidebarRow(FamilyObserverCopy(language: settings.language).scan, systemImage: "qrcode.viewfinder") {
                chrome.closeSidebar()
                together.scan()
            }
        }
        OverlaySidebarRow(IumrahNavigationCopy.bookings(settings.language), systemImage: "suitcase", style: .primary, primaryWeight: .bold) { navigate(.booking) }
        OverlaySidebarRow("Табло аэропорта", systemImage: "list.bullet.rectangle") { open(.airport) }
        OverlaySidebarRow(FamilySenderCopy(language: settings.language).title,
                          systemImage: "person.badge.plus") { open(.family) }
        IumrahFamilyTrackingIndicator()
        OverlaySidebarRow("Гид по умре", systemImage: "headphones", style: .primary, primaryWeight: .bold) { open(.advisor) }
        OverlaySidebarRow("Поддержка", systemImage: "bubble.left.and.bubble.right", style: .primary, primaryWeight: .bold) { navigate(.care) }
        OverlaySidebarRow(AppTab.account.title(for: settings.language), systemImage: "person.crop.circle", style: .primary, primaryWeight: .bold) { navigate(.account) }

        OverlaySidebarHeading(IumrahNavigationCopy.services(settings.language), weight: .semibold)
        OverlaySidebarRow(IumrahNavigationCopy.team(settings.language) + " iumrah", systemImage: "person.2") {
            bookings.returnToActualJourney()
            chrome.closeSidebar()
            chrome.openHotels(board: .guide)
        }
        OverlaySidebarRow("iumrah Flights", systemImage: "airplane") { open(.flights) }
        OverlaySidebarRow("iumrah Ziyarats", systemImage: "map") { open(.ziyarats) }
        OverlaySidebarRow("iumrah eSIM", systemImage: "simcard") {
            bookings.returnToActualJourney()
            chrome.presentESIM()
        }

        IumrahJourneySidebarSections()

        OverlaySidebarHeading("Сохранённые предложения", weight: .semibold)
        // Existing saved-package capabilities are device-local, not real bookings.
        ForEach(saved.prefix(3), id: \.packageID) { receipt in
            OverlaySidebarRow(savedTitle(receipt), systemImage: "bookmark") { open(.saved(receipt.packageID)) }
        }
        if saved.isEmpty {
            Text("Нет сохранённых предложений")
                .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 8)
        }
        OverlaySidebarRow("Показать все", systemImage: "chevron.down") { open(.saved(nil)) }
            .foregroundStyle(.secondary)

        OverlaySidebarHeading("Недавнее", weight: .semibold)
        if let trip = recent.flightSearch {
            OverlaySidebarRow("\(trip.originCode) — \(trip.outboundDestinationCode)", systemImage: "airplane") {
                bookings.returnToActualJourney(); chrome.resumeSidebarActivity(.flight(trip))
            }
        }
        if let draft = recent.smart {
            OverlaySidebarRow("Умный конфигуратор · \(draft.preferences.duration) дн.", systemImage: "sparkles") {
                bookings.returnToActualJourney(); chrome.resumeSidebarActivity(.smart(draft))
            }
        }
        ForEach(recent.hotels.prefix(3)) { visit in
            OverlaySidebarRow(visit.hotel.name, systemImage: "bed.double") { open(.hotel(visit)) }
        }
        if recent.flightSearch == nil && recent.smart == nil && recent.hotels.isEmpty {
            Text("Пока нет недавних действий")
                .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 8)
        }
        OverlaySidebarRow("Вся история", systemImage: "clock.arrow.circlepath") {
            bookings.returnToActualJourney(); chrome.closeSidebar(); chrome.openHomeActivity()
        }.foregroundStyle(.secondary)
        if largeScreen {
            OverlaySidebarRow(clientNotifications.unreadCount > 0 ? "Уведомления · \(clientNotifications.unreadCount)" : "Уведомления", systemImage: "bell") {
                bookings.returnToActualJourney(); chrome.openNotifications()
            }
        }
    }

    private func modePicker(_ select: @escaping (FamilyMode) -> Void) -> some View {
        VStack(spacing: 0) {
            ForEach(FamilyMode.allCases, id: \.self) { mode in
                let selected = mode == (observer ? FamilyMode.observer : .pilgrim)
                Button { select(mode) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: mode.symbol).frame(width: 24).accessibilityHidden(true)
                        Text(FamilyModeCopy.title(mode, settings.language))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if selected {
                            Image(systemName: "checkmark").font(.subheadline.bold()).accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(Color.iumrahInk)
                    .font(.body.weight(selected ? .bold : .medium))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .frame(minHeight: IumrahFoundation.Size.buttonHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("family.mode." + mode.rawValue)
                if mode == .pilgrim { Divider().padding(.horizontal, 16) }
            }
        }
        .iumrahSurface(radius: IumrahFoundation.Radius.smallCard)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(FamilyModeCopy.modeLabel(settings.language))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(colorScheme == .dark ? "HeaderWordmarkDark" : "HeaderWordmarkLight")
                .resizable().renderingMode(.template).scaledToFit().foregroundStyle(.primary)
                .frame(maxWidth: 190.4, maxHeight: 64.6, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("iumrah")
            if !observer {
                Text("Платформа индивидуальной умры")
                    .font(.system(.subheadline, design: .default, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func navigate(_ tab: AppTab) {
        // Generic menu navigation must not replay an old push/deep-link route.
        if tab == .booking { chrome.clearTripRequest() }
        if tab == .care { chrome.requestedChatBookingID = nil }
        bookings.returnToActualJourney(); chrome.closeSidebar(); chrome.navigate(to: tab)
    }
    private func loadSaved() {
        guard !observer else { return }
        var seen = Set<String>()
        saved = TripSummaryOwnerCredential.all().map { $0.1 }
            .filter { $0.status.lowercased() != "converted" && seen.insert($0.packageID).inserted }
    }
    private func savedTitle(_ receipt: TripSummarySavedReceipt) -> String {
        if let package = receipt.package { return "Умра · " + package.input.startDate }
        return "Сохранённое предложение"
    }
}

/// The same journey navigator is available in the native iPad split view.
struct IumrahLargeScreenSidebar: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @State private var destination: SidebarDestination?
    var body: some View {
        VStack(spacing: 0) {
            SidebarDrawerView(largeScreen: true) { route in
                bookings.returnToActualJourney(); destination = route
            }
            SidebarBottomControls().padding(16)
        }
        .background(Color.iumrahCardBackground)
        .onChange(of: account.bearerToken) { _, _ in destination = nil }
        .onChange(of: suppressed) { _, hidden in if hidden { destination = nil } }
        .sheet(item: $destination) { route in
            NavigationStack {
                SidebarDestinationView(route: route)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) {
                        Button { destination = nil } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Закрыть")
                    } }
            }
        }
    }
}

private struct SidebarBottomControls: View {
    @Environment(\.familyOpenInvitation) private var openInvitation
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var bookings: BookingStore
    var body: some View {
        Button {
            chrome.closeSidebar()
            if let openInvitation { openInvitation() }
            else { bookings.returnToActualJourney(); chrome.startNewTrip() }
        } label: {
            if openInvitation != nil { Text(FamilyObserverCopy(language: settings.language).open) }
            else { Text("Создать поездку") }
        }
        .buttonStyle(IumrahPrimaryButtonStyle())
        .accessibilityIdentifier("iumrah.sidebar.controls")
    }
}
