"""Portable Swift semantic snapshots. The Apple-only renderer is tested separately."""
from pathlib import Path
import copy
import json
import subprocess
import sys
import tempfile
root=Path(__file__).resolve().parents[1]
src=root/'Sources'
chat=src/'Intelligence/Chat'
capture=Path(sys.argv[1]) if len(sys.argv)>1 else root/'Tests/iumrah_ai_rich.ndjson'
frames=[json.loads(line) for line in capture.read_text().splitlines()]
assert [x["type"] for x in frames]==["start","search","travel","delta","done"]
trip=frames[2]['travel']
malformed=[]
def change(parts,value):
    snapshot=copy.deepcopy(trip)
    point=snapshot['rich']
    for p in parts[:-1]: point=point[p]
    point[parts[-1]]=value
    malformed.append(snapshot)
for key,value in [('v',17),('revision',25),('draftId','other'),('items',[]),('items',list(reversed(trip['rich']['items'])))]:
    change([key],value)
for key,value in [('id','other'),('legs',[]),('stays',[]),('lines',[]),('linesUnavailable',True)]:
    change(['items',0,key],value)
for key,value in [('capacity',1),('city','Madinah'),('stars',6),('room','X\nY'),('id','../x'),
                  ('photo','https://example.invalid/image.png'),('photo','/api/catalog/hotels/other/images/x'),
                  ('photo','/api/catalog/hotels/pilot-wadi/images/%2f')]:
    change(['items',0,'stays',0,key],value)
for key,value in [('stops',-1),('stops',1),('carrier','\u202Eetc'),('arr',9223372036854775807),('dep',1)]:
    change(['items',0,'legs',0,key],value)
for key,value in [('kind','supplierCost'),('kind','meals'),('cents',-1),('cents',9223372036854775807),('cents',142501)]:
    change(['items',0,'lines',0,key],value)
no_lines=copy.deepcopy(trip)
no_lines['rich']['items'][0].update(linesUnavailable=True,lines=[])
old=copy.deepcopy(trip)
del old['rich']
# Use the production language resolver in a Foundation-only executable.
text=(src / 'AppShell/AppSettingsStore.swift').read_text()
languages=text.split('enum Language: String, CaseIterable, Identifiable {')[1].split('        var id:')[0]
locales=text.split('        var localeIdentifier: String {')[1].split('\n    }')[0]
resolver=(src/'AppShell/IumrahAdaptiveAppShell.swift').read_text().split('enum IumrahNavigationCopy {')[1].split('    static func pastTrips')[0]
head='import Foundation\nenum AppSettingsStore { enum Language: String, CaseIterable {\n'+languages+'    var localeIdentifier: String {'+locales+'\n} }\nenum IumrahNavigationCopy {'+resolver+'}\n'
for name,sep in [('IumrahAIJourneyUI','@MainActor'),('IumrahAITripDeck','struct AITripPanel:')]:
    head+=(chat/(name+'.swift')).read_text().split('import SwiftUI')[1].split(sep)[0]
test=r"""
func decode(_ name: String) throws -> AIJourneyResult {
    try JSONDecoder().decode(AIJourneyResult.self, from: Data(contentsOf: URL(fileURLWithPath: name)))
}
let result = try decode("trip")
let data = try Data(contentsOf: URL(fileURLWithPath: "bad"))
let bad = try JSONDecoder().decode([AIJourneyResult].self, from: data)
for entry in bad { precondition(entry.rich == nil && entry.offers == result.offers) }
let fallback = try decode("old")
let totalOnly = try decode("no_lines")
precondition(fallback.rich == nil && totalOnly.rich?.items.first?.lines.isEmpty == true)
let rows = AITripOption.list(result)
precondition(rows.count == 2 && rows.map { $0.offer.totalCents } == [489000,502500])
precondition(rows.map { $0.offer.perPersonCents } == [163000,167500])
for option in rows {
    let ordered = option.orderedStays
    let first = option.dates(ordered[0]), second = option.dates(ordered[1])
    precondition(first.0 == option.offer.start && second.1 == option.offer.end && first.1 == second.0)
    precondition(AIJourneyDays.nights(first.0,first.1)==7 && AIJourneyDays.nights(second.0,second.1)==2)
    precondition(option.data.flightSeconds == 36900)
    precondition(option.data.lines.reduce(0) { $0 + $1.cents } == option.offer.totalCents)
}
for sort in AITripOption.Sort.allCases {
    precondition(AITripOption.list(result,sort:sort).map { $0.id } == rows.map { $0.id })
}
let manual=AIJourneyEditor(result.fields).query(on:AIJourneyDays.date("2026-12-01")!)!
let input=try JSONEncoder().encode(AIJourneyInput(context:nil, query:manual))
let json=String(decoding:input,as:UTF8.self)
precondition(json.contains("\"render\":1") && !json.contains("Cents") && !json.contains("receipt"))
func accepts(_ journey: AIJourneyResult, prior: String) -> Bool {
    let id = UUID().uuidString.lowercased()
    var cursor = AIStreamCursor(id, expectedQuery:manual, priorContext:prior)
    do {
        for (i,type) in ["start","search","travel","delta","done"].enumerated() {
            try cursor.consume(AIWireEvent(v:1, runId:id, seq:i+1, type:type, text:type=="delta" ? "OK" : nil,
                code:nil, hotels:nil, travel:type=="travel" ? journey : nil))
        }
        return cursor.ended
    } catch {return false}
}
let prior = result.context.replacingOccurrences(of:result.fields!.draftId, with:UUID().uuidString.lowercased())
let fork = try decode("fork")
precondition(accepts(fork,prior:prior) && !accepts(fork,prior:result.context) && !accepts(result,prior:prior))
let now = Date(timeIntervalSince1970:Double(result.cutoff!))
precondition(result.expired(at:now) && !result.expired(at:now.addingTimeInterval(-1)))
for language in AppSettingsStore.Language.allCases {
    let copy = IumrahAICopy(language:language)
    for row in rows {
        let shared = copy.tripSummary(row,result)
        precondition(shared.contains(copy.testData) && shared.contains(copy.tripNotBooked))
        precondition(shared.contains(copy.amountLabel(row.offer.totalCents)) && shared.contains(row.offer.makkahHotel))
        precondition(!shared.contains(row.id) && !shared.contains("draftId") && !shared.contains(result.rich!.draftId))
        precondition(!copy.flightLength(row.data.flightSeconds).isEmpty)
        for part in row.data.lines { precondition(!copy.tripPriceLabel(part.kind).isEmpty) }
        for leg in row.data.legs { precondition(!copy.tripDate(leg.dep,airport:"TAS",clock:true).isEmpty) }
    }
}
print("PASS rich Worker → Swift, \(bad.count) safe fallbacks, schema compatibility, receipt-free sharing x 8 languages")
print("PASS 2 options / 3 sorts, dated stays, journey time, line items, whole-group and per-person totals, contextual fork")
"""
with tempfile.TemporaryDirectory() as folder:
    t=Path(folder)
    for name,obj in dict(trip=trip,bad=malformed,no_lines=no_lines,old=old,fork=dict(trip,forkedFromRevision=1)).items():
        (t/name).write_text(json.dumps(obj,ensure_ascii=False))
    (t/'main.swift').write_text(head+test)
    subprocess.run(['swiftc','-swift-version','5','-warnings-as-errors','-D','IUMRAH_AI_PILOT',
                    chat/'IumrahAIJourney.swift',chat/'IumrahAIProtocol.swift',chat/'IumrahAICopy.swift',
                    src/'Intelligence/Catalog/IumrahAIHotel.swift',t/'main.swift','-o',t/'probe'],check=True)
    subprocess.run([t/'probe'],cwd=t,check=True)
