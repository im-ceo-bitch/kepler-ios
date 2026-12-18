#!/usr/bin/env python3
"""Block 02 source integration contracts. No simulated device or Swift compilation."""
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
assert 'tabs(phase).contains(target)' in model
assert 'if tab == .hotels {' in model and 'if tab == .account {' in model
assert 'TabView(selection: adaptiveTabSelection)' in app
assert 'ForEach(visibleTabs, id: \\.self)' in app
assert 'Label(tab.title(for: settings.language), systemImage: tab.systemImage)' in app
assert 'IumrahAdaptiveRootIdentity(bookingID: adaptiveSnapshot?.actualBookingID, owner: account.iumrahID)' in app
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
pills = header.split('struct IumrahHeaderPills:',1)[1].split('struct IumrahHeaderCapsuleActions',1)[0]
assert 'ScrollView(.horizontal, showsIndicators: false)' in pills
assert 'ForEach(labels.indices' in pills and 'IumrahGlassGroup(spacing: 8)' in pills
assert '.iumrahGlass(in: Capsule(), interactive: allowed(index)' in pills
assert 'selection == index ? .isSelected' in pills
assert 'proxy.scrollTo(next, anchor: .center)' in pills and 'accessibilityReduceMotion' in pills
assert 'LazyVGrid' not in pills and 'extraIndices' not in pills
assert all('chrome.openHotels(board: .'+name+')' in header for name in ['hotels','flights','transfer','guide','summary'])
home = read('Sources/Views/Home/HomeDashboardView.swift')
layout = home.split('private var marketingHome:',1)[1].split('private var dashboardCopy:',1)[0]
assert 'IumrahDiscoveryMasthead(selection: 0' in layout
assert 'onFlightsSelect: openOfficialFlights' in layout and 'onPackagesSelect:' in layout
assert layout.index('.id("journey-search")') < layout.index('IumrahFamilyEntryCard()')
assert 'HomeRewardsOffersSection()' in layout and 'homeIncludedServicesSection' in layout
assert '.background(Color.iumrahPageBackground.ignoresSafeArea())' not in layout
scroll = read('Sources/Core/Components/IumrahRootScrollingPage.swift')
assert 'Color.iumrahSignatureBlack.ignoresSafeArea(edges: .top)' in scroll
assert 'Color.iumrahSignatureBlack.frame(height: 1)' not in scroll
assert 'Color.iumrahSignatureBlack.ignoresSafeArea(edges: .top)' in read('Sources/AppShell/AppNavigationContainer.swift')
sidebar = read('Sources/AppShell/SidebarDrawerView.swift')
sections = read('Sources/AppShell/IumrahJourneySidebarSections.swift')
drawer = sidebar.split('struct SidebarDrawerView: View',1)[1].split('struct IumrahSidebarRow:',1)[0]
assert 'NavigationOverlay(isPresented:' in sidebar and 'EmptyView() // CTA belongs' in sidebar
assert 'Rectangle().fill(.regularMaterial)' in drawer and '.environment(\\.colorScheme, .light)' in drawer
assert 'accessibilityReduceTransparency' in drawer and 'Color.white' in drawer
assert drawer.index('header.padding') < drawer.index('ScrollView(showsIndicators: false)') < drawer.index('SidebarBottomControls()')
assert drawer.count('SidebarBottomControls()') == 1 and 'ForEach(IumrahAdaptivePages.tabs(nil)' in drawer
assert 'TripSummaryOwnerCredential.all()' not in drawer and 'open(.saved(nil))' in drawer
assert 'history.snapshot(owner: HomePersonalizationStore.owner(account))' in drawer
assert 'showJourneyPreview' not in sections and 'bookingPhases' not in sections
assert 'bookings.journeySessions(accountToken: account.bearerToken)' in sections
assert 'pins.toggle(trip.id, owner: owner, allowedIDs: Set(sessions.map(\\.id)))' in sections
assert 'expandedGroups: Set<IumrahSidebarGroup> = []' in sections and 'unpinnedGroups' in sections
assert 'geometry.safeAreaInsets.top' in sidebar
assert 'chrome.startNewTrip()' in sidebar
airport = read('Sources/AppShell/IumrahAirportBoardView.swift')
hero = airport.split('private var hero: some View',1)[1].split('private var controls:',1)[0]
assert 'HeaderWordmark' not in hero and 'Табло аэропорта' not in hero
assert 'toggleFavorite(airport)' in hero and 'Button(tr("Выбрать аэропорт", "Choose airport", "Aeroportni tanlash", "Аэропортни танлаш")) { showAirports = true }' in hero
assert '.toolbar(.hidden, for: .tabBar)' in airport and '.toolbarColorScheme(.dark, for: .navigationBar)' in airport
for path in ['Sources/Views/Components/IumrahInternalHeader.swift','Sources/AppShell/IumrahAdaptivePageView.swift','Sources/Views/Wallet/IumrahTravelWalletView.swift','Sources/AppShell/IumrahFlightIntelligencePanel.swift']:
    assert '.toolbar(.hidden, for: .tabBar)' in read(path), path
copy = read('Sources/AppShell/IumrahAdaptiveAppShell.swift')
for language in ['russian','english','uzbek','uzbekCyrillic','arabic','turkish','indonesian','malay']:
    assert 'case .'+language+':' in copy
print('PASS: five fixed native tabs; scoped contextual routes; native horizontal glass carousel; root safe-area backing; light drawer and real bookings; compact airport and detail chrome')

# Cross-feature regressions caught during final integration.
profile = read('Sources/AppShell/IumrahAccountView.swift')
assert 'loginCard.id("account-login")' in profile and 'proxy.scrollTo("account-login"' in profile
assert profile.count('.id("account-settings")') == 2 and 'proxy.scrollTo("account-settings"' in profile
assert 'case .family: IumrahFamilyCircleView()' in profile and 'IumrahTravelCompanionsView()' in profile
for path in ['Sources/AppShell/IumrahTravelCompanionsView.swift', 'Sources/Views/ESIM/ESIMView.swift', 'Sources/Views/Telegram/IumrahTelegramIntegrationView.swift']:
    assert 'bookings.journeySessions(accountToken: account.bearerToken)' in read(path), path
for path in ['Sources/Views/Tabs/HotelsHomeView.swift', 'Sources/Views/Tabs/CareHomeView.swift', 'Sources/Views/Tabs/BookingsHomeView.swift', 'Sources/Views/Home/HomeDashboardView.swift', 'Sources/AppShell/IumrahAccountView.swift']:
    assert 'scrollingRefresh: true' in read(path), path
assert 'if board != nil { controls }' in airport and 'if !favorites.isEmpty { favoriteAirports }' in airport
assert 'if hasFilters' in airport and 'onlyMine = false' in airport
assert 'activeTab && scenePhase == .active && !reduceMotion && !voiceOver' in home
assert 'summaryVariants: headlineOptions' in home
care = read('Sources/Views/Home/IumrahCareRequestView.swift')
assert care.index('try await service.submit(') < care.index('guard result.ok, !result.requestID') < care.index('response = result') < care.index('IumrahHaptics.success()')
assert 'if response == nil' in care and '.safeAreaInset(edge: .bottom)' in care
print('PASS: account anchors, scoped services, refresh, unavailable board, motion, confirmed Care request')
