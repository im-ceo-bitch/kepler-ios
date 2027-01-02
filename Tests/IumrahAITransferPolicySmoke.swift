#if IUMRAH_AI_PILOT
// swiftc -D IUMRAH_AI_PILOT -parse-as-library Sources/Core/IumrahJourneyState.swift Sources/Core/IumrahFlightIntelligencePolicy.swift Sources/Intelligence/Travel/IumrahAITransferPolicy.swift Sources/Intelligence/Travel/IumrahAIPilotAccess.swift Tests/IumrahAITransferPolicySmoke.swift -o /tmp/iumrah-transfer && /tmp/iumrah-transfer
import Foundation

@main struct IumrahAITransferPolicySmoke {
    typealias Rule = IumrahAITransferPolicy

    static func main() throws {
        var count = 0
        func check(_ label: String, _ condition: Bool) {
            precondition(condition, label)
            count += 1
        }
        func date(_ local: String) -> Date {
            IumrahFlightIntelligencePolicy.date("2027-01-\(local):00+03:00")!
        }
        let now = date("01T16:40")
        let proof = String(repeating: "a", count: 43)
        let sample = "IUM-2099-ABCDEFG"
        check("synthetic guest syntax", IumrahAIPilotAccess.valid(id: sample, token: proof))
        check("no URL path injection", !IumrahAIPilotAccess.valid(id: "IUM-2099-ABC/EFG", token: proof))
        check("no header injection", !IumrahAIPilotAccess.valid(id: sample, token: String(proof.dropLast()) + "\\n"))
        check("reject truncated proof", !IumrahAIPilotAccess.valid(id: sample, token: String(proof.dropLast())))
        func deadline(_ lifetime: Int = 1200, drift: Int = 0, stamp: String = "2027-01-01T13:40:00Z") -> Date? {
            let end = Int(now.timeIntervalSince1970) + lifetime
            return IumrahAIPilotAccess.deadline(bookingObserved: stamp, tripObserved: "2027-01-01T13:40:00Z",
                bookingExpiry: end, tripExpiry: end + drift, now: now, requested: now)
        }
        check("expiry retained", deadline() == now.addingTimeInterval(1200))
        check("expired", deadline(0) == nil)
        check("grant too long", deadline(3601) == nil)
        check("reads disagree", deadline(drift: 1) == nil)
        check("stale guest response", deadline(stamp: "2027-01-01T13:38:00Z") == nil)
        check("future guest response", deadline(stamp: "2027-01-01T13:42:00Z") == nil)
        func trip(_ status: String, preview: Bool = false, observer: Bool = false,
                  sync: IumrahJourneySyncState = .current, age: Double = 30) -> String? {
            let state = IumrahJourneyBookingStatus(status)
            let snapshot = IumrahJourneySnapshot(actualBookingID: "T1", actualPhase: state.phase,
                actualStatus: state, unavailableReason: nil, previewPhase: preview ? .travel : nil,
                syncState: sync, lastVerifiedAt: now.addingTimeInterval(-age))
            return Rule.verifiedTrip(snapshot, observer: observer, now: now)
        }
        check("active trip", trip("IN_TRIP") == "T1")
        check("ongoing poll with valid verification", trip("IN_TRIP", sync: .loading) == "T1")
        check("preview", trip("IN_TRIP", preview: true) == nil)
        check("observer", trip("IN_TRIP", observer: true) == nil)
        check("expired verification", trip("IN_TRIP", age: 181) == nil)
        check("failed verification", trip("IN_TRIP", sync: .failed) == nil)
        for status in ["CANCELLED", "REFUNDED", "COMPLETED", "EXPIRED", "DELETED", "UNKNOWN", "READY_TO_TRAVEL"] {
            check(status, trip(status) == nil)
        }
        func segment(_ id: String = "final", airport: String = "JED", outbound: Bool = true,
                     departure: String = "01T12:35", arrival: String? = "01T17:40") -> Rule.Segment {
            .init(id: id, outbound: outbound, number: "HY335", airport: airport,
                  departure: date(departure), arrival: arrival.map(date))
        }
        func meeting(_ time: String? = "01T18:10", tripID: String = "T1", id: String = "T1-hotel-transfer",
                     location: String = "JED", kind: String? = "airport_pickup", state: String? = "confirmed") -> Rule.Pickup {
            .init(bookingID: tripID, id: id, kind: kind, state: state, location: location, time: time.map(date))
        }
        func result(_ eta: String = "01T18:40", status: String = "EnRoute", updated: String = "01T16:35",
                    observed: String = "01T16:38", actual: Bool = false) throws -> IumrahFlightDetailResult {
            var payload = ["arrivalEstimatedUTC": "2027-01-\(eta):00+03:00", "status": status,
                           "updatedAt": "2027-01-\(updated):00+03:00"]
            if actual { payload["arrivalActualUTC"] = "2027-01-01T13:30:00Z" }
            let detail = try JSONDecoder().decode(IumrahFlightOperationalDetail.self,
                                                   from: JSONSerialization.data(withJSONObject: payload))
            return .init(detail: detail, reason: nil, observedAt: "2027-01-\(observed):00+03:00")
        }
        let fresh = try result()
        func advice(_ updates: [String: IumrahFlightDetailResult]? = nil, flights: [Rule.Segment]? = nil,
                    pickups: [Rule.Pickup]? = nil, offline: Bool = false,
                    age: Double = 180) -> Rule.Advice? {
            Rule.advice(bookingID: "T1", segments: flights ?? [segment()], results: updates ?? ["final": fresh],
                        events: pickups ?? [meeting()], itineraryChecked: now.addingTimeInterval(-age),
                        offline: offline, now: now)
        }

        let valid = advice()
        check("03.01 actual 30 min overlap", valid?.reason.minutes == 30 && valid?.reason.confirmed == true)
        check("programme expires first", valid?.validUntil == date("01T16:47"))
        check("03.02 corrected time", advice(pickups: [meeting("01T19:30")]) == nil)
        check("03.03 final MED", advice(flights: [segment(airport: "MED")],
                                          pickups: [meeting(location: "MED")])?.reason.airport == "MED")
        let night = advice(["final": try result("02T00:40")],
                           flights: [segment(arrival: "01T23:50")], pickups: [meeting("02T00:10")])
        check("03.04 local date boundary", night?.reason.minutes == 30 && night?.reason.scheduled == date("01T23:50"))
        check("04.01 other booking", advice(pickups: [meeting(tripID: "T2")]) == nil)
        check("04.04 stale provider", advice(["final": try result(updated: "01T16:09")]) == nil)
        check("old observation", advice(["final": try result(observed: "01T16:09")]) == nil)
        check("future provider", advice(["final": try result(updated: "01T16:42")]) == nil)
        check("future observation", advice(["final": try result(observed: "01T16:42")]) == nil)
        check("04.05 expired programme", advice(age: 601) == nil)
        check("04.05 offline programme", advice(offline: true) == nil)
        check("future programme", advice(age: -61) == nil)
        let first = segment("first", departure: "01T06:00", arrival: "01T11:30")
        check("04.06 connection alone", advice(["first": fresh], flights: [first, segment()]) == nil)
        check("malformed final arrival", advice(["first": fresh], flights: [first, segment(arrival: nil)]) == nil)
        check("return ignored", advice(flights: [segment(outbound: false)]) == nil)
        check("wrong airport", advice(pickups: [meeting(location: "MED Terminal 1")]) == nil)
        check("arrival outside coverage", advice(flights: [segment(airport: "RUH")]) == nil)
        check("04.08 equal or earlier", advice(["final": try result("01T18:10")]) == nil)
        check("no extrapolated time buffer", advice(["final": try result("01T18:09")]) == nil)
        check("actual landing received", advice(["final": try result(actual: true)]) == nil)
        check("past meeting", advice(pickups: [meeting("01T16:40")]) == nil)
        check("missing time", advice(pickups: [meeting(nil)]) == nil)
        for status in ["Arrived", "Canceled", "Cancelled", "CanceledUncertain", "Diverted", "Unknown"] {
            check("no ETA for \(status)", advice(["final": try result(status: status)]) == nil)
        }
        for state in ["completed", "cancelled", "in_progress", "rescheduled", "delayed", "unknown"] {
            check("no suggestion for \(state)", advice(pickups: [meeting(state: state)]) == nil)
        }
        for kind in ["airportTransfer", "intercity_transfer", "hotel_checkin", "unknown"] {
            check("other service \(kind)", advice(pickups: [meeting(kind: kind)]) == nil)
        }
        check("ambiguous pickup", advice(pickups: [meeting(), meeting(id: "other")]) == nil)
        check("duplicate ID ambiguity", advice(pickups: [meeting(), meeting(state: "cancelled")]) == nil)
        check("Kepler managed plan without kind", advice(pickups: [meeting(location: "Мекка", kind: nil, state: "planned")])?.reason.confirmed == false)
        check("generated itinerary never implies confirmation", advice(pickups: [meeting(kind: "hotelTransfer", state: nil)])?.reason.confirmed == false)
        check("direction matters", advice(pickups: [meeting(id: "T1-airport-transfer", kind: nil)]) == nil)
        check("no free-text guessing", advice(pickups: [meeting(id: "other", kind: nil)]) == nil)
        let repeated = (0..<5).compactMap { index in advice(age: Double(index))?.reason }
        check("05.01 repeated observations have one identity", repeated.count == 5 && Set(repeated).count == 1)
        check("revised ETA invalidates old draft", advice(["final": try result("01T18:50")])?.reason != valid?.reason)
        check("changed meeting invalidates old draft", advice(pickups: [meeting("01T18:30")])?.reason != valid?.reason)
        check("lost confirmation invalidates old draft", advice(pickups: [meeting(state: "planned")])?.reason != valid?.reason)
        print("PASS: \(count) transfer checks")
    }
}
#endif
