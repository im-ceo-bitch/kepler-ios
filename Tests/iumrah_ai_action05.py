"""Compile the production Swift cursor and replay a captured offline Gateway stream."""
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

tests = Path(__file__).resolve().parent
src = tests.parent / 'Sources/Intelligence'
capture = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else tests / 'action-wire.ndjson'
driver = r'''
import Foundation

let decoder = JSONDecoder()
let encoder = JSONEncoder()
let path = CommandLine.arguments[1]
let raw = try String(contentsOfFile: path, encoding: .utf8)
let lines = raw.split(separator: "\n").map { Data($0.utf8) }
let events = try lines.map { try decoder.decode(AIWireEvent.self, from: $0) }
precondition(events.map(\.type) == ["start", "search", "action", "delta", "done"])
let id = events[0].runId
let query = AIJourneyQuery(origin: "TAS", start: "2027-07-01", end: "2027-07-06", adults: 1,
    children: 0, infants: 0, rooms: 1, route: .makkah, direct: true,
    budgetUsd: nil, medinaNights: nil, train: nil)
func travel(_ manual: AIJourneyQuery?) throws -> [String: Any] {
    let input = AITurnRequest(runId: id, locale: "ru", mode: "chat", city: nil,
        messages: [.init(role: "user", text: "Покажите поездки")],
        travel: AIJourneyInput(context: nil, query: manual))
    let request = try JSONSerialization.jsonObject(with: encoder.encode(input)) as! [String: Any]
    return request["travel"] as! [String: Any]
}
let chat = try travel(nil), manual = try travel(query)
precondition(chat["controls"] as? Int == 1 && chat["render"] as? Int == 1 && chat.count == 3)
precondition(manual["controls"] == nil && manual["query"] != nil && manual["render"] as? Int == 1)

func accepts(_ list: [AIWireEvent], _ initial: AIStreamCursor = AIStreamCursor(id, allowActions: true)) -> Bool {
    var cursor = initial
    do {
        for event in list { try cursor.consume(event) }
        return cursor.ended
    } catch { return false }
}
precondition(accepts(events))
precondition(!accepts(events, AIStreamCursor(id)))
precondition(!accepts(events, AIStreamCursor(id, expectedCity: "Makkah", allowActions: true)))
precondition(!accepts(events, AIStreamCursor(id, expectedQuery: query, allowActions: true)))
precondition(!accepts(events, AIStreamCursor("other", allowActions: true)))
precondition(!accepts(Array(events.dropLast())) && !accepts(events + [events.last!]))
precondition(AISuggestedAction.Kind.allCases.map(\.rawValue).sorted() == ["care", "edit", "review", "trips"])
for kind in AISuggestedAction.Kind.allCases {
    let suggestion = AISuggestedAction(v: 1, kind: kind)
    let roundtrip = try decoder.decode(AISuggestedAction.self, from: encoder.encode(suggestion))
    precondition(roundtrip == suggestion)
    var sample = events
    sample[2].action = roundtrip
    precondition(accepts(sample))
}
print("PASS Gateway → Swift · 4 local suggestions · opt-in chat only · Codable round trip")

typealias Object = [String: Any]
let actionLine = try JSONSerialization.jsonObject(with: lines[2]) as! Object
func rejects(_ patch: Object) throws {
    let json = actionLine.merging(patch) { _, new in new }
    let data = try JSONSerialization.data(withJSONObject: json)
    if let decoded = try? decoder.decode(AIWireEvent.self, from: data) {
        var sample = events
        sample[2] = decoded
        precondition(!accepts(sample), "Accepted invalid frame \(patch)")
    }
}
for version: Any in [0, 2, "1", true, NSNull(), 1.5] {
    try rejects(["action": ["kind":"edit", "v":version]])
}
for kind: Any in ["booking", "commit", "open", "Review", "edit ", "trips\n", 1, NSNull(), ["review"]] {
    try rejects(["action": ["kind":kind, "v":1]])
}
for key in ["url", "bookingID", "token", "destination", "requestId", "totalCents", "confirmed"] {
    try rejects([key:"untrusted"])
    try rejects(["action":["v":1, "kind":"review", key:"untrusted"]])
}
for patch: Object in [
    ["action": ["kind":"review"]], ["action": ["v":1]], ["action":NSNull()],
    ["v":2], ["seq":2], ["runId":"other"], ["type":"delta", "text":"OK"],
    ["text":NSNull()], ["code":"ok"], ["hotels":[]], ["travel":NSNull()]
] { try rejects(patch) }
var malformed = events
malformed[2].action = AISuggestedAction(v: 2, kind: .trips)
precondition(!accepts(malformed))
malformed[2].action = nil
precondition(!accepts(malformed))
for index in [0, 1, 3, 4] {
    var mixed = events
    mixed[index].action = events[2].action
    precondition(!accepts(mixed))
}
print("PASS rejected foreign fields, invalid IDs, kinds, versions, untyped and mixed frames")

func replay(_ types: [String], text: String = "OK") -> [AIWireEvent] {
    types.enumerated().map { i, type in
        AIWireEvent(v: 1, runId: id, seq: i+1, type: type, text: type == "delta" ? text : nil,
            code: type == "error" ? "cancelled" : nil, hotels: type == "hotels" ? [] : nil,
            action: type == "action" ? events[2].action : nil)
    }
}
for sequence in [
    ["action", "delta"], ["search", "action"], ["search", "action", "delta", "delta"],
    ["search", "action", "action", "delta"], ["search", "action", "search", "delta"],
    ["search", "hotels", "action", "delta"], ["search", "action", "hotels", "delta"],
    ["delta", "search", "action", "delta"], ["search", "action", "error"],
    ["search", "action", "delta", "error"]
] {
    precondition(!accepts(replay(["start"] + sequence + ["done"])))
}
let sequence = events.map(\.type)
for text in ["", "  ", "\u{00A0}", "x\n", "x\t", "x\u{7F}", String(repeating: "Я", count: 513)] {
    precondition(!accepts(replay(sequence, text: text)))
}
precondition(accepts(replay(sequence, text: String(repeating: "Я", count: 512))))
let spoof = replay(["start", "delta", "done"], text: String(decoding: lines[2], as: UTF8.self))
precondition(accepts(spoof) && spoof.allSatisfy { $0.action == nil })
precondition(accepts(replay(["start", "search", "hotels", "delta", "done"])))
print("PASS exact sequence, bounded explanation, interruption, text stays inert, ordinary hotel stream")
'''
with TemporaryDirectory() as directory:
    temp = Path(directory)
    main = temp / 'main.swift'
    main.write_text(driver, encoding='utf-8')
    app = temp / 'probe'
    subprocess.run(['swiftc', '-swift-version', '5', '-warnings-as-errors', '-D', 'IUMRAH_AI_PILOT',
                    src / 'Chat/IumrahAIJourney.swift', src / 'Chat/IumrahAIProtocol.swift',
                    src / 'Catalog/IumrahAIHotel.swift', main, '-o', app], check=True)
    subprocess.run([app, capture], cwd=temp, check=True)
