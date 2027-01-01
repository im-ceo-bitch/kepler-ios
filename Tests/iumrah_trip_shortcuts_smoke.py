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
program += source("Core/IumrahJourneyState.swift")
chrome = source("AppShell/AppChromeStore.swift")
program += """
enum IumrahHaptics { static func selection() {} }
enum AppTab { case home, booking }
final class Router {
    var requestedTrip: IumrahTripRoute?
    var isNotificationsPresented = true
    var currentTab = AppTab.home
    var requestedTab: AppTab?
    var bookingRouteRevision = 0
""" + declaration(chrome, "func openBooking(") + declaration(chrome, "func clearTripRequest(") + """
}
let router = Router()
router.openBooking(id: "A")
precondition(router.currentTab == .booking && router.requestedTab == .booking && !router.isNotificationsPresented)
precondition(router.requestedTrip?.panel == .status)
router.openBooking(id: "A", panel: .schedule)
precondition(router.requestedTrip?.panel(for: "A") == .schedule)
precondition(router.requestedTrip?.panel(for: "B") == .status)
router.openBooking(id: "B", panel: .package)
precondition(router.requestedTrip?.panel(for: "B") == .package && router.bookingRouteRevision == 3)
router.clearTripRequest()
precondition(router.requestedTrip == nil)
let cases: [(String, Int?)] = [
    ("NEW",1), ("AVAILABILITY_CHECK",1), ("PAYMENT_PENDING",2), ("PAID",3), ("BOOKING_CONFIRMED",3),
    ("DOCUMENTS_READY",4), ("READY_TO_TRAVEL",4), ("IN_TRIP",5), ("COMPLETED",6), ("CANCELED",nil),
    ("CANCELLED",nil), ("REFUNDED",nil), ("EXPIRED",nil), ("DELETED",nil), ("UNKNOWN",nil)]
for (raw, stage) in cases {
    let status = IumrahJourneyBookingStatus(raw)
    precondition(status.timelineIndex == stage)
    precondition(status.isActive == (stage != nil && stage != 6))
    if status == .inactive {
        precondition(IumrahJourneyBookingStatus(remote: raw, operational: "PAID") == .inactive)
    }
    for language in AppSettingsStore.Language.allCases {
        for panel in IumrahTripPanel.allCases {
            var panels = [IumrahTripPanel]()
            var links = [IumrahTripShortcut]()
            let strip = IumrahHeaderPills(hasActiveBooking: status.isActive, language: language,
                selection: panel, onPanel: { panels.append($0) }, onShortcut: { links.append($0) })
            let expectedPanels: [IumrahTripPanel] = status.isActive ? [.status, .package, .schedule] : []
            let expectedLinks: [IumrahTripShortcut] = status.isActive ? [.airport, .lovedOnes] : [.find,.saved,.lovedOnes,.airport]
            precondition(strip.selection == expectedPanels.firstIndex(of: panel))
            precondition(strip.labels.count == strip.symbols.count && strip.labels.count == expectedPanels.count + expectedLinks.count)
            precondition(strip.labels.allSatisfy { !$0.isEmpty } && Set(strip.labels).count == strip.labels.count)
            if language == .russian {
                precondition(strip.labels == (status.isActive
                    ? ["Статус", "Состав поездки", "Расписание", "Табло аэропорта", "Близкие"]
                    : ["Найти бронь", "Сохранённое", "Близкие", "Табло аэропорта"]))
            }
            for i in -1...strip.labels.count { strip.onSelect(i) }
            precondition(panels == expectedPanels && links == expectedLinks)
        }
    }
}
print("PASS: 15 server statuses, 8 languages, 3 panel selections, one-shot links and booking isolation")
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
assert "case .shortcut(.airport)" in trips and "keepsTabBar: true" in trips
assert "case .status:" in trips and "bookingProgress(session)" in trips
assert "statusCardActions(session)" in trips and "PilgrimCheckoutView(bookingID: id, presentation: .bookingStatus)" in trips
assert "IumrahJourneyTimelineNode" in trips and "IumrahJourneyProgress(" not in trips
assert "bookingProgress(session)" in trips and trips.index("bookingProgress(session)") < trips.index("IumrahCompactBookingIdentity(session:")
assert "IumrahSmartItineraryView(" in adaptive and "case let .tools(id)" in trips
assert "status.timelineIndex" in trips and "progressIndex(for" not in trips
assert "requestedTrip" in trips and "chrome.clearTripRequest()" in trips
assert "IumrahFamilyCircleView()" in trips and "IumrahTripShortcut" not in adaptive
assert "if page.phase == .travel && page.tab == .care { IumrahFamilyEntryCard() }" in adaptive
assert ".pickerStyle(.segmented)" in board and "IumrahPillSelector" not in board
assert "guard IumrahClientReleasePolicy.airportBoardEnabled" in board
assert "guard IumrahClientReleasePolicy.familyEnabled" in family
assert "CLLocationManager()" not in family.split("func request()",1)[0]
print("PASS static Trips integration, access gates and deferred location setup")
