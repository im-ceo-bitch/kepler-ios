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
assert 'onFlightsSelect: openOfficialFlights' in layout and 'onPackagesSelect:' in layout
assert layout.index('.id("journey-search")') < layout.index('IumrahFamilyEntryCard()')
assert 'HomeRecentActivitySection(' in layout and 'homeIncludedServicesSection' in layout
assert '.background(Color.iumrahPageBackground.ignoresSafeArea())' not in layout
scroll = read('Sources/Core/Components/IumrahRootScrollingPage.swift')
actions = header.split('struct IumrahHomeHeaderActions:',1)[1].split('struct IumrahDiscoveryControls:',1)[0]
assert 'IumrahHeaderPills(' in actions and 'LazyVGrid' not in actions
assert actions.index('"sparkles"') < actions.index('"airplane"') < actions.index('"suitcase"') < actions.index('"bed.double"')
adaptive = read('Sources/AppShell/IumrahAdaptivePageView.swift')
assert 'IumrahHeaderPills(labels: page.quick.map' in read('Sources/AppShell/IumrahJourneyPreviewView.swift')
assert 'IumrahHeaderPills(labels: quick.map' in adaptive and 'showsNavigationControls: !contextual' in adaptive
assert 'journeyFacts(session)' in adaptive and 'IumrahJourneyProgress(' in adaptive
assert 'chrome.openSidebar()' in header and 'chrome.openNotifications()' in header and 'IumrahSignatureHelpButton()' in header
assert all(f'case {i}: {action}' in header for i,action in enumerate(('onHomeSelect()', 'onFlightsSelect()', 'onPackagesSelect()', 'chrome.openHotels(board: .hotels)')))
sidebar = read('Sources/AppShell/SidebarDrawerView.swift')
sections = read('Sources/AppShell/IumrahJourneySidebarSections.swift')
preview = read('Sources/AppShell/IumrahJourneyPreviewView.swift')
for src in (scroll,header,preview,sidebar,read('Sources/AppShell/AppNavigationContainer.swift')):
    assert 'Color.iumrahSignatureBlack.ignoresSafeArea(edges: .top)' not in src
    assert 'Color.iumrahSignatureBlack.frame(height: 1)' not in src
assert scroll.index('ScrollView(showsIndicators: false)') < scroll.index('IumrahPrimaryHeaderBrandRow()') < scroll.index('page.environment')
assert '.refreshable { await onRefresh() }' in scroll
assert '.padding(.top, fullBleedHeader ? 0 : 10)' in scroll and '.padding(.horizontal, IumrahDesign.pagePadding)' in header
for src in (header, preview, scroll, adaptive):
    assert 'IumrahWorldDotsHeaderBackground' not in src and 'IumrahPrimaryTabHeader' not in src
    assert 'iumrahScrollingHeaderTop' not in src and '.ignoresSafeArea(.container, edges: .top)' not in src
drawer = sidebar.split('struct SidebarDrawerView: View',1)[1].split('struct IumrahLargeScreenSidebar:',1)[0]
order=['Мои поездки','Табло аэропорта','Близкие и локатор','Гид по умре','Поддержка','AppTab.account.title','IumrahNavigationCopy.services','IumrahJourneySidebarSections()', 'Сохранённые предложения','Недавнее']
assert [drawer.index(x) for x in order] == sorted(drawer.index(x) for x in order)
assert 'history.snapshot(owner: HomePersonalizationStore.owner(account))' in drawer
assert 'ForEach(IumrahJourneyPhase.bookingPhases' in sections
assert 'bookings.showJourneyPreview(phase)' in sections and 'bookings.returnToActualJourney()' in sections
assert 'bookings.journeySessions(accountToken: account.bearerToken)' in sections
assert 'pins.toggle(trip.id, owner: owner, allowedIDs: Set(sessions.map(\\.id)))' in sections
assert 'collapsedGroups: Set<IumrahSidebarGroup> = []' in sections
assert 'chrome.startNewTrip()' in sidebar
assert app.count('IumrahJourneyPreviewView(phase: phase') == 2 and app.count('.id(phase)') >= 2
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
assert '.toolbar(.hidden, for: .tabBar)' in airport and '.toolbarColorScheme(.dark, for: .navigationBar)' not in airport
for path in ['Sources/Views/Components/IumrahInternalHeader.swift','Sources/AppShell/IumrahAdaptivePageView.swift','Sources/Views/Wallet/IumrahTravelWalletView.swift','Sources/AppShell/IumrahFlightIntelligencePanel.swift']:
    assert '.toolbar(.hidden, for: .tabBar)' in read(path), path
copy = read('Sources/AppShell/IumrahAdaptiveAppShell.swift')
for language in ['russian','english','uzbek','uzbekCyrillic','arabic','turkish','indonesian','malay']:
    assert 'case .'+language+':' in copy
print('PASS: five fixed native tabs; scoped contextual routes; opaque scrollable capsules; compact navigation; original menu and six phase previews; compact airport and detail chrome')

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
assert 'IumrahNativeTabPage(section' in adaptive and 'IumrahNativeTab(page.tab)' in adaptive
assert 'IumrahNativeTab(tab) == nil ? .hidden : .visible' in read('Sources/AppShell/AppNavigationContainer.swift')
assert all(x not in native for x in ['.blur(', 'UIVisualEffectView', '.toolbarBackground(', 'UINavigationBar.appearance', '.scaleEffect('])
assert all(x in drawer for x in ['open(.flights)', 'open(.ziyarats)', 'chrome.openHotels(board: .guide)', 'chrome.presentESIM()'])
for path in ['Sources/AppShell/IumrahTravelCompanionsView.swift', 'Sources/Views/ESIM/ESIMView.swift', 'Sources/Views/Telegram/IumrahTelegramIntegrationView.swift']:
    assert 'bookings.journeySessions(accountToken: account.bearerToken)' in read(path), path
for path in ['Sources/Views/Tabs/HotelsHomeView.swift', 'Sources/Views/Tabs/CareHomeView.swift', 'Sources/Views/Tabs/BookingsHomeView.swift', 'Sources/Views/Home/HomeDashboardView.swift', 'Sources/AppShell/IumrahAccountView.swift']:
    root_source = read(path)
    if path.endswith(('HomeDashboardView.swift','HotelsHomeView.swift')):
        assert 'scrollingRefresh: true' in root_source and 'IumrahRootScrollingPage(' in root_source, path
    else:
        assert 'IumrahNativeTabPage(' in root_source and 'onRefresh:' in root_source, path
    for retired in ('IumrahPrimaryTabHeader', 'IumrahPrimaryTabScrollChrome', 'IumrahDiscoveryMasthead', 'IumrahDiscoveryLayout.searchOverlap'):
        assert retired not in root_source, path
contact = read('Sources/Views/Tabs/CareHomeView.swift')
assert 'IumrahHeaderPills(' in contact and 'chatAvailable, true]' in contact
assert all(f'case {i}: {action}' in contact for i,action in enumerate(('openPhone()', 'openTelegram()', 'openDefaultChat()', 'showDiscoveryCareRequest = true')))
assert 'selection: bookingPanel' in read('Sources/Views/Tabs/BookingsHomeView.swift')
assert 'IumrahDiscoveryControls(selection: mode' in read('Sources/Views/Tabs/HotelsHomeView.swift')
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
        main.write_text(r'''
import Foundation
var machine = IumrahJourneyStateMachine()
let trip = IumrahJourneyCandidate(id: "local", status: .phase(.payment), startDate: "2027-02-11", updatedAt: "2026-12-19")
let normal: [AppTab] = [.home, .hotels, .booking, .care, .account]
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
        print('PASS: Swift guest and selected booking preview round trips')
else:
    print('SKIP: Swift state machine execution needs swiftc')
