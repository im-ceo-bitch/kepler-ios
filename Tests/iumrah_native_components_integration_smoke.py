#!/usr/bin/env python3
"""Source-level integration contracts; UI compilation and motion remain Xcode/device QA."""
from pathlib import Path
import json
root = Path(__file__).resolve().parents[1]
def read(path): return (root/path).read_text()
menu=read('Sources/AppShell/SidebarDrawerView.swift')
shell=read('Sources/AppShell/IumrahAdaptiveAppShell.swift')
app=read('Sources/Views/RootView.swift')
chrome=read('Sources/AppShell/AppChromeStore.swift')
launch=read('Sources/App/IumrahLaunchExperience.swift')
mark=read('Sources/App/IumrahSignatureLaunchLayer.swift')
assert menu.count('NavigationOverlay(isPresented:') == 1
assert shell.count('SidebarDrawerHost {') == 1
model=read('Sources/Core/IumrahAdaptivePageModel.swift')
tabs=model.split('static func tabs(',1)[1].split('static func title(',1)[0]
assert '[.home, .hotels, .booking, .care, .account]' in tabs and 'switch' not in tabs
assert 'IumrahAdaptivePages.tabs(actualPhase)' in app
assert 'ForEach(visibleTabs, id: \\.self)' in app and '.tag(tab)' in app
assert 'EmptyView() // Existing native TabView' in menu
assert 'chrome.isInternalNavigationActive' in menu and 'chrome.isImmersiveMode' in menu
assert all('navigate(.'+tab+')' in menu for tab in ['home','booking','care','account'])
assert 'chrome.openPackages()' in menu and 'func openPackages()' in chrome
assert 'open(.saved(nil))' in menu and 'SavedJourneysView(initialPackageID: id)' in menu
assert 'TripSummaryOwnerCredential.all()' in menu and 'saved.prefix(3)' in menu and '!= "converted"' in menu
assert all(s in menu for s in ['snapshot(owner: HomePersonalizationStore.owner(account))','chrome.resumeSidebarActivity(.flight(trip))','chrome.resumeSidebarActivity(.smart(draft))','HomeRecentHotelDestination(visit: visit)','chrome.startNewTrip()', 'chrome.navigate(to: tab)', 'open(.advisor)'])
assert 'sidebarActivityRoute = route' in chrome
assert 'openUmrahPlan()' in chrome.split('func startNewTrip()',1)[1].split('func startFlightFirstTrip()',1)[0]
drawer=menu.split('struct SidebarDrawerView: View',1)[1].split('struct IumrahLargeScreenSidebar:',1)[0]
assert drawer.index('ScrollView(showsIndicators: false)') < drawer.index('header.padding') < drawer.index('IumrahJourneySidebarSections()')
header=drawer.split('private var header: some View',1)[1].split('private func navigate',1)[0]
assert 'HeaderWordmarkLight' in header and '.scaledToFit()' in header and 'Платформа индивидуальной умры' in header
assert 'openControls: {' in menu and 'SidebarBottomControls()' in menu.split('openControls: {',1)[1].split('}',1)[0]
assert 'OverlayConfiguration.reference' in menu and 'largeScreen ? 24 : 104' in drawer
kit=read('Packages/NavigationOverlayKit/Sources/NavigationOverlayKit/NavigationOverlay.swift')
assert 'tapOutsideToDismiss' in kit and '.accessibilityAction(.escape)' in kit
controls=menu.split('private struct SidebarBottomControls:',1)[1]
assert controls.count('Button {')==1 and 'Image(systemName:' not in controls
home=read('Sources/Views/Home/HomeDashboardView.swift')
assert 'guard activity.smart == draft' in home and 'guard activity.flightSearch == trip' in home
assert 'NativeLaunchMark(logo:' in mark and 'background: .white' in mark and 'tint: .black' in mark
assert 'SignatureHeaderDock' not in mark+launch and 'signatureHeaderDockTarget' not in mark+launch
assert 'SplashTiming.minimumDuration' in launch and 'SplashTiming.exitDuration' in launch
assert 'quickActions.pendingRequest == nil, launchLink == nil' in launch
assert 'if splashVisible { finish() }' in launch and 'IumrahLaunchGate.claim()' in launch
assert 'if !reduceMotion' in launch
colors=json.loads(read('Resources/Assets.xcassets/LaunchBackground.colorset/Contents.json'))['colors'][0]['color']['components']
assert all(float(colors[x])==1 for x in ['red','green','blue','alpha'])
assert 'path: Packages/NavigationOverlayKit' in read('project.yml') and 'path: Packages/NativeSplashKit' in read('project.yml')
print('PASS: single overlay / five tabs / real saved and recent routes / auth-scoped activity / white splash / cold launch gate / local packages')
