"""Read JSON captured by tests/workerd.cjs only, never a live booking."""
import subprocess, sys, tempfile
from pathlib import Path

root=Path(__file__).resolve().parents[1]
sources=root/'Sources'
models=(sources/'Models/BookingModels.swift').read_text()
time=(sources/'Core/IumrahTravelContextPolicy.swift').read_text()
def definition(name):
    start=models.index('struct '+name+':')
    return models[start:models.index('\n}',start)+2]+'\n'

code='import Foundation\n'+''.join(definition(n) for n in [
    'BookingItineraryItem','BookingGeneratorFlightSnapshot','BookingGeneratorFlightSegmentSnapshot','ClientTripSnapshot'])
code+='enum LocalTime {\n'+next(line for line in time.splitlines() if 'static let zone =' in line)+'\n'
code+=time[time.index('    static func date('):time.index('    static func day(')]+'}\n'
code+=r'''
struct Capture:Decodable {
    struct Flight:Decodable {let detail:IumrahFlightOperationalDetail;let observedAt:String;let source:String}
    struct Journey:Decodable {let trip:ClientTripSnapshot;let observedAt:String;let pilotExpiresAt:Int}
    struct Trace:Decodable {let outbound:BookingGeneratorFlightSnapshot}
    struct Booking:Decodable {let id:String;let generatorTrace:Trace}
    struct Record:Decodable {let booking:Booking;let observedAt:String;let pilotExpiresAt:Int}
    struct Agenda:Decodable {let items:[BookingItineraryItem]}
    let booking:Record
    let trip:Journey
    let agenda:Agenda
    let result:Flight
}
@main enum Verify {
    static func main() throws {
        let x=try JSONDecoder().decode(Capture.self, from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
        let id=x.booking.booking.id
        let flight=x.booking.booking.generatorTrace.outbound
        let date=IumrahFlightIntelligencePolicy.date
        let now=date(x.trip.observedAt)!
        precondition(id==x.trip.trip.bookingID && x.trip.trip.status=="in_trip" && x.result.source=="pilot_snapshot")
        precondition(x.trip.pilotExpiresAt==x.booking.pilotExpiresAt)
        let part=IumrahAITransferPolicy.Segment(id:"leg",outbound:true,number:flight.flightNumbers,
            airport:flight.destination,departure:date(flight.departureAt),arrival:date(flight.arrivalAt))
        let pickups=x.agenda.items.map { item in
            IumrahAITransferPolicy.Pickup(bookingID:item.bookingID,id:item.id,kind:item.kind,
                state:item.executionState,location:item.location,time:item.timeLocal.flatMap{LocalTime.date(item.dateLocal,$0)})
        }
        let fact=IumrahFlightDetailResult(detail:x.result.detail,reason:nil,source:x.result.source,observedAt:x.result.observedAt)
        let value=IumrahAITransferPolicy.advice(bookingID:id,segments:[part],results:["leg":fact],
            events:pickups,itineraryChecked:now,offline:false,now:now)
        precondition(value?.reason.minutes==30 && value?.reason.confirmed==false)
        print("PASS Kepler Wasm → Swift flight, trip and agenda fields → 30-minute overlap, planned pickup only")
    }
}
'''
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/'Capture.swift'
    f.write_text(code)
    subprocess.run(['swiftc','-D','IUMRAH_AI_PILOT','-parse-as-library',
        str(sources/'Core/IumrahJourneyState.swift'),str(sources/'Core/IumrahFlightIntelligencePolicy.swift'),
        str(sources/'Intelligence/Travel/IumrahAITransferPolicy.swift'),str(f),'-o',str(f.with_suffix(''))],check=True)
    subprocess.run([str(f.with_suffix('')),sys.argv[1]],check=True)
