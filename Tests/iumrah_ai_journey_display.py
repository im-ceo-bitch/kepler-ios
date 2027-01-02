"""Exercise the real copy and date/money functions. No UIKit or SwiftUI renderer."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

root = Path(__file__).resolve().parents[1]
src = root / "Sources"
chat = src / "Intelligence/Chat"
text = (src / "AppShell/AppSettingsStore.swift").read_text()
languages = text.split('enum Language: String, CaseIterable, Identifiable {')[1].split('    var id:')[0]
locales = text.split('        var localeIdentifier: String {')[1].split('\n    }')[0]
resolver = (src/'AppShell/IumrahAdaptiveAppShell.swift').read_text().split(
    'enum IumrahNavigationCopy {')[1].split('    static func pastTrips')[0]
formatting = (chat/'IumrahAIJourneyUI.swift').read_text().split('import SwiftUI')[1].split('@MainActor')[0]
driver = """import Foundation
enum AppSettingsStore { enum Language: String, CaseIterable {
""" + languages + "    var localeIdentifier: String {" + locales + """
} }
enum IumrahNavigationCopy {""" + resolver + "}\n" + formatting + """
for language in AppSettingsStore.Language.allCases {
    let copy = IumrahAICopy(language: language)
    for code in AIJourneyQuery.origins {
        precondition(copy.journeyAirport(code) != code)
    }
    var editor = AIJourneyEditor()
    editor.origin = "TAS"
    editor.start = AIJourneyDays.date("2027-01-31")
    editor.end = AIJourneyDays.date("2027-02-09")
    editor.adults = 3
    editor.route = .makkahFirst
    editor.medinaNights = 2
    editor.budget = "4500"
    editor.amenity = .shuttle
    let request = editor.query(on: AIJourneyDays.date("2027-01-01")!)!
    let label = copy.requestTitle(request)
    precondition(label.contains(copy.planShuttle) && label.contains(copy.budget) && label.contains("TAS"))
    precondition(!copy.priceTime(Date()).isEmpty && copy.amountLabel(100) != copy.amountLabel(101))
    precondition(copy.dateLabel(request.start) != copy.dateLabel(request.end))
}
print("PASS 8 languages, 11 departure cities, local draft text, amenity, travel dates and price formatting")
"""
with TemporaryDirectory() as tmp:
    main = Path(tmp)/'main.swift'
    main.write_text(driver)
    app = Path(tmp)/'format'
    subprocess.run(['swiftc', '-D', 'IUMRAH_AI_PILOT', '-warnings-as-errors',
        chat/'IumrahAIJourney.swift', chat/'IumrahAIProtocol.swift', chat/'IumrahAICopy.swift',
        src/'Intelligence/Catalog/IumrahAIHotel.swift', main, '-o', app], check=True)
    subprocess.run([app], check=True)
