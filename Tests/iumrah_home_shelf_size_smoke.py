#!/usr/bin/env python3
"""Run the real shelf dimensions, inventory and service copy without an iOS renderer."""
from pathlib import Path
import re
import platform
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
home = root / 'Sources/Views/Home'
cards = (home / 'HomeStorefrontCarousel.swift').read_text()
flights = (home / 'IumrahPublishedFlightCarousel.swift').read_text()
personal = (home / 'HomePersonalizationSections.swift').read_text()
sections = (home / 'HomeJourneySections.swift').read_text()
brand = (home / 'IumrahBrandExperience.swift').read_text()
services = (home / 'IumrahServicesView.swift').read_text()

# Test actual measurements with scaled values supplied by the harness. Apple
# controls rendering, text wrapping and the device's Dynamic Type point sizes.
geometry = cards[cards.index('enum IumrahHomeCardGeometry'):cards.index('struct IumrahHomeEditorialCard')]
radius = (root / 'Sources/Core/IumrahFoundation.swift').read_text().split('enum Radius {', 1)[1].split('    }', 1)[0]
flight_size = flights[flights.index('    var height: CGFloat {'):flights.index('/// Staff-published')]
order = sections[sections.index('let orderedServices:'):sections.index('    var body:')]
inventory = services[services.index('enum IumrahServiceKind:'):services.index('private struct IumrahServicesPhoto:')]
program = '''
import Foundation
enum AppSettingsStore { enum Language: CaseIterable { case russian, english, uzbek, uzbekCyrillic, turkish, arabic, indonesian, malay } }
enum IumrahFoundation { enum Radius {
''' + radius + '\n} }\n' + geometry + inventory + order + '''
struct TypeSize { let isAccessibilitySize: Bool }
struct FlightSize {
    let scaledHeight: CGFloat
    let typeSize: TypeSize
''' + flight_size + '''
typealias Geometry = IumrahHomeCardGeometry
precondition(Geometry.radius == 36)
precondition(orderedServices.map { $0.id } == ["visa", "flights", "hotels", "transfer", "haramain", "guide", "ziyarat", "digital"])
for kind in orderedServices {
    for language in AppSettingsStore.Language.allCases {
        let value = IumrahServicesCopy.content(kind, language: language)
        precondition(!value.name.isEmpty && !value.short.isEmpty && !value.category.isEmpty)
    }
}
for scale: CGFloat in [0.82, 1.0, 1.35, 1.65, 2.25, 3.15] {
    let large = scale > 1.5
    let flight = FlightSize(scaledHeight: 268 * scale, typeSize: .init(isAccessibilitySize: large))
    for viewport: CGFloat in [284, 339, 357, 394, 768, 1024] {
        let normal = Geometry.width(viewport, accessibility: large)
        let small = Geometry.width(viewport, accessibility: large, compact: true)
        precondition(normal > small && small > 0 && normal <= viewport)
        precondition(flight.width(for: viewport) <= viewport && flight.height >= 260)
    }
    let standard = Geometry.panelHeight(scaled: scale * 180, compact: false, destination: false)
    let recent = Geometry.panelHeight(scaled: scale * 180, compact: true, destination: false)
    let city = Geometry.panelHeight(scaled: scale * 180, compact: false, destination: true)
    precondition(abs(recent - standard * 0.7) < 0.001 && recent < city && city < standard)
}
print("PASS geometry at six viewport widths and six simulated text scales, 8 ordered services")
'''
with tempfile.TemporaryDirectory() as temp:
    swift = Path(temp) / 'main.swift'
    swift.write_text(program)
    binary = Path(temp) / 'shelves'
    subprocess.run(['swiftc', '-swift-version', '5', swift, '-o', binary], check=True)
    subprocess.run([binary], check=True)

destinations = personal.split('struct HomeDestinationsSection:', 1)[1].split('\n}', 1)[0]
assert re.findall(r'city\("([^"]+)"', destinations) == ['makkah', 'madinah', 'jeddah']
assert 'onFlight(trip)' in destinations and 'chrome.findHotels(' in destinations
assert 'SmartConfiguratorHomeCard(' in sections and 'UmrahFlowRootView(' in sections
assert 'UmrahLanguagesSheet(' in sections and '.fullScreenCover(item: $guideLanguage)' in sections
assert '.frame(height: height, alignment: .topLeading)' in cards
assert '.frame(height: shelf.height)' in flights and 'shelfHeight: horizontal ? shelf.height : nil' in flights
assets = set(re.findall(r'image:\s*"([a-zA-Z0-9]+)"', destinations + brand))
assets.update(re.findall(r'return "([a-zA-Z0-9]+)"', inventory.split('var icon:')[0]))
for name in assets:
    assert (root / 'Resources/Assets.xcassets' / (name + '.imageset') / 'Contents.json').is_file(), name
print("PASS city and product actions, fixed-height binding and local image resources (source checks)")

footer = (home / 'IumrahHomeBrandFooter.swift').read_text()
assert '.task(id: isActive)' in footer and 'activeTab && scenePhase == .active' in footer
directory = footer[footer.index('@MainActor'):footer.index('/// Public profiles are loaded')]
program = '''
import Foundation
import Observation
struct IumrahPublicProfile {
    let id: Int
    var active = true, publicVisible = true, isOwner = false, roleKind = "guide"
}
struct ChatService {
    func loadTeamProfiles() async throws -> [IumrahPublicProfile] { fatalError("production service reached") }
}
''' + directory + '''
@main struct DirectoryTest {
    enum Offline: Error { case disconnected }
    @MainActor static func main() async {
        var requests = 0
        var gate: CheckedContinuation<Void, Never>?
        let directory = IumrahHomeTeamDirectory {
            requests += 1
            if requests == 1 { throw Offline.disconnected }
            if requests == 2 { await withCheckedContinuation { gate = $0 } }
            if requests == 3 { throw Offline.disconnected }
            if requests == 4 { return [] }
            return [.init(id: 1, active: false), .init(id: 2, publicVisible: false),
                    .init(id: 3, isOwner: true), .init(id: 4, roleKind: "guide"),
                    .init(id: 5, roleKind: "manager"), .init(id: 6, roleKind: "GUIDE"),
                    .init(id: 7), .init(id: 8)]
        }
        await directory.refreshIfLoaded()
        precondition(requests == 0)
        await directory.load()
        precondition(directory.phase == .failed && requests == 1)
        var entered = 0
        let tasks = (0..<20).map { _ in Task { @MainActor in
            entered += 1
            await directory.refreshIfLoaded()
        }}
        while entered != tasks.count || gate == nil { await Task.yield() }
        gate?.resume()
        for t in tasks { await t.value }
        precondition(directory.phase == .ready && requests == 2)
        precondition(directory.members.map { $0.id } == [4, 6, 7])
        for _ in 0..<20 { await directory.load() }
        precondition(requests == 2)
        await directory.refreshIfLoaded()
        precondition(requests == 3 && directory.members.map { $0.id } == [4, 6, 7])
        await directory.refreshIfLoaded()
        precondition(requests == 4 && directory.phase == .ready && directory.members.isEmpty)
        print("PASS team directory lazy loading, recovery, 20 coalesced pulls, 20 tab returns and public scope")
    }
}
'''
with tempfile.TemporaryDirectory() as temp:
    swift = Path(temp) / 'TeamTests.swift'
    swift.write_text(program)
    binary = Path(temp) / 'directory'
    flags = {'Linux': ['-static-stdlib'], 'Darwin': ['-target', platform.machine() + '-apple-macosx14.0']}
    subprocess.run(['swiftc', '-swift-version', '5', *flags.get(platform.system(), []),
                    '-parse-as-library', swift, '-o', binary], check=True)
    subprocess.run([binary], check=True, timeout=10)
