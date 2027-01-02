#!/usr/bin/env python3
"""Compile the production DTOs and replay a disposable Workerd response at its observation time."""
import json, sys, tempfile, subprocess
from pathlib import Path
import iumrah_ai_trip05 as trip
src = trip.SOURCE
chat = src / "Intelligence/Chat"
fixture = Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).parent/'Checkout05'
test = r"""
import Foundation
func file(_ key: String) throws -> Data {
    try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(key + ".json"))
}
struct Selection: Decodable {
    let trip: AIJourneyResult
    let receipt: AIChoiceReceipt
}
let decoder = JSONDecoder()
let sample = try decoder.decode(Selection.self, from: file("selection"))
let data = try JSONSerialization.jsonObject(with: file("selection")) as! [String:Any]
let body = data["body"] as! [String:Any]
let rawChoice = try JSONSerialization.data(withJSONObject: [
    "offerID": sample.receipt.offerId, "requestID": sample.receipt.requestId, "receipt": data["receipt"]!
] as [String:Any])
let choice = try decoder.decode(AIChoice.self, from: rawChoice)
let intent = AIBookingIntent05(chat:"chat", turn:"turn", variant:1, journey:sample.trip, choice:choice, locale:"ru")!
let ready = try decoder.decode(AIBookingEnvelope05.self, from:file("prepared"))
let booked = try decoder.decode(AIBookingEnvelope05.self, from:file("booking"))
let time = IumrahFlightIntelligencePolicy.date(booked.record!.observedAt)!
try intent.verify(ready, at: time)
try intent.verify(booked, expectedQuote:ready.details.quoteId, at: time)
let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(intent.preparation)) as! NSDictionary
precondition(encoded.isEqual(to: body))
let commit = try JSONSerialization.jsonObject(with: JSONEncoder().encode(intent.confirmed(ready,at:time))) as! NSDictionary
var expected = body
expected["quoteId"] = ready.details.quoteId
expected["confirmed"] = true
precondition(commit.isEqual(to:expected))
precondition((try? intent.confirmed(booked,at:time)) == nil)
precondition((try? intent.confirmed(ready,at:ready.details.validUntil)) == nil)
precondition((try? intent.verify(booked,expectedQuote:"another",at:time)) == nil)
var rejected = 0
func reject(_ name:String, _ mutation:(inout [String:Any])->Void) throws {
    var raw = try JSONSerialization.jsonObject(with: file(name)) as! [String:Any]
    mutation(&raw)
    let changed = try JSONSerialization.data(withJSONObject:raw)
    do {
        let received = try decoder.decode(AIBookingEnvelope05.self,from:changed)
        try intent.verify(received,expectedQuote:ready.details.quoteId,at:time)
        fatalError("unsafe mutation was accepted")
    } catch { rejected += 1 }
}
for name in ["prepared","booking"] {
    for key in ["requestId","receiptId","quoteId","draftId","offerId","currency"] {
        try reject(name) { $0[key] = UUID().uuidString }
    }
    for key in ["totalCents","perPersonCents","revision","expiresAt"] {
        try reject(name) { $0[key] = 0 }
    }
    try reject(name) { $0["sandbox"] = false }
}
try reject("prepared") { $0["contact"] = "unexpected" }
try reject("prepared") { $0["traveler"] = "unexpected" }
try reject("booking") { $0["bookingID"] = "x" }
try reject("booking") { $0["pilotExpiresAt"] = Int(time.timeIntervalSince1970) }
try reject("booking") { value in
    var b = value["booking"] as! [String:Any]
    b["includedServices"] = []
    value["booking"] = b
}
try reject("booking") { value in
    var b = value["booking"] as! [String:Any]
    b["hotelNames"] = ["makkah":"another", "madinah":"another"]
    value["booking"] = b
}
print("PASS real Swift selection → preview → explicit confirmation → same Kepler trip, exact wire and expiry, rejected", rejected, "mutations")
"""
with tempfile.TemporaryDirectory() as folder:
    temp = Path(folder)
    (temp/'Models.swift').write_text(trip.models())
    (temp/'main.swift').write_text(test)
    files = [chat / ('IumrahAI'+f+'.swift') for f in ['Journey','Protocol','Checkout']]
    subprocess.run(['swiftc','-swift-version','5','-D','IUMRAH_AI_PILOT',*trip.CORE,
        *files,src/'Intelligence/Catalog/IumrahAIHotel.swift',trip.TRIP,
        temp/'Models.swift', temp/'main.swift','-o',temp/'check'],check=True)
    subprocess.run([temp/'check',fixture],check=True)
