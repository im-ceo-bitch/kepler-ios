#!/usr/bin/env python3
"""Navigation source checks and optional Swift state-machine regression."""
from pathlib import Path
import re
root = Path(__file__).resolve().parents[1]
def read(path): return (root / path).read_text()
model = read("Sources/Core/IumrahAdaptivePageModel.swift")
app = read("Sources/Views/RootView.swift")
chrome = read("Sources/AppShell/AppChromeStore.swift")
tabs = model.split("static func tabs(", 1)[1].split("static func title(", 1)[0]
assert "[.home, .hotels, .booking, .care, .account]" in tabs and "switch" not in tabs
assert ".flights" not in tabs and ".documents" not in tabs
assert 'case .home: return "Главная"' in model and 'case .booking: return "Поездки"' in model
assert 'case .booking: return "suitcase"' in model
assert 'preview ? previewTabs(phase) : tabs(phase)' in model and 'available.contains(target)' in model
assert 'if tab == .hotels {' in model and 'if tab == .account {' in model
assert 'TabView(selection: adaptiveTabSelection)' in app
assert 'ForEach(visibleTabs, id: \\.self)' in app
assert 'Label(tab.title(for: settings.language), systemImage: tab.systemImage)' in app
# The public Home and Packages tabs must remain present while trips are restored.
tab_bar = app.split('private var tabs: some View',1)[1].split('private func selectedTabScreen(',1)[0]
selected = app.split('private func selectedTabScreen(',1)[1].split('private func contextualTripScreen(',1)[0]
assert '.id(account.iumrahID)' in tab_bar and 'actualBookingID' not in tab_bar
assert 'case .care: tabScreen(for: .care) { CareHomeView() }' in selected
# Membership changes must reset only Together. Care keeps one stack.
assert 'case .together: tabScreen(for: .together) { TogetherHomeView() }.id(together.joined)' in selected
assert 'if tab == .together {' in app and 'guard visibleTabs.contains(tab) else { return }' in app
assert 'CareHomeView()' in read('Sources/AppShell/IumrahFamilyObserverWorkspace.swift')
assert 'IumrahAdaptivePageView(' not in selected and '.id(id)' not in selected
assert 'if tab == .booking || tab == .care {' in app
assert 'Данные поездки ещё не подтверждены' not in app and 'Обновить состояние' not in app
assert 'case .home: tabScreen(for: .home) { HomeDashboardView(' in app
assert 'case .hotels: tabScreen(for: .hotels) { HotelsHomeView() }' in app
assert 'if tab == .hotels { chrome.selectPackages() }' in app
assert 'case .hotels: return "Пакеты"' in model and 'case .hotels: return "shippingbox"' in model
assert 'func openPackages()' in chrome and 'requestedHotelsBoard = .packages' in chrome
assert '.onChange(of: actualPhase)' not in app
assert 'func openJourneyContext(_ tab: AppTab, bookingID: String)' in chrome
assert 'guard tab == .flights || tab == .documents else { return }' in chrome
assert 'if IumrahAdaptivePages.tabs(nil).contains(tab) { currentTab = tab }' in chrome
assert 'chrome.requestedContextBookingID ?? adaptiveSnapshot?.operationalBookingID' in app
scope = app.split('private func contextualTripScreen(',1)[1].split('private func tabScreen',1)[0]
assert 'bookings.journeySessions(accountToken: account.bearerToken)' in scope
assert '$0.id == id && $0.journeyCandidate.status.phase != nil' in scope
assert 'adaptiveSnapshot?.presentation.isPreview != true' in scope
assert 'IumrahAdaptiveFlightDetails(session: session)' in scope and 'IumrahTravelWalletScreen(bookingID: id)' in scope
assert 'IumrahAdaptivePageView(page: page, bookingID: id' in scope
assert 'contextual: true, selectContextTab: closeContextAndSelect' in scope
assert 'ContentUnavailableView' in scope and 'Выберите актуальную поездку' not in app
for route in ['Sources/Views/RootView.swift','Sources/Views/Home/HomeDashboardView.swift','Sources/AppShell/AccountNotificationsView.swift']:
    content = read(route)
    assert 'chrome.openJourneyContext(.flights, bookingID:' in content and 'chrome.openJourneyContext(.documents, bookingID:' in content
    assert 'bookings.canOpenBookingFromPush' in content and 'bookings.selectJourneyBooking' in content
    assert 'chrome.navigate(to: .flights)' not in content and 'chrome.navigate(to: .documents)' not in content
header = read('Sources/Core/Components/IumrahSignatureHeaders.swift')
pills = header.split('struct IumrahHeaderPills:',1)[1].split('struct IumrahHomeHeaderActions:',1)[0]
assert 'ScrollView(.horizontal, showsIndicators: false)' in pills
assert 'ForEach(labels.indices' in pills and 'HStack(spacing: 8)' in pills
assert '.background(highlighted ? Color.iumrahInk : Color.iumrahRaisedBackground, in: Capsule())' in pills
assert '.accessibilityAddTraits(selected ? .isSelected : [])' in pills and '.disabled(!isAvailable)' in pills
assert 'active || configuration.isPressed' in pills and 'minimumTapTarget' in pills
assert all(style not in pills for style in ['.iumrahGlass', '.glassEffect', 'Material', 'IumrahGlassGroup'])
assert 'proxy.scrollTo(next, anchor: .center)' in pills and 'accessibilityReduceMotion' in pills
assert 'LazyVGrid' not in pills and 'extraIndices' not in pills
assert all('chrome.openHotels(board: .'+name+')' in header for name in ['hotels','flights','transfer','guide','summary'])
home = read('Sources/Views/Home/HomeDashboardView.swift')
layout = home.split('private var marketingHome:',1)[1].split('private var dashboardCopy:',1)[0]
assert 'IumrahHomeHeaderActions(' in layout
assert 'onFlightsSelect: openOfficialFlights' in layout and 'onPackagesSelect: { chrome.openPackages() }' in layout
assert 'onJourneySelect: tripID.map' in layout and 'if id == tripID' in home
assert '.navigationDestination(item: $summaryID)' in home and '.onChange(of: tripID)' in home
assert 'IumrahFamilyEntryCard()' not in home and 'IumrahAirportBoardScreen(' not in home
assert 'HomeAvailablePackagesSection(' not in layout
home_order = ['IumrahHomeHeaderActions(', 'HomeVideoCarousel(', '.id("journey-search")',
              'WhyIumrahCarousel(', 'HomeJourneyServicesSection(', 'HomeDestinationsSection(',
              'HomeProductsSection(', 'HomeRecentActivitySection(', 'IumrahHomeBrandFooter(']
assert [layout.index(x) for x in home_order] == sorted(layout.index(x) for x in home_order)
assert 'if journeySearchExpanded {' in layout
assert '.background(Color.iumrahPageBackground.ignoresSafeArea())' not in layout
scroll = read('Sources/Core/Components/IumrahRootScrollingPage.swift')
actions = header.split('struct IumrahHomeHeaderActions:',1)[1].split('struct IumrahDiscoveryControls:',1)[0]
assert 'IumrahHeaderPills(' in actions and 'LazyVGrid' not in actions
# Having a current trip inserts an optional first action. Its presence must
# never shift the callbacks associated with the following four labels.
action_order = ['"suitcase", local(onJourneySelect)', '"sparkles", local(onHomeSelect)', '"airplane", local(onFlightsSelect)',
                'AppTab.hotels.title(for: l), AppTab.hotels.systemImage, onPackagesSelect',
                'L10n.text("tab_hotels", l), "bed.double", { chrome.openHotels(board: .hotels) }']
assert [actions.index(x) for x in action_order] == sorted(actions.index(x) for x in action_order)
assert 'if let onJourneySelect' in actions and 'actions[index].open()' in actions
assert 'guard actions.indices.contains(index)' in actions
adaptive = read('Sources/AppShell/IumrahAdaptivePageView.swift')
assert 'IumrahHeaderPills(labels: page.quick.map' in read('Sources/AppShell/IumrahJourneyPreviewView.swift')
assert 'IumrahHeaderPills(labels: quick.map' in adaptive and 'showsNavigationControls: !contextual' in adaptive
assert 'journeyFacts(session)' in adaptive and 'IumrahJourneyProgress(' in adaptive
assert 'chrome.openSidebar()' in header and 'chrome.openNotifications()' in header and 'IumrahSignatureHelpButton()' in header
trips = read('Sources/Views/Tabs/BookingsHomeView.swift')
assert 'IumrahFamilyCircleView(embedded: true)' in trips and 'IumrahAirportBoardScreen(' in trips and trips.count('embedded: true') >= 3
assert 'case .shortcut(.airport)' not in trips and 'case .shortcut(.lovedOnes)' not in trips
assert 'case .booking: tabScreen(for: .booking) { BookingsHomeView() }' in app
assert 'chrome.openBooking(id: bookingID, panel: action == .schedule ? .schedule : .package)' in adaptive
assert 'tripShortcut' not in adaptive and 'if page.tab != .booking { journeyActions }' in adaptive
assert 'if action == .hotels {' in adaptive and 'destination = .hotels' in adaptive
brand = header.split('struct IumrahPrimaryHeaderBrandRow:',1)[1].split('private var notificationAction:',1)[0]
assert 'notificationAction' in brand and 'openFavorites' not in brand
assert 'IumrahPrimaryHeaderBrandRow' not in read('Sources/Views/Home/HomeVideoCarousel.swift')
assert 'IumrahHeaderButton(systemName: "questionmark"' in header
button = read('Sources/Core/Components/IumrahFlightUXChrome.swift').split(
    'struct IumrahHeaderButton:',1)[1].split('struct IumrahNativeHeaderActionGroup',1)[0]
glass = read('Sources/Core/Components/IumrahCircularGlassButton.swift')
assert '.iumrahCircularGlassButton()' in button and '.accessibilityLabel(accessibilityLabel)' in button
assert '#available(iOS 26.0' in glass and '.buttonStyle(.glass)' in glass and '.buttonBorderShape(.circle)' in glass
assert '.buttonStyle(.bordered)' in glass and 'IumrahFoundation.Size.minimumTapTarget' in glass
assert all(x not in button + glass for x in ['UIVisualEffectView', '.blur(', 'Material', '.background(', '.overlay('])
sidebar = read('Sources/AppShell/SidebarDrawerView.swift')
sections = read('Sources/AppShell/IumrahJourneySidebarSections.swift')
preview = read('Sources/AppShell/IumrahJourneyPreviewView.swift')
for src in (scroll,header,preview,sidebar,read('Sources/AppShell/AppNavigationContainer.swift')):
    assert 'Color.iumrahSignatureBlack.ignoresSafeArea(edges: .top)' not in src
    assert 'Color.iumrahSignatureBlack.frame(height: 1)' not in src
assert scroll.index('ScrollView(showsIndicators: false)') < scroll.index('IumrahPrimaryHeaderBrandRow()') < scroll.index('content.environment')
assert '.refreshable { await onRefresh() }' in scroll
assert '.padding(.top, 10)' in scroll and '.padding(.horizontal, IumrahDesign.pagePadding)' in header
for src in (header, preview, scroll, adaptive):
    assert 'IumrahWorldDotsHeaderBackground' not in src and 'IumrahPrimaryTabHeader' not in src
    assert 'iumrahScrollingHeaderTop' not in src and '.ignoresSafeArea(.container, edges: .top)' not in src
drawer = sidebar.split('struct SidebarDrawerView: View',1)[1].split('struct IumrahLargeScreenSidebar:',1)[0]
order=['IumrahNavigationCopy.bookings','Табло аэропорта','FamilySenderCopy(language: settings.language).title','Гид по умре','Поддержка','AppTab.account.title','IumrahNavigationCopy.services','IumrahJourneySidebarSections()', 'Сохранённые предложения','Недавнее']
assert [drawer.index(x) for x in order] == sorted(drawer.index(x) for x in order)
assert 'history.snapshot(owner: HomePersonalizationStore.owner(account))' in drawer
assert 'chrome.openPackages()' in drawer and 'AppTab.hotels.title(for: settings.language)' in drawer
assert 'ForEach(IumrahJourneyPhase.bookingPhases' in sections
assert 'bookings.showJourneyPreview(phase)' in sections and 'bookings.returnToActualJourney()' in sections
assert 'bookings.journeySessions(accountToken: account.bearerToken)' in sections
assert 'pins.toggle(trip.id, owner: owner, allowedIDs: Set(sessions.map(\\.id)))' in sections
assert 'collapsedGroups: Set<IumrahSidebarGroup> = []' in sections
assert 'chrome.startNewTrip()' in sidebar
# Compact and regular layouts share a single implementation of the preview.
assert 'pilgrimPages(compact: true)' in app and 'pilgrimPages(compact: false)' in app
previewBody = app.split('private func pilgrimPages(compact: Bool)',1)[1].split('private func chooseMode',1)[0]
assert 'IumrahJourneyPreviewView(phase: phase' in previewBody and '.id(phase)' in previewBody
assert 'openMenu: compact ? { chrome.openSidebar() } : nil' in previewBody
assert 'IumrahAdaptivePages.previewTabs(phase)' in preview and 'from: page.tab, preview: true' in preview
assert 'definitions.filter { $0.phase == phase }.map(\\.tab)' in model
state=read('Sources/Core/IumrahJourneyState.swift')
assert 'previewPhase == nil && actualPhase != nil ? actualBookingID : nil' in state
assert 'showPreview(_ phase: IumrahJourneyPhase) { previewPhase = phase }' in state
assert 'returnToActual() { previewPhase = nil }' in state
phases=['verification','payment','preparation','ready','travel','completed']
assert 'case discovery, '+', '.join(phases) in state
for phase in phases:
    expected=['home','hotels','booking','care','account']
    if phase == 'payment': expected[1] = 'documents'
    if phase in ('preparation','ready','travel'): expected=['home','flights','booking','documents','care']
    assert re.findall(r'p\(\.'+phase+r', \.(\w+),',model) == expected,phase
airport = read('Sources/AppShell/IumrahAirportBoardView.swift')
hero = airport.split('private var hero: some View',1)[1].split('private var controls:',1)[0]
assert 'HeaderWordmark' not in hero and 'Табло аэропорта' not in hero
assert 'toggleFavorite(airport)' in hero and 'Button(tr("Выбрать аэропорт", "Choose airport", "Aeroportni tanlash", "Аэропортни танлаш")) { showAirports = true }' in hero
assert '.toolbar(keepsTabBar ? .visible : .hidden, for: .tabBar)' in airport and '.toolbarColorScheme(.dark, for: .navigationBar)' not in airport
for path in ['Sources/Views/Components/IumrahInternalHeader.swift','Sources/AppShell/IumrahAdaptivePageView.swift','Sources/Views/Wallet/IumrahTravelWalletView.swift','Sources/AppShell/IumrahFlightIntelligencePanel.swift']:
    assert '.toolbar(.hidden, for: .tabBar)' in read(path), path
copy = read('Sources/AppShell/IumrahAdaptiveAppShell.swift')
assert 'case .hotels: return "shippingbox"' in copy and '"Пакеты", "Packages"' in copy
for language in ['russian','english','uzbek','uzbekCyrillic','arabic','turkish','indonesian','malay']:
    assert 'case .'+language+':' in copy
print('PASS: five stable tabs, scoped routes, package and hotel actions, native circles, Trips shortcuts and six phase previews')

# Cross-feature regressions caught during final integration.
profile = read('Sources/AppShell/IumrahAccountView.swift')
guest = read('Sources/AppShell/IumrahGuestAccessForm.swift')
assert 'IumrahGuestAccessForm()' in profile and 'loginCard' in guest
assert 'IumrahAccountPreferences(isSignedIn:' in profile and 'profileHeaderActions' not in profile
assert 'IumrahFamilyCircleView()' in profile and 'IumrahTravelCompanionsView()' in profile
native = read('Sources/Core/Components/IumrahNativeTabPage.swift')
assert '.navigationTitle(section.tab.title(for: settings.language))' in native
assert '.navigationBarTitleDisplayMode(.large)' in native and 'IumrahTabMap()' in native
assert '.refreshable { await refresh() }' in native and 'await onRefresh()' in native
assert 'IumrahNativeTabPage(.support' not in adaptive and 'page.tab == .care' not in adaptive
assert 'IumrahNativeTab(tab) == nil ? .hidden : .visible' in read('Sources/AppShell/AppNavigationContainer.swift')
assert all(x not in native for x in ['.blur(', 'UIVisualEffectView', 'HeaderWordmarkLight', 'showsBrand', 'UINavigationBar.appearance', '.scaleEffect('])
assert all(x in drawer for x in ['open(.flights)', 'open(.ziyarats)', 'chrome.openHotels(board: .guide)', 'chrome.presentESIM()'])
for path in ['Sources/AppShell/IumrahTravelCompanionsView.swift', 'Sources/Views/ESIM/ESIMView.swift', 'Sources/Views/Telegram/IumrahTelegramIntegrationView.swift']:
    assert 'bookings.journeySessions(accountToken: account.bearerToken)' in read(path), path
for path in ['Sources/Views/Tabs/HotelsHomeView.swift', 'Sources/Views/Tabs/CareHomeView.swift', 'Sources/Views/Tabs/BookingsHomeView.swift', 'Sources/Views/Home/HomeDashboardView.swift', 'Sources/AppShell/IumrahAccountView.swift']:
    root_source = read(path)
    assert 'IumrahNativeTabPage(' in root_source and 'onRefresh:' in root_source, path
    assert 'IumrahRootScrollingPage(' not in root_source, path
    for retired in ('IumrahPrimaryTabHeader', 'IumrahPrimaryTabScrollChrome', 'IumrahDiscoveryMasthead', 'IumrahDiscoveryLayout.searchOverlap'):
        assert retired not in root_source, path
contact = read('Sources/Views/Tabs/CareHomeView.swift')
# Care header pills scroll to the authorized actions. Only their buttons execute.
assert 'IumrahNativeTabPage(.support' in contact and 'header: { careActions(targets, proxy: proxy) }' in contact
assert 'if !observer && !aiSuppressed && !showDiscoveryCareRequest' in contact
assert 'IumrahAIEntry' not in contact and 'showIntelligence' not in contact
assert 'IumrahAIPage(storage: storage, openTeam: { showTeam = true }, openStaffChat: staffAction)' in contact
assert 'navigationDestination(isPresented: $showTeam) { teamPage }' in contact
assert 'key == chatKey(for: trip)' in contact and 'dismissPilotDestinations()' in contact
assert 'case .phone, .chat, .telegram, .consultant: anchor = .center' in contact
assert 'channel(.phone, url: phone)' in contact and 'channel(.telegram, url: telegram)' in contact
assert 'Button(copy.openChat)' in contact and 'openedChatBookingID = key' in contact
assert 'showDiscoveryCareRequest = true' in contact
assert 'IumrahHeaderPills(' in contact and 'ScrollViewReader' in contact
assert 'proxy.scrollTo(' in contact and 'chrome.requestedChatBookingID = nil' in contact
assert 'selection: snapshot.panel' in trips and 'header: { bookingControls(snapshot) }' in trips
assert '.toolbarColorScheme(.dark, for: .navigationBar)' in native
assert 'item.scrollEdgeAppearance = edge' in native and 'item.standardAppearance = scrolled' in native
assert 'IumrahTabHeaderBackground(actionsHeight: actionsHeight)' in native and 'frame(in: .global)' not in native
assert 'header: { careActions(' in contact and 'header: { Color.clear.frame(height: 0) }' in read('Sources/AppShell/IumrahAccountView.swift')
assert 'chrome.openBooking(id: id)' in sections
for route in ['Sources/Views/RootView.swift','Sources/Views/Home/HomeDashboardView.swift','Sources/AppShell/AccountNotificationsView.swift']:
    assert 'panel: .schedule)' in read(route), route
catalogue = read('Sources/Views/Tabs/HotelsHomeView.swift')
assert 'IumrahDiscoveryControls(selection: activeControl,' in catalogue
assert 'private var mode: Discovery = .packages' in catalogue
assert 'case .packages: return .packages' in catalogue and 'case .hotels: return .hotels' in catalogue
assert 'case .packages:' in catalogue and 'mode = .packages' in catalogue
assert 'chrome.requestedHotelsBoard == nil || chrome.requestedHotelsBoard == .packages' in catalogue
assert 'IumrahPackageCatalog(' in catalogue and 'await packages.load(origin:' in catalogue
assert 'openFavorites: { showFavorites = true }' in catalogue and 'showFavorites = false' in catalogue
assert 'case .favorites: IumrahHaptics.selection() openFavorites()' in ' '.join(header.split()) and 'case .favorites: return "heart"' in header
assert 'case .build: IumrahHaptics.selection() build()' in ' '.join(header.split()) and 'case .packages: IumrahHaptics.selection() chrome.selectPackages()' in ' '.join(header.split())
assert 'chrome.openUmrahPlan()' not in header and '.id(mode)' not in catalogue
assert 'IumrahHomeSearchForm(onSearch: { showOfficialFlights = true }' in catalogue
assert '.navigationDestination(isPresented: $showOfficialFlights)' in catalogue and 'IumrahGuidedFlightSelectionView()' in catalogue
assert '.navigationDestination(isPresented: $showFavorites)' in catalogue
assert 'model: savedHotelCatalog, favoritesOnly: true' in catalogue
assert 'IumrahHotelCitySelector(city: $hotelCity)' in catalogue
hotel_picker = read('Sources/Views/Hotels/NuiteeHotelsCatalogView.swift')
for picker in ['IumrahHotelCitySelector', 'IumrahHotelStarsSelector']:
    source = hotel_picker.split('struct '+picker+': View',1)[1].split('\n}',1)[0]
    assert 'Picker(' in source and '.pickerStyle(.segmented)' in source and 'IumrahHeaderPills' not in source
family_push = app.split('.sheet(isPresented: $familyFromPush)',1)[1].split('.onChange(',1)[0]
assert all('.environmentObject('+x+')' in family_push for x in ['account','bookings','settings','chrome'])
assert 'if board != nil { controls }' in airport and 'if !favorites.isEmpty { favoriteAirports }' in airport
assert 'if hasFilters' in airport and 'onlyMine = false' in airport
assert 'subtitle: tripSummary' in home and 'headlineOptions' not in home and 'summaryVariants' not in home
assert all(item in home for item in ('journey.trip.originCode', 'journey.trip.returnDate.formatted', 'passengerSummary'))
care = read('Sources/Views/Home/IumrahCareRequestView.swift')
assert care.index('try await service.submit(') < care.index('guard result.ok, !result.requestID') < care.index('response = result') < care.index('IumrahHaptics.success()')
assert 'if response == nil' in care and '.safeAreaInset(edge: .bottom)' in care
print('PASS: native roots and account routes, scoped services, refresh, unavailable board, current search summary, confirmed Care request')

# Exercise the real state machine and page model on machines with Swift.
import shutil, subprocess, tempfile
if shutil.which('swiftc'):
    with tempfile.TemporaryDirectory() as tmp:
        main = Path(tmp) / 'main.swift'
        # Exercise the actual route setters with a small state holder in lieu
        # of the SwiftUI runtime. No supplier calls are involved.
        def method(name):
            start = chrome.index("    func " + name + "(")
            return chrome[start:chrome.index("\n    }", start) + 6] + "\n"
        boarding = read("Sources/Models/HotelStorefrontModels.swift").split("struct StorefrontFlightLeg", 1)[0]
        search = chrome[chrome.index("struct IumrahHotelTabSearch:"):chrome.index("final class AppChromeStore:")]
        routes = "".join(method(name) for name in ("navigate", "findHotels", "selectPackages", "openPackages", "openHotels", "openPackage"))
        main.write_text(boarding + search + r'''
enum IumrahHaptics { static func selection() {} }
final class Routes {
    weak var pilgrimRoutes: Routes?
    var currentTab: AppTab = .home
    var requestedTab: AppTab?
    var requestedContextBookingID: String?
    var isGuidedUmrahSearch = false
    var requestedHotelTabSearch: IumrahHotelTabSearch?
    var requestedManualFlightDirection: Int?
    var requestedManualHotelCity: String?
    var requestedHotelsBoard: HotelsShowcaseBoard?
    var requestedPackageID: String?
    var manualBoardRevision = 0
''' + routes + r'''
}
let pilgrim = Routes()
let observer = Routes()
observer.pilgrimRoutes = pilgrim
observer.openPackages()
precondition(observer.currentTab == .hotels && pilgrim.requestedTab == nil)
observer.navigate(to: .booking)
precondition(pilgrim.requestedTab == .booking && observer.currentTab == .hotels)
observer.currentTab = .booking // observer's Locator
observer.navigate(to: .care)
precondition(observer.currentTab == .care && pilgrim.requestedTab == .booking)
let router = Routes()
let search = IumrahHotelTabSearch(city: "madinah", checkin: .now, nights: 3, adults: 2)
router.findHotels(search)
precondition(router.requestedHotelsBoard == .hotels && router.requestedHotelTabSearch == search)
router.isGuidedUmrahSearch = true
router.requestedManualFlightDirection = 1
router.requestedManualHotelCity = "makkah"
router.openPackages()
precondition(router.requestedTab == .hotels && router.currentTab == .hotels)
precondition(router.requestedHotelsBoard == .packages && router.requestedHotelTabSearch == nil)
precondition(!router.isGuidedUmrahSearch && router.requestedManualFlightDirection == nil && router.requestedManualHotelCity == nil)
router.openHotels(board: .hotels)
precondition(router.requestedHotelsBoard == .hotels && router.currentTab == .hotels)
router.selectPackages()
precondition(router.requestedHotelsBoard == .packages && router.currentTab == .hotels)
router.openPackage(id: "1234567890")
precondition(router.requestedHotelsBoard == .packages && router.requestedPackageID == "1234567890")
var machine = IumrahJourneyStateMachine()
let trip = IumrahJourneyCandidate(id: "local", status: .phase(.payment), startDate: "2027-02-11", updatedAt: "2026-12-19")
let normal: [AppTab] = [.home, .hotels, .booking, .care, .account]
for phase in [nil, IumrahJourneyPhase.discovery] + IumrahJourneyPhase.bookingPhases.map(Optional.some) {
    precondition(IumrahAdaptivePages.tabs(phase) == normal)
    precondition(IumrahAdaptivePages.title(.hotels, phase: phase) == "Пакеты")
    precondition(IumrahAdaptivePages.symbol(.hotels, phase: phase) == "shippingbox")
    for root in [AppTab.home, .hotels, .booking, .care, .account] {
        precondition(!IumrahAdaptivePages.usesLegacyDestination(root, phase: phase))
    }
    for auxiliary in [AppTab.flights, .documents] {
        precondition(IumrahAdaptivePages.usesLegacyDestination(auxiliary, phase: phase))
    }
}
for candidates in [[IumrahJourneyCandidate](), [trip]] {
    if !candidates.isEmpty { precondition(machine.selectBooking(trip.id, candidates: candidates)) }
    let before = machine.snapshot(candidates: candidates, sync: .current, emptyIsKnown: true)
    for phase in IumrahJourneyPhase.bookingPhases {
        machine.showPreview(phase)
        let snapshot = machine.snapshot(candidates: candidates, sync: .current, emptyIsKnown: true)
        precondition(snapshot.presentation == .preview(phase))
        precondition(snapshot.actualBookingID == before.actualBookingID && snapshot.operationalBookingID == nil)
        precondition(IumrahAdaptivePages.tabs(phase) == normal)
        let tabs = IumrahAdaptivePages.previewTabs(phase)
        precondition(tabs.first == .home && tabs.count == 5 && Set(tabs).count == 5)
        for tab in tabs { precondition(IumrahAdaptivePages.definition(phase, tab) != nil) }
        precondition(IumrahAdaptivePages.targetTab(for: .flights, phase: phase, from: .home, preview: true) == (tabs.contains(.flights) ? AppTab.flights : nil))
        precondition(IumrahAdaptivePages.targetTab(for: .documents, phase: phase, from: .home, preview: true) == (tabs.contains(.documents) ? AppTab.documents : nil))
        precondition(IumrahAdaptivePages.targetTab(for: .documents, phase: phase, from: .home) == nil)
    }
    machine.returnToActual()
    precondition(machine.snapshot(candidates: candidates, sync: .current, emptyIsKnown: true) == before)
}
''')
        binary = Path(tmp) / 'journey-preview'
        subprocess.run(['swiftc', str(root/'Sources/Core/IumrahJourneyState.swift'),
                        str(root/'Sources/Core/IumrahAdaptivePageModel.swift'), str(main), '-o', str(binary)], check=True)
        subprocess.run([str(binary)], check=True)
        print('PASS: Swift hotel and package routing, guest and selected booking preview round trips')
else:
    print('SKIP: Swift state machine execution needs swiftc')
