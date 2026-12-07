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
assert all(f'.tag(AppTab.{tab})' in app for tab in ['home','hotels','booking','care','account'])
assert 'EmptyView() // Existing native TabView' in menu
assert 'chrome.isInternalNavigationActive' in menu and 'chrome.isImmersiveMode' in menu
assert menu.count('style: .primary') == 3
assert all(s in menu for s in ['TripSummaryOwnerCredential.all()', 'snapshot(owner: HomePersonalizationStore.owner(account))','chrome.resumeSidebarActivity(.flight(trip))','chrome.resumeSidebarActivity(.smart(draft))','HomeRecentHotelDestination(visit: visit)','chrome.startNewTrip()', 'navigate(.booking)','navigate(.care)'])
assert 'sidebarActivityRoute = route' in chrome
assert 'openUmrahPlan()' in chrome.split('func startNewTrip()',1)[1].split('func startFlightFirstTrip()',1)[0]
assert menu.count('primaryWeight: .bold')==3
assert 'OverlaySidebarRow("Umrah Guide"' in menu
header=menu.split('private var header: some View',1)[1].split('private func navigate',1)[0]
assert '190.4' in header and '64.6' in header and 'sidebarTagline' in header
assert 'Menu {' not in header and 'Button {' not in header and 'ellipsis' not in header and 'xmark' not in header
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
