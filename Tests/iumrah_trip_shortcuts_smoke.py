#!/usr/bin/env python3
"""Run the production Trips capsule constructor without a SwiftUI runtime."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1] / "Sources"
def source(name):
    return (root / name).read_text()

def declaration(s, name):
    start = s.index(name)
    i = s.index("{", start) + 1
    depth = 1
    while depth:
        depth += (s[i] == "{") - (s[i] == "}")
        i += 1
    return s[start:i] + "\n"

settings = source("AppShell/AppSettingsStore.swift")
nav = source("AppShell/IumrahAdaptiveAppShell.swift")
fields = source("Core/Components/IumrahSignatureHeaders.swift")
program = "import Foundation\nenum AppSettingsStore {\n"
program += settings[settings.index("enum Language:"):settings.index("var isRightToLeft:")] + "}\n}\n"
program += "enum IumrahNavigationCopy {\n"
program += "".join(declaration(nav, "static func "+x+"(") for x in ("text","airport","saved")) + "}\n"
program += "enum IumrahDesign { static let pagePadding: CGFloat = 18 }\n"
program += "struct IumrahHeaderPills {\n"
program += fields.split("struct IumrahHeaderPills: View {",1)[1].split("@Environment",1)[0] + "}\n"
program += source("AppShell/IumrahTripShortcuts.swift").replace("import SwiftUI", "")
program += """
for language in AppSettingsStore.Language.allCases {
    for count in 0...8 {
        let prefix = (0..<count).map { ("Panel " + String($0), "calendar") }
        var primary: [Int] = []
        var opened: [IumrahTripShortcut] = []
        let strip = IumrahHeaderPills(tripActions: prefix, language: language,
            selection: count > 0 ? 0 : nil,
            onPrimary: { primary.append($0) }, onShortcut: { opened.append($0) })
        precondition(strip.labels.count == count + 4 && strip.labels.count == strip.symbols.count)
        precondition(strip.labels.allSatisfy { !$0.isEmpty })
        if language == .russian {
            precondition(Array(strip.labels.suffix(4)) == ["Найти бронь", "Сохранённое", "Близкие", "Табло аэропорта"])
        }
        for i in -1...strip.labels.count { strip.onSelect(i) }
        precondition(primary == Array(0..<count))
        precondition(opened == [.find, .saved, .lovedOnes, .airport])
    }
}
print("PASS Trips links retain order and destination across 8 languages and 9 panel counts")
"""
with tempfile.TemporaryDirectory() as tmp:
    swift = Path(tmp)/"main.swift"
    swift.write_text(program)
    output = Path(tmp)/"shortcuts"
    subprocess.run(["swiftc", "-swift-version", "5", swift, "-o", output], check=True)
    subprocess.run([output], check=True, timeout=10)

trips = source("Views/Tabs/BookingsHomeView.swift")
adaptive = source("AppShell/IumrahAdaptivePageView.swift")
family = source("AppShell/IumrahFamilyCircleView.swift")
board = source("AppShell/IumrahAirportBoardView.swift")
assert "initialAirport: snapshot.selected == nil ? journey.trip.originCode : nil" in trips
assert "airportBoard(for: current, keepsTabBar: true)" in adaptive
assert "IumrahFamilyCircleView()" in trips and "IumrahFamilyCircleView()" in adaptive
assert "if page.phase == .travel && page.tab == .care { IumrahFamilyEntryCard() }" in adaptive
assert ".pickerStyle(.segmented)" in board and "IumrahPillSelector" not in board
assert "guard IumrahClientReleasePolicy.airportBoardEnabled" in board
assert "guard IumrahClientReleasePolicy.familyEnabled" in family
assert "CLLocationManager()" not in family.split("func request()",1)[0]
print("PASS static Trips integration, access gates and deferred location setup")
