#if IUMRAH_AI_PILOT
import Foundation

/// Deterministic and side-effect free. No booking payload or chat text goes to a model.
enum IumrahAITransferPolicy {
    struct Segment {
        let id: String
        let outbound: Bool
        let number: String?
        let airport: String
        let departure: Date?
        let arrival: Date?
    }

    struct Pickup {
        let bookingID: String
        let id: String
        let kind: String?
        let state: String?
        let location: String
        let time: Date?

        func matches(airport: String) -> Bool {
            let kind = (kind ?? "").lowercased()
            // Kepler's airportTransfer is the RETURN journey. Only the canonical
            // hotel-transfer ID is meaningful without a kind on managed itineraries.
            guard !id.isEmpty, id != bookingID + "-airport-transfer",
                  [nil, "planned", "confirmed"].contains(state) else { return false }
            let tokens = Set(location.uppercased().split { !$0.isLetter }.map(String.init))
            let airports = tokens.intersection(["JED", "MED", "TIF", "RUH", "DMM"])
            guard airports.isEmpty || airports == [airport] else { return false }
            switch kind {
            case "": return id == bookingID + "-hotel-transfer"
            case "hoteltransfer", "hotel_transfer", "airport_pickup", "airportpickup": return true
            case "transfer", "pickup": return airports == [airport]
            default: return false
            }
        }
    }

    /// A refresh without any change in the facts must not resurrect a dismissed card.
    struct Reason: Hashable {
        let bookingID: String
        let segmentID: String
        let flightNumber: String
        let airport: String
        let scheduled: Date
        let estimated: Date
        let pickupID: String
        let pickup: Date
        let confirmed: Bool
        var minutes: Int { Int(estimated.timeIntervalSince(pickup) / 60) }
    }

    struct Advice {
        let reason: Reason
        let itineraryChecked: Date
        let flightChecked: Date
        let providerUpdated: Date
        let validUntil: Date
    }

    static func verifiedTrip(_ snapshot: IumrahJourneySnapshot?, observer: Bool, now: Date) -> String? {
        guard !observer, let snapshot, snapshot.presentation == .actual(.travel),
              snapshot.actualStatus == .phase(.travel),
              snapshot.syncState == .current || snapshot.syncState == .loading,
              let checked = snapshot.lastVerifiedAt, (-60...180).contains(now.timeIntervalSince(checked)),
              let id = snapshot.operationalBookingID, !id.isEmpty, id != "account" else { return nil }
        return id
    }

    /// Legs arrive in itinerary order. A missing final segment never falls
    /// back to a delayed connection and a return leg is never a candidate.
    static func finalArrival(_ segments: [Segment], now: Date) -> Segment? {
        let outbound = segments.filter(\.outbound)
        guard let last = outbound.last, ["JED", "MED", "TIF"].contains(last.airport),
              last.number?.isEmpty == false, let departure = last.departure, let arrival = last.arrival,
              departure < arrival, IumrahFlightIntelligencePolicy.canPoll(departure: departure, arrival: arrival, now: now),
              outbound.dropLast().allSatisfy({ ($0.arrival ?? .distantFuture) <= departure }) else { return nil }
        return last
    }

    static func advice(bookingID: String, segments: [Segment], results: [String: IumrahFlightDetailResult],
                       events: [Pickup], itineraryChecked: Date?, offline: Bool, now: Date) -> Advice? {
        guard !offline, let checked = itineraryChecked, (-60...600).contains(now.timeIntervalSince(checked)),
              let flight = finalArrival(segments, now: now), let number = flight.number,
              let scheduled = flight.arrival, let result = results[flight.id],
              IumrahFlightIntelligencePolicy.isFresh(result, now: now),
              let detail = result.detail,
              ["Expected", "Delayed", "CheckIn", "Boarding", "GateClosed", "Departed", "EnRoute", "Approaching"].contains(detail.status ?? ""),
              detail.arrivalActualUTC == nil, detail.arrivalActual == nil,
              let observed = IumrahFlightIntelligencePolicy.date(result.observedAt),
              let updated = IumrahFlightIntelligencePolicy.date(detail.updatedAt),
              let estimate = IumrahFlightIntelligencePolicy.date(detail.arrivalEstimatedUTC ?? detail.arrivalRevised)
        else { return nil }
        // A changed schedule needs a new booking snapshot, not a comparison
        // between the old itinerary and a different flight.
        if let raw = detail.arrivalScheduledUTC ?? detail.arrivalScheduled {
            guard let original = IumrahFlightIntelligencePolicy.date(raw),
                  abs(scheduled.timeIntervalSince(original)) < 60 else { return nil }
        }
        let eta = Date(timeIntervalSince1970: floor(estimate.timeIntervalSince1970 / 60) * 60)
        guard eta > scheduled, eta.timeIntervalSince(scheduled) <= 86400,
              events.allSatisfy({ $0.bookingID == bookingID }) else { return nil }
        let pickups = events.filter { $0.matches(airport: flight.airport) }
        guard pickups.count == 1, let pickup = pickups.first, let time = pickup.time,
              events.filter({ $0.id == pickup.id }).count == 1,
              time > now, time >= scheduled.addingTimeInterval(-3600), time < eta else { return nil }
        let reason = Reason(bookingID: bookingID, segmentID: flight.id, flightNumber: number,
                            airport: flight.airport, scheduled: scheduled, estimated: eta,
                            pickupID: pickup.id, pickup: time, confirmed: pickup.state == "confirmed")
        return Advice(reason: reason, itineraryChecked: checked, flightChecked: observed, providerUpdated: updated,
                      validUntil: min(time, checked.addingTimeInterval(600), min(updated, observed).addingTimeInterval(1800)))
    }
}
#endif
