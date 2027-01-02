#!/usr/bin/env python3
"""Exercise the actual catalogue controls with a local router and no Apple SDK."""
from pathlib import Path
import subprocess
import tempfile

sources = Path(__file__).resolve().parents[1] / "Sources"
def read(path):
    return (sources / path).read_text()

def declaration(content, signature):
    start = content.index(signature)
    i = content.index('{', start) + 1
    depth = 1
    while depth:
        depth += (content[i] == '{') - (content[i] == '}')
        i += 1
    return content[start:i] + '\n'

nav = read('AppShell/IumrahAdaptiveAppShell.swift')
settings = read('AppShell/AppSettingsStore.swift')
header = read('Core/Components/IumrahSignatureHeaders.swift')
page = read('Core/Components/IumrahNativeTabPage.swift')
packages = read('Views/Tabs/HotelsHomeView.swift')
home = read('Views/Home/HomeDashboardView.swift')
trips = read('Views/Tabs/BookingsHomeView.swift')
assert 'mode = .build' in declaration(packages, 'private func openOfficialConfigurator(')
assert 'chrome.' not in declaration(packages, 'private func openOfficialConfigurator(')
assert 'IumrahHomeSearchForm(' in packages and 'IumrahHomeSearchForm(' in home
assert 'IumrahGuidedFlightSelectionView()' in packages and 'IumrahGuidedFlightSelectionView()' in home
assert 'TimelineView(.explicit(changes))' in trips and 'Text(timerInterval:' in trips
assert 'TimelineView(.periodic' not in trips
assert '.id(mode)' not in packages
assert '.onChange(of: mode)' not in packages.split('private var catalogue:')[0]
assert 'IumrahPrimaryHeaderBrandRow' not in read('Views/Home/HomeVideoCarousel.swift')
assert 'ToolbarSpacer(.fixed' in page and page.count('ToolbarItem(placement: .topBarTrailing)') == 2

swift = 'import Foundation\nstruct AppSettingsStore {\n'
swift += settings[settings.index('enum Language:'):settings.index('var isRightToLeft:')]+'}\nlet language: Language\n}\n'
swift += declaration(read('Core/IumrahAdaptivePageModel.swift'), 'enum AppTab:')
swift += declaration(nav,'extension AppTab {')
swift += declaration(page, 'enum IumrahNativeTab:')
swift += 'enum IumrahNavigationCopy {\n'
for helper in ['text','myPackage','team','flights','transfer','trips','documents']:
    swift += declaration(nav, 'static func '+helper+'(')
swift += '}\n'
swift += 'struct IumrahHeaderPills {\n'
swift += header.split('struct IumrahHeaderPills: View {',1)[1].split('@Environment',1)[0]+'}\n'
swift += declaration(header, 'extension IumrahNavigationCopy {')
swift += declaration(header, 'enum IumrahDiscoveryAction:')
swift += declaration(read('Models/HotelStorefrontModels.swift'), 'enum HotelsShowcaseBoard:')
swift += """
enum IumrahDesign { static let pagePadding: CGFloat = 18 }
enum IumrahHaptics {
    static var count = 0
    static func selection() { count += 1 }
}
enum L10n { static func text(_ key:String, _ l:AppSettingsStore.Language)->String { key } }
final class Router {
    var result = ""
    var currentTab: AppTab = .hotels
    var requestedTab: AppTab?
    var isGuidedUmrahSearch = false
    var requestedHotelsBoard: HotelsShowcaseBoard?
    var manualBoardRevision = 0
    func selectPackages() { requestedHotelsBoard = .packages }
"""
swift += declaration(read('AppShell/AppChromeStore.swift'), 'func openHotels(')
swift += """
}
struct Controls {
    let settings: AppSettingsStore
    let chrome: Router
    var manual: (componentCount: Int, unused: Bool) = (3,false)
    let selection: IumrahDiscoveryAction
    let build: () -> Void
    let openFavorites: () -> Void
    func buildStrip() -> IumrahHeaderPills {
"""
body = declaration(header.split('struct IumrahDiscoveryControls: View {',1)[1], 'var body: some View {')
swift += body.split('{',1)[1].replace('        IumrahHeaderPills(', '        return IumrahHeaderPills(', 1)
swift += """
}
let roots: [AppTab] = [.home, .hotels, .booking, .care, .account, .together]
for tab in AppTab.allCases {
    if roots.contains(tab) {
        precondition(IumrahNativeTab(tab)?.tab == tab)
    } else {
        precondition(IumrahNativeTab(tab) == nil)
    }
}
let expected = ["build","packages","hotels","favorites","flights","transfer","guide","summary"]
var count = 0
for language in AppSettingsStore.Language.allCases {
    for selected in IumrahDiscoveryAction.allCases {
        let router = Router()
        let strip = Controls(settings: AppSettingsStore(language:language), chrome:router,
            selection:selected, build:{router.result="build"}, openFavorites:{router.result="favorites"}).buildStrip()
        precondition(strip.selection == selected.rawValue)
        precondition(strip.labels.count == expected.count && Set(strip.labels).count == expected.count)
        precondition(strip.symbols.prefix(4) == ["sparkles","shippingbox","bed.double","heart"])
        precondition(strip.labels[0] == IumrahNavigationCopy.buildUmrah(language))
        precondition(strip.labels[1] == AppTab.hotels.title(for:language))
        if language == .russian { precondition(strip.labels.prefix(2) == ["Собрать умру","Пакеты"]) }
        for index in expected.indices {
            router.result = ""
            router.requestedHotelsBoard = nil
            IumrahHaptics.count = 0
            if strip.providesFeedback { IumrahHaptics.selection() }
            strip.onSelect(index)
            let unchanged = index == selected.rawValue
            let actual = router.requestedHotelsBoard?.rawValue ?? router.result
            precondition(actual == (unchanged ? "" : expected[index]))
            precondition(router.currentTab == .hotels && IumrahHaptics.count == (unchanged ? 0 : 1))
            count += 1
        }
    }
}
print("PASS: 6 native roots and", count, "catalogue selections, labels, routing and haptic calls")
"""
with tempfile.TemporaryDirectory() as tmp:
    main = Path(tmp) / 'main.swift'
    main.write_text(swift)
    subprocess.run(['swift', str(main)], check=True, timeout=60)
