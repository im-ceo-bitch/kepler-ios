#if IUMRAH_AI_PILOT
import Foundation

/// The fixture comes from the paired Worker and isolated Kepler D1. These
/// values check the published Rust estimate, not a locally copied price rule.
@main
enum AIJourneyTests {
    static func main() throws {
        let decoder = JSONDecoder()
        let data = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
        let events = try data.split(separator: "\n").map { try decoder.decode(AIWireEvent.self, from: Data($0.utf8)) }
        let result = events[2].travel!
        var withName = result.fields!
        withName.hotelName = "Demo · Wadi"
        precondition(withName.valid)
        withName.hotelName = "<tag>"
        precondition(!withName.valid)
        let day = AIJourneyDays.date("2027-01-01")!
        var editor = AIJourneyEditor(result.fields)
        let query = editor.query(on: day)!
        func accepts(_ list: [AIWireEvent], manual: AIJourneyQuery? = nil, city: String? = nil) -> Bool {
            var cursor = AIStreamCursor(events[0].runId, expectedCity: city, expectedQuery: manual)
            do { for event in list { try cursor.consume(event) }; return cursor.ended }
            catch { return false }
        }
        precondition(accepts(events) && accepts(events, manual: query))
        precondition(result.source == .pilot && result.status == .ready && result.revision == 1)
        precondition(result.offers.map(\.totalCents) == [489000, 502500])
        precondition(result.offers.map(\.perPersonCents) == [163000, 167500])
        precondition(query.start == result.offers[0].start && query.train == true)
        precondition(editor.nights == 9 && query.medinaNights == 2 && query.rooms == 1 && query.adults == 3)
        precondition(query.origin == "TAS" && query.route == .makkahFirst && query.direct)
        precondition(!result.expired(at: Date(timeIntervalSince1970: Double(result.cutoff! - 1))))
        precondition(result.expired(at: Date(timeIntervalSince1970: Double(result.cutoff!))))
        let bytes = try JSONEncoder().encode(result)
        let restored = try decoder.decode(AIJourneyResult.self, from: bytes)
        precondition(result == restored)
        print("PASS Kepler Worker → iOS • 3 travellers, 7+2 nights, train, direct, two exact USD estimates, expiry, archive")
        precondition(!accepts(events, city: "Makkah"))
        precondition(!accepts(Array(events.dropLast())))
        let end = AIWireEvent(v: 1, runId: events[0].runId, seq: 4, type: "done", text: nil, code: nil, hotels: nil)
        precondition(!accepts(Array(events.prefix(3)) + [end]))
        editor.adults = 2
        precondition(!accepts(events, manual: editor.query(on: day)!))
        editor.adults = 3
        editor.budget = "٢٠٠٠"
        precondition(editor.amount == 2000)
        editor.hotelName = "Demo · Wadi"
        precondition(editor.query(on:day)?.hotelName == "Demo · Wadi")
        editor.hotelName = "Demo\nWadi"
        precondition(editor.query(on:day) == nil)
        editor.hotelName = nil
        editor.amenity = .parking
        precondition(editor.query(on: day)?.amenity == .parking && editor.extraFilters)
        editor.amenity = nil
        precondition(!accepts(events, manual: editor.query(on: day)!))
        editor.budgetScope = .person
        // A client-side budget edit alone must not accept old prices.
        precondition(!accepts(events, manual: editor.query(on: day)!))
        for bad in ["12.25","-12","2,000","0"," +11","1000001"] {
            editor.budget = bad
            precondition(editor.query(on: day) == nil)
        }
        editor.budget = "1 000 000"
        precondition(editor.query(on: day)?.budgetUsd == 1_000_000)
        editor.rooms = 4
        precondition(editor.query(on: day) == nil)
        editor.rooms = 1
        editor.adults = 6
        precondition(editor.query(on: day) == nil)
        editor.rooms = 2
        precondition(editor.query(on: day) != nil)
        editor.infants = 4
        precondition(editor.query(on: day) == nil)
        editor.infants = 0
        editor.medinaNights = 9
        precondition(editor.query(on: day) == nil)
        editor.medinaNights = 1
        editor.route = .makkah
        precondition(editor.query(on: day)?.train == nil && editor.query(on: day)?.medinaNights == nil)
        precondition(editor.query(on: editor.start!) == nil)
        precondition(AIJourneyDays.nights("2028-02-28", "2028-03-01") == 2)
        precondition(AIJourneyDays.nights("2027-02-29", "2027-03-01") == nil)
        precondition(AIJourneyDays.nights("2027-01-27", "2027-02-27") == nil)
        precondition(AIJourneyDays.day(Date(timeIntervalSince1970: 1798743600)) == "2027-01-01")
        precondition(AIJourneyEditor().query(on: day) == nil)
        let original = try JSONSerialization.jsonObject(with: bytes) as! [String:Any]
        func decode(_ raw:[String:Any]) -> AIJourneyResult? {
            let bytes = try! JSONSerialization.data(withJSONObject: raw)
            return try? decoder.decode(AIJourneyResult.self, from: bytes)
        }
        var constrained = original
        var criteria = try JSONSerialization.jsonObject(with: Data(result.context.utf8)) as! [String:Any]
        criteria["budgetUsd"] = 2000
        criteria["budgetScope"] = "person"
        constrained["context"] = String(decoding: try JSONSerialization.data(withJSONObject: criteria), as: UTF8.self)
        precondition(decode(constrained) != nil)
        criteria["budgetScope"] = "group"
        constrained["context"] = String(decoding: try JSONSerialization.data(withJSONObject: criteria), as: UTF8.self)
        precondition(decode(constrained) == nil)
        let initial = original["offers"] as! [[String:Any]]
        constrained["status"] = "overBudget"
        constrained["offers"] = [initial[0]]
        precondition(decode(constrained) != nil)
        constrained["offers"] = []
        constrained["status"] = "empty"
        var wrong = events
        wrong[2].travel = decode(constrained)
        precondition(wrong[2].travel != nil && !accepts(wrong, manual: query))
        criteria.removeValue(forKey: "draftId")
        constrained["context"] = String(decoding: try JSONSerialization.data(withJSONObject: criteria), as: UTF8.self)
        precondition(decode(constrained) == nil)
        for status in ["empty","stale","clarify","partial","unavailable"] {
            var x = original
            x["status"] = status
            precondition(decode(x) == nil)
            x["offers"] = []
            precondition(decode(x)?.offers.isEmpty == true)
        }
        var corrupted = original
        corrupted["revision"] = 8
        precondition(decode(corrupted) == nil)
        let choices = original["offers"] as! [[String:Any]]
        corrupted = original
        corrupted["offers"] = [choices[0], choices[0]]
        precondition(decode(corrupted) == nil)
        let mutations: [String:Any] = [
            "id":"../id","origin":"JED","adults":9,"makkahNights":6,"returnOrigin":"JED",
            "medinaHotel":"\n","stops":1,"outbound":"x\ny","perPersonCents":0,
            "totalCents":1,"expiresAt":result.observedAt,"children":Int.max
        ]
        for (k, v) in mutations {
            var x = original, offer = choices[0]
            offer[k] = v
            x["offers"] = [offer]
            precondition(decode(x) == nil, k)
        }
        print("PASS dates, leap day, Tashkent midnight, party limits, direct constraint, budget scope, malformed offers and sequence")
    }
}
#endif
