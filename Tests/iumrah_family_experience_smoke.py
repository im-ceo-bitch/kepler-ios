#!/usr/bin/env python3
"""Family block 01. Exercises the actual state, link adapter and localized copy without an iOS runtime."""
from pathlib import Path
import plistlib
import subprocess
import tempfile
import re

project = Path(__file__).resolve().parents[1]
sources = project / 'Sources'
def read(name):
    return (sources / name).read_text(encoding='utf8')

app = read('Views/RootView.swift')
launch = read('App/IumrahLaunchExperience.swift')
space = read('AppShell/IumrahFamilyObserverWorkspace.swift')
landing = read('AppShell/FamilyObserverLanding.swift')
picker = read('AppShell/FamilyModeEntry.swift')
auth = read('AppShell/IumrahGuestAccessForm.swift')
drawer = read('AppShell/SidebarDrawerView.swift')
profile = read('AppShell/IumrahAccountView.swift')
assert 'case overview, packages, locator, support, profile' in space
assert 'TabView(selection: $chrome.currentTab)' in space and 'AppNavigationContainer(tab: section.slot)' in space
assert all(page in space for page in ('HotelsHomeView()', 'CareHomeView()', 'IumrahAccountView()', 'FamilyObserverLocator(', 'FamilyObserverLanding('))
assert 'isAuthenticated' not in space + landing
assert 'familyEnabled = false' in read('Core/IumrahClientReleasePolicy.swift')
assert not any(token in landing + space for token in ('CLLocationManager', 'requestWhenInUseAuthorization', 'requestAlwaysAuthorization', 'UserDefaults', 'IumrahFamilyCircleView('))
assert 'FamilyInvitation.from(launchLink)' in app and 'SmartConfiguratorFlow(firstLaunch: true)' in app
assert 'modes.mounted.contains(.observer)' in app and 'modes.mounted.contains(.pilgrim)' in app
assert 'observerChrome' in app and 'sharedChrome.openPackage(' in app and 'sharedChrome.openChat(' in app
assert 'modes.needsPilgrimIntroduction' in app and 'await bookings.restoreAccountTrips(token: token)' in app
assert 'chrome.currentTab = section.slot' in drawer and 'modePicker(switchMode)' in drawer
assert 'pinnedSymbol: destination.symbol' in picker and 'pinRevealDuration: 0.55' in picker
assert 'ObserverAccountActions()' in profile and 'if !observer { IumrahIdentityCardScreen' in profile
assert 'FamilyEntrySignInView(mode: mode)' in auth and 'if !contactOnly' in auth
assert 'Привязать' not in landing + picker and 'iumrah ID' not in landing + picker
info = plistlib.loads((project / 'Resources/Info.plist').read_bytes())
assert 'NSCameraUsageDescription' in info
for strings in (project/'Resources').glob('*.lproj/InfoPlist.strings'):
    assert strings.read_text().count('"NSCameraUsageDescription"') == 1, strings
assert 'AVCaptureDevice.requestAccess(for: .video)' in read('AppShell/FamilyQRScanner.swift')
assert '.sheet(isPresented: $scanning, onDismiss:' in landing
print('PASS: workspace integration, observer privacy and deferred camera access')

def declaration(text, name):
    start = text.index(name)
    i = text.index('{', start) + 1
    depth = 1
    while depth:
        depth += (text[i] == '{') - (text[i] == '}')
        i += 1
    return text[start:i] + '\n'

settings = read('AppShell/AppSettingsStore.swift')
nav = read('AppShell/IumrahAdaptiveAppShell.swift')
copy = read('AppShell/FamilyObserverCopy.swift')
items = re.findall(r'var (\w+): String \{', copy)
assert len(items) >= 17
main = 'import Foundation\nenum AppSettingsStore {\n'
main += settings[settings.index('enum Language:'):settings.index('var isRightToLeft:')] + '}\n}\n'
main += 'enum IumrahNavigationCopy {\n' + declaration(nav, 'static func text(') + '}\n'
main += declaration(launch, 'struct IumrahLaunchLink:')
main += declaration(read('Core/TogetherModels.swift'), 'struct TogetherTicket:')
main += declaration(app, 'private enum RootLaunchURLAdapter')
main += r'''
let token = String(repeating: "a", count: 64)
let url = URL(string: "https://go.iumrah.app/family/invite/" + token)!
let journey = URL(string: "iumrah://family/together/" + token)!
precondition(RootLaunchURLAdapter.resolve(IumrahLaunchLink(url: journey)) == journey)
precondition(FamilyInvitation.from(journey) == nil && TogetherTicket(scanned: url.absoluteString) == nil)
precondition(RootLaunchURLAdapter.resolve(IumrahLaunchLink(url: URL(string: journey.absoluteString + "?fake")!)) == nil)
let first = IumrahLaunchLink(url: url)
let second = IumrahLaunchLink(url: url)
precondition(first.id != second.id && RootLaunchURLAdapter.resolve(first) == url)
let unknown = IumrahLaunchLink(url: URL(string: "https://external.example/family/invite/" + token)!)
precondition(RootLaunchURLAdapter.resolve(unknown) == nil)
let widget = IumrahLaunchLink(url: URL(string: "iumrah://widget/account")!)
precondition(RootLaunchURLAdapter.resolve(widget) == widget.url)
let incoming = RootLaunchURLAdapter.resolve(first).flatMap(FamilyInvitation.from)
precondition(incoming?.code == token)
for language in AppSettingsStore.Language.allCases {
    let c = FamilyObserverCopy(language: language)
    let labels = [''' + ', '.join('c.'+i for i in items) + r''']
    precondition(labels.allSatisfy { !$0.isEmpty && !$0.contains("iumrah ID") })
    precondition(FamilyModeCopy.title(.pilgrim, language) != FamilyModeCopy.title(.observer, language))
    for mode in FamilyMode.allCases {
        let strings = [FamilyModeCopy.choice(mode, language), FamilyModeCopy.detail(mode, language),
                       FamilyModeCopy.title(mode, language), FamilyModeCopy.switching(mode, language)]
        precondition(strings.allSatisfy { !$0.isEmpty })
    }
}
print("PASS: launch envelopes, repeated URLs, localized destinations and invitation copy")
'''
with tempfile.TemporaryDirectory() as temp:
    dest = Path(temp)
    def run(files, name):
        binary = dest/name
        subprocess.run(['swiftc', '-swift-version', '5', *files, '-o', binary], check=True, cwd=project)
        subprocess.run([binary], check=True, cwd=project)
    core = ['Sources/Core/IumrahFamilyPolicy.swift', 'Sources/Core/FamilyModeState.swift']
    run(core + ['Tests/FamilyModeStateSmoke.swift'], 'state')
    entry = dest/'main.swift'
    entry.write_text(main)
    run(core + ['Sources/AppShell/FamilyObserverCopy.swift', 'Sources/AppShell/FamilyModeCopy.swift', entry], 'links')
