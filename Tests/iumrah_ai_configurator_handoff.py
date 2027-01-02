"""Compile both real projection paths, the envelope and admission checks offline.
The fixture deliberately puts private fields on host types. This does not drive UIKit.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

src = Path(__file__).resolve().parents[1] / "Sources"
ai = src / "iumrah AI"
smart = src / "Views/SmartConfigurator"
def extract(file, first, stop):
    text = file.read_text()
    start = text.index(first)
    return text[start:text.index(stop, start)]

flow = (smart / "SmartConfiguratorFlow.swift").read_text()
review = (src / "Views/Package/FinalPackageView.swift").read_text()
root = (src / "Views/RootView.swift").read_text()
chrome = (src / "AppShell/AppChromeStore.swift").read_text()
action = (ai / "Configurator/IumrahAIConfiguratorAction.swift").read_text()
assert "review.environment(\\.smartDiscussionEnabled, !firstLaunch)" in flow
assert "if smartDiscussionEnabled && pendingBookingSession == nil" in review
assert "if !firstLaunch" in flow and "SmartDiscussion.preferences" in flow
assert "runID > startedRunID" in flow
assert "onDismiss: transferIfApproved" in action and "guard let draft = approved" in action
assert "selected.message(copy) == draft.text" in action and "preview?.id == draft.id" in action
assert "openAIPilotSection05(care: true)" in chrome and "observerCommands == nil" in chrome
assert root.count("chrome.resetConfiguratorHandoff()") == 3
assert root.index("chrome.takeSmartPackagesReturn()") < root.index("if tab == .hotels { chrome.selectPackages() }")
for file in (ai / "Configurator").glob("*.swift"):
    text = file.read_text()
    assert text.startswith("#if IUMRAH_AI_PILOT")
    for forbidden in ["URLSession","callAsFunction","send(","createBooking","UserDefaults",
                      "UIPasteboard","SmartConfiguratorStore","SmartConfiguratorPreferences","JourneyStore"]:
        assert forbidden not in text, forbidden

models = src / "Models/TripModels.swift"
production = [
    "import Foundation",
    "enum AppSettingsStore {" + extract(src / "AppShell/AppSettingsStore.swift", "enum Language:", "var isRightToLeft:") + "}}",
    extract(src / "AppShell/IumrahAdaptiveAppShell.swift", "enum IumrahNavigationCopy {", "    static func pastTrips") + "}",
    extract(models, "enum PackageTier:", "enum HotelMealCity:"),
    extract(ai / "Chat/IumrahAIJourney.swift", "enum AIJourneyDays", "enum AIJourneyAmenity"),
    "extension IumrahAICopy {" + extract(ai / "Chat/IumrahAIJourneyUI.swift", "    func journeyRoute", "    func dateLabel") + "}",
    extract(ai / "Companion/CompanionPolicy07.swift", "enum CompanionPrivacy08", "enum CompanionPolicy07"),
    extract(smart / "SmartConfiguratorStore.swift", "struct SmartConfiguratorPreferences:", "    func draft(") + "}",
    "@MainActor " + (smart / "SmartDiscussion.swift").read_text().split("@MainActor", 1)[1].split("#endif")[0],
    """enum AppTab { case home, care, booking, hotels }
    enum IumrahHaptics { static func selection() {} }
    final class Chrome {
        var pilgrimRoutes: Int?, observerCommands: Int?, requestedChatBookingID: String?
        var requestedContextBookingID: String?, requestedTrip: String?, requestedTab: AppTab?
        var requestedHotelsBoard: Int?, requestedPackageID: String?
        var chatRouteRevision = 0, bookingRouteRevision = 0, isNotificationsPresented = false
        var currentTab = AppTab.hotels
    """ + extract(src / "AppShell/AppChromeStore.swift", "var pendingAIConfiguratorDraft:", "    #endif") + "}",
]
fixture = r"""
enum L10n { static func text(_ key:String, _ language:AppSettingsStore.Language) -> String { key } }
struct Airport: Codable, Hashable { let city:String }
enum JourneyScope: Codable { case makkahOnly, makkahAndMadinah }
enum SaudiArrivalAirport: Codable { case jeddah, madinah }
struct FlightOffer {
    var origin:String, destination:String, stops = 0, flightNumber:String, quoteId = "private-quote"
}
struct Hotel { let roundedStars:Int; let name = "private-name"; let offer = "private-offer" }
struct Room {
    let city:String, hotel:Hotel, checkin:Date, checkout:Date
    let childrenAges = [4, 10]
}
struct TripStayWindow {
    var checkIn:Date, checkOut:Date
    var nights:Int { Calendar.current.dateComponents([.day],from:checkIn,to:checkOut).day! }
}
struct Trip {
    var originCode = "TAS", returnOriginCode = "JED", scope:JourneyScope = .makkahAndMadinah
    var arrivalAirport:SaudiArrivalAirport = .madinah
    var adults = 2, children = 1, infants = 1, rooms = 1
    var departureDate = SmartConfiguratorPreferences.date("2095-02-04")!
    var returnDate = SmartConfiguratorPreferences.date("2095-02-14")!
}
struct SmartConfiguratorStore { static func validReview(_ source:JourneyStore) -> Bool { source.valid } }
final class JourneyStore {
    var trip = Trip(), valid = true, haramainTrainSelected = true
    var selectedOutbound:FlightOffer? = .init(origin:"TAS",destination:"MED",flightNumber:"HY 331")
    var selectedInbound:FlightOffer? = .init(origin:"JED",destination:"TAS",flightNumber:"accessToken=private")
    var selectedTransferVehicle: TransferVehicleKind? = .carnival
    var localJourneyRooms = [
        "m":Room(city:"makkah",hotel:Hotel(roundedStars:5),checkin:SmartConfiguratorPreferences.date("2095-02-08")!,checkout:Trip().returnDate),
        "d":Room(city:"madinah",hotel:Hotel(roundedStars:4),checkin:Trip().departureDate,checkout:SmartConfiguratorPreferences.date("2095-02-08")!)
    ]
    var tripSummaryRevision:UInt64 = 11
    var quoteProof = "private-proof", bookingID = "private-id", total = 1455
}
@main struct Check {
    @MainActor static func main() {
        let now = SmartConfiguratorPreferences.date("2095-01-03")!
        var p = SmartConfiguratorPreferences()
        p.month = SmartConfiguratorPreferences.date("2095-02-01")!
        p.airport = Airport(city:"private-city")
        p.childAges = [0, 8]
        let original = p
        let selected = JourneyStore()
        let option = SmartDiscussion.package(selected)!
        let host = Chrome()
        let review = IumrahAIConfiguratorDraft(selection:option, copy:.init(language:.russian), scope:"one")!
        host.observerCommands = 1
        host.openConfiguratorDraft(review, scope:"one")
        precondition(host.pendingAIConfiguratorDraft == nil)
        host.observerCommands = nil
        host.openConfiguratorDraft(review, scope:"two")
        precondition(host.pendingAIConfiguratorDraft == nil)
        host.requestedChatBookingID = "staff"
        host.openConfiguratorDraft(review, scope:"one")
        precondition(host.pendingAIConfiguratorDraft == nil && host.requestedChatBookingID == "staff")
        host.requestedChatBookingID = nil
        host.openConfiguratorDraft(review, scope:"one")
        precondition(host.pendingAIConfiguratorDraft?.id == review.id && host.currentTab == .care)
        precondition(host.takeSmartPackagesReturn() && !host.takeSmartPackagesReturn())
        host.currentTab = .hotels
        host.openConfiguratorDraft(review, scope:"one")
        host.resetConfiguratorHandoff()
        precondition(host.pendingAIConfiguratorDraft == nil && !host.takeSmartPackagesReturn())
        var prepared = SmartDiscussion.preferences(p, version:8, now:now)!
        var count = 0
        for language in AppSettingsStore.Language.allCases {
            let copy = IumrahAICopy(language:language)
            for source in [prepared, option] {
                let draft = IumrahAIConfiguratorDraft(selection:source, copy:copy, scope:"one", now:now)!
                precondition(draft.version == source.version && draft.schemaVersion == 1)
                precondition(draft.isCurrent(scope:"one",now:now.addingTimeInterval(599)))
                precondition(!draft.isCurrent(scope:"one",now:now.addingTimeInterval(600)))
                precondition(!draft.isCurrent(scope:"one",now:now.addingTimeInterval(-1)))
                precondition(!draft.isCurrent(scope:"two",now:now))
                precondition(!draft.text.contains("private") && !draft.text.contains("1455"))
                precondition(CompanionIntent07.detect(draft.text) == nil, language.rawValue)
                precondition(draft.text.contains("TAS") && draft.text.contains(copy.adults + " 2"))
                precondition(draft.text.contains(copy.children + " 1") && draft.text.contains(copy.infants + " 1"))
                if source == option {
                    precondition(draft.text.contains("2095-02-04") && draft.text.contains("HY 331"))
                    precondition(draft.text.contains("Kia Carnival") && draft.text.contains("Haramain"))
                    precondition(draft.text.contains("4 ★") && draft.text.contains("5 ★"))
                } else {
                    precondition(draft.text.contains("2095-02") && !draft.text.contains("2095-02-"))
                }
                var edited = draft.text
                edited += "\nChange dates"
                precondition(edited != draft.text && source.message(copy) == draft.text)
                count += 1
            }
        }
        precondition(count == 16 && original == p)
        selected.tripSummaryRevision += 1
        precondition(SmartDiscussion.package(selected) != option)
        selected.selectedOutbound!.origin = "TAS\npassport"
        precondition(SmartDiscussion.package(selected)?.message(.init(language:.russian)) == nil)
        selected.valid = false
        precondition(SmartDiscussion.package(selected) == nil)
        p.duration = 5
        precondition(SmartDiscussion.preferences(p, version:8, now:now) == nil)
        p = original
        p.childAges = [1,10]
        precondition(SmartDiscussion.preferences(p, version:8, now:now) == prepared)
        p.origin = "TAS\nprivate"
        prepared = SmartDiscussion.preferences(p, version:9, now:now)!
        precondition(prepared.message(.init(language:.english)) == nil)
        print("PASS Smart reviewed copies: 8 languages × 2 sources, privacy and local intent checks, revision, scope, expiry, immutability")
    }
}
"""
with TemporaryDirectory() as work:
    tmp = Path(work)
    (tmp / "Checks.swift").write_text("\n".join(production) + fixture)
    swift = [tmp / "Checks.swift", ai / "Configurator/IumrahAIConfiguratorDraft.swift",
             src / "Models/TransferModels.swift", ai / "Chat/IumrahAICopy.swift", ai / "Companion/Knowledge07Topic.swift"]
    subprocess.run(["swiftc","-swift-version","5","-D","IUMRAH_AI_PILOT",*swift,"-o",tmp/"test"],check=True)
    subprocess.run([tmp/"test"],check=True)
