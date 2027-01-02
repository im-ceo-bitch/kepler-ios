"""Exercise the production repeat builder with synthetic boundary services."""
from pathlib import Path
import subprocess, tempfile, shutil, re

src = Path(__file__).resolve().parents[1]/'Sources'

def read(path):
    return (src/path).read_text()

def part(s,a,b):
    return s[s.index(a):s.index(b,s.index(a))]

def decl(s,a):
    start = s.index(a)
    pos = s.index('{',start) + 1
    level = 1
    while level:
        level += (s[pos]=='{') - (s[pos]=='}')
        pos += 1
    return s[start:pos]

if not shutil.which('swiftc'):
    print('Swift compiler required to run repeat builder test.')
    raise SystemExit

smart = read('Views/SmartConfigurator/SmartConfiguratorStore.swift')
local = read('Models/LocalJourneySelection.swift')
hotels = read('Models/NuiteeHotelModels.swift')
cfg = read('AppShell/AppSettingsStore.swift')
app = read('AppShell/IumrahAdaptiveAppShell.swift')
production = [
    'import Foundation',
    'enum AppSettingsStore {'+part(cfg,'enum Language:', 'var isRightToLeft:')+'}}',
    'enum IumrahNavigationCopy {' + decl(app,'static func text(') + '}',
    part(read('Services/CuratedFlightRecommendationService.swift'),'private func cleanCuratedID','private struct CuratedPublishedFlightResolveRequest'),
    part(smart,'struct SmartConfiguratorPreferences:', 'private struct SmartPlanRequest'),
    part(local, 'struct LocalJourneyFlight:', 'struct LocalJourneyPriceLine:'),
    part(hotels,'struct NuiteeHotel:', 'struct NuiteeHotelListEnvelope:'),
    part(hotels,'struct NuiteeCancellationDeadline:', 'struct NuiteeSelectedStay:'),
    local[local.index('struct HotelMealChoices:'):],
    '@MainActor struct SmartConfiguratorStore {',
    decl(smart, 'private enum Failure:'),
    decl(smart, 'static func validReview('),
    decl(smart, 'func selectRooms('),
    '}',
]
swift = r'''
struct FlightSearchFilters: Codable, Hashable { static let `default` = Self() }
enum L10n { static func text(_ key:String, _ language:AppSettingsStore.Language) -> String { key } }
enum APIError: Error { case server(Int,String), status(Int) }
struct FlightOffer {
    let origin,destination:String
    let departureAt,arrivalAt:Date
    let id="new", airline="Air", flightNumber="HY123", durationMinutes=240, stops=0
    var airlineCode: String? = "HY"
    var isVerifiedForBooking = true
}
struct FlightDiscoveryOffer: Codable, Hashable {
    let origin,destination,departureAt,id,airlineCode,flightNumber,airlineName:String
    let isRoundTrip:Bool, transfers:Int, price:Double,durationMinutes:Int
}
@MainActor struct AviasalesFlightDiscoveryService {
    static var calls = 0
    func offers(origin:String,destination:String,departure:String,forceRefresh:Bool) async throws -> (offers:[FlightDiscoveryOffer],currency:String) {
        precondition(forceRefresh)
        Self.calls += 1
        return ([], "USD")
    }
}
@MainActor struct CuratedFlightRecommendationService {
    static let shared = Self()
    static var shift = false
    static var calls = 0
    func load(trip: TripDraft,from:Date,days:Int,force:Bool) async throws -> [CuratedFlightRecommendation] {
        precondition(force)
        Self.calls += 1
        func leg(_ a:String,_ b:String,_ d:Date) -> CuratedFlightRecommendation.Leg {
            let day=IumrahDiscoveryPolicy.dayKey(d,timeZone:.current)
            return .init(airline:"Air",flightNumber:"HY123",airlineCode:"HY",origin:a,destination:b,
                         departureAt:day+"T09:00:00Z",arrivalAt:day+"T13:00:00Z",durationMinutes:240,stops:0,cabinClass:"economy")
        }
        let out=leg(trip.originCode, trip.outboundDestinationCode,trip.departureDate)
        let back=leg(trip.returnOriginCode, trip.originCode,trip.returnDate)
        return [.init(id:"new",outboundDate:String(out.departureAt.prefix(10)),inboundDate:String(back.departureAt.prefix(10)),
            cabinClass:"economy",airlineCodes:[],airlineNames:[],flightNumbers:[],observedAt:"",outbound:out,inbound:back,
            nonstop:true,recommendationLabel:"",offerType:nil,journeyRole:"complete")]
    }
    func resolvePublishedSelection(trip:TripDraft,selection:CuratedPublishedFlightSelection) async throws -> (outbound:FlightOffer,inbound:FlightOffer) {
        precondition(selection.completeID=="new")
        func offer(_ a:String,_ b:String,_ d:Date) -> FlightOffer {
            let day=IumrahDiscoveryPolicy.dayKey(d,timeZone:.current)
            let stamp=IumrahDiscoveryPolicy.timestamp(day+"T09:00:00Z")!
            return .init(origin:a,destination:b,departureAt:stamp,arrivalAt:stamp.addingTimeInterval(14400))
        }
        return (offer(trip.originCode,trip.outboundDestinationCode,trip.departureDate),
                offer(trip.returnOriginCode,trip.originCode,FamilyRepeatDraft.add(Self.shift ? 1 : 0,to:trip.returnDate)))
    }
}
struct NuiteeHotelListEnvelope { var rateError:String?=nil; let ok:Bool; let hotels:[NuiteeHotel] }
@MainActor struct NuiteeHotelService {
    static var unavailable=false, wrongAge=false
    static var limited=false
    static func isRateLimited(_ error:Error) -> Bool {
        if case APIError.server(429,_) = error { return true }; return false
    }
    static func dateText(_ d:Date) -> String { IumrahDiscoveryPolicy.dayKey(d,timeZone:.current) }
    func hotels(city:String,checkin:Date,checkout:Date,adults:Int,catalogOnly:Bool,forceRefresh:Bool) async throws -> NuiteeHotelListEnvelope {
        precondition(catalogOnly && forceRefresh)
        return .init(ok:true,hotels:["replacement","preferred"].map { id in
            NuiteeHotel(id:id,name:id,city:city,address:nil,stars:id=="preferred" ? 5:3,rating:nil,reviewCount:nil,
                coverImageURL:nil,previewImages:nil,latitude:nil,longitude:nil,minimumRate:nil)
        })
    }
    struct PriceRow { let id:String; let minimumRate:NuiteeHotelMinimumRate?; let rateStatus:String? }
    func pricePage(city:String,checkin:Date,checkout:Date,adults:Int,hotelIDs:[String],childrenAges:[Int]) async throws -> (hotels:[PriceRow],rateError:String?) { ([],Self.limited ? "NUITEE_RATE_LIMIT" : nil) }
    func rates(hotelID:String,checkin:Date,checkout:Date,adults:Int,childrenAges:[Int],smartTimeout:Bool,forceRefresh:Bool) async throws -> NuiteeRatesEnvelope {
        precondition(forceRefresh && !Self.limited)
        let rate=NuiteeRoomRate(offerId:"new-"+hotelID,roomId:"new-room",roomName:"Double",mealPlan:"Room only",price:200,currency:"USD",
            refundable:false,cancellationTag:"",cancellationDescription:"",cancellationDeadlines:[],chargeOnArrival:[])
        return .init(ok:true,sandbox:false,checkin:Self.dateText(checkin),checkout:Self.dateText(checkout),adults:adults,
            rates:Self.unavailable && hotelID=="preferred" ? [] : [rate],cached:false,hotelId:hotelID,children:Self.wrongAge ? [99]:childrenAges)
    }
}
struct Quote {
    struct Summary {func reconciles(with value:Decimal)->Bool {value>0}}
    var tripSummary:Summary? = Summary()
    let totalPackagePrice:Decimal
    var bookingAllowed:Bool?
}
@MainActor final class JourneyStore {
    static var count = 0, allow=true
    var trip=TripDraft(), usesLocalJourney=false, tripSummaryChildAges=[Int]()
    var packageFlightPath:PackageFlightPath = .publishedDirect
    var selectedPublishedCompleteID,selectedPublishedOutboundID,selectedPublishedReturnID:String?
    var selectedOutbound,selectedInbound:FlightOffer?
    var localJourneyFlights=[LocalJourneyFlight]()
    var localJourneyRooms=[String:LocalJourneyRoom]()
    var selectedTransferVehicle:TransferVehicleKind?
    var transferSelectionConfirmed=false
    var quote:Quote?
    var hasFinalGeneratorQuote:Bool {quote != nil}
    var localRoomsComplete:Bool {!localJourneyRooms.isEmpty}
    var train=false
    func chooseOutboundFlight(_ flight:FlightOffer){ selectedOutbound=flight }
    func chooseInboundFlight(_ flight:FlightOffer){ selectedInbound=flight }
    func chooseTransferVehicle(_ vehicle:TransferVehicleKind){selectedTransferVehicle=vehicle}
    func setHaramainTrainSelected(_ selected:Bool){train=selected}
    func setHaramainFareClass(_ selected:HaramainFareClass){}
    func confirmTransferSelection(){transferSelectionConfirmed=true}
    func stageAviasalesOffer(_ offer:FlightDiscoveryOffer,kind:StagedUmrahFlightKind){}
    func makeAviasalesFlightPair()->(outbound:FlightOffer,inbound:FlightOffer?)? {nil}
    func stageUmrahFlight(_ flight:StagedUmrahFlight){}
    func buildConfiguratorQuote(forceRefresh:Bool) async {
        precondition(forceRefresh && quote == nil && usesLocalJourney)
        Self.count += 1
        quote=Quote(totalPackagePrice:Self.count == 1 ? 980 : 1200,bookingAllowed:Self.allow)
    }
}
@main enum Tests {
    @MainActor static func main() async throws {
        let tpl=FamilyPackageTemplate(route:["TAS","MED","JED"],nights:7,
            hotels:[.init(city:"makkah",name:"Preferred")],transfers:["haramain","vip"],extras:["meals"])
        var draft=FamilyRepeatDraft(template:tpl)
        var progress=[FamilyRepeatStage]()
        let first=try await FamilyRepeatBuilder.build(draft,from:tpl,excluding:[:]) {progress.append($0)}
        precondition(first.trip.adults==1 && first.tripSummaryChildAges.isEmpty)
        precondition(first.localJourneyRooms["makkah:0"]?.hotel.id=="preferred")
        precondition(first.localJourneyRooms["makkah:0"]?.meals?.lunch==true)
        precondition(first.train && first.selectedTransferVehicle == .yukon)
        precondition(progress == [.flights,.hotel("madinah"),.hotel("makkah"),.quote])
        let oldDay=draft.departure
        draft.setDeparture(FamilyRepeatDraft.add(3,to:oldDay))
        draft.ages=[7]; draft.meals=false
        NuiteeHotelService.unavailable=true
        let second=try await FamilyRepeatBuilder.build(draft,from:tpl,excluding:[:]) {_ in}
        precondition(second !== first && first.trip.departureDate==oldDay && second.trip.departureDate != oldDay)
        precondition(second.localJourneyRooms["makkah:0"]?.hotel.id=="replacement")
        precondition(second.localJourneyRooms["makkah:0"]?.childrenAges==[7])
        precondition(second.quote?.totalPackagePrice==1200 && first.quote?.totalPackagePrice==980)
        NuiteeHotelService.wrongAge=true
        do { _=try await FamilyRepeatBuilder.build(draft,from:tpl,excluding:[:]) {_ in}; fatalError() }
        catch FamilyRepeatFailure.hotel(_) {}
        NuiteeHotelService.wrongAge=false
        NuiteeHotelService.limited=true
        do { _=try await FamilyRepeatBuilder.build(draft,from:tpl,excluding:[:]) {_ in}; fatalError() }
        catch FamilyRepeatFailure.network {}
        NuiteeHotelService.limited=false
        print("PASS limit in successful page stops rate requests and preserves the original journey")
        CuratedFlightRecommendationService.shift=true
        do { _=try await FamilyRepeatBuilder.build(draft,from:tpl,excluding:[:]) {_ in}; fatalError() }
        catch FamilyRepeatFailure.noFlights(_) {}
        precondition(AviasalesFlightDiscoveryService.calls == 0 && JourneyStore.count==2)
        CuratedFlightRecommendationService.shift=false
        JourneyStore.allow=false
        do { _=try await FamilyRepeatBuilder.build(draft,from:tpl,excluding:[:]) {_ in}; fatalError() }
        catch FamilyRepeatFailure.pricing {}
        precondition(JourneyStore.count == 3)
        for language in AppSettingsStore.Language.allCases {
            let copy=FamilyRepeatCopy(language:language)
            CHECK_TRANSLATIONS
        }
        print("PASS isolated repeat builder with synthetic providers, fresh prices, room replacement, changed dates, child ages, blocked checkout, eight locales")
    }
}
'''
names=re.findall(r'var (\w+): String \{',read('Views/Package/FamilyRepeatCopy.swift'))
swift=swift.replace("CHECK_TRANSLATIONS",'\n'.join('precondition(!copy.'+n+'.isEmpty)' for n in names))
files=['Models/TripModels.swift','Models/AirportModels.swift','Models/TransferModels.swift','Core/TripStayPlanner.swift',
       'Models/CuratedFlightRecommendationModels.swift','FlightEngine/FlightReferenceCatalog.swift','Core/FamilyPackageTemplate.swift',
       'Core/IumrahDiscoveryPolicy.swift','Models/ConfiguratorRepricingPolicy.swift','Views/Package/FamilyRepeatPolicy.swift',
       'Views/Package/FamilyRepeatBuilder.swift','Views/Package/FamilyRepeatCopy.swift']
with tempfile.TemporaryDirectory() as tmp:
    test=Path(tmp)/'Harness.swift'
    test.write_text('\n'.join(production)+swift)
    program=Path(tmp)/'harness'
    subprocess.run(['swiftc','-swift-version','6','-warnings-as-errors','-whole-module-optimization','-Onone',
                    *[src/f for f in files],test,'-o',program],check=True)
    subprocess.run([program],check=True)
