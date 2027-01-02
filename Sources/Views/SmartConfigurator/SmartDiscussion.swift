#if IUMRAH_AI_PILOT
import SwiftUI

/// Only the Smart final review opts in. Shared family, manual, saved and
/// offer screens have no implicit export just because they also review a trip.
private struct SmartDiscussionKey: EnvironmentKey {
    static let defaultValue = false
}
extension EnvironmentValues {
    var smartDiscussionEnabled: Bool {
        get { self[SmartDiscussionKey.self] }
        set { self[SmartDiscussionKey.self] = newValue }
    }
}

@MainActor
enum SmartDiscussion {
    typealias Selection = IumrahAIConfiguratorSelection

    static func preferences(_ p: SmartConfiguratorPreferences, version: UInt64, now: Date = Date()) -> Selection? {
        guard SmartConfiguratorPreferences.allowedDays.contains(p.duration),
              p.childAges.allSatisfy({ (0..<12).contains($0) }),
              (1...6).contains(p.adults), p.adults + p.childAges.count <= 6,
              p.monthKey >= SmartConfiguratorPreferences.key(now, format: "yyyy-MM") else { return nil }
        let route: AIJourneyRoute = p.scope == .makkahOnly ? .makkah :
            (p.firstCity == .madinah ? .madinahFirst : .makkahFirst)
        return Selection(version: version, origin: p.origin, route: route, adults: p.adults,
                         children: p.children, infants: p.infants,
                         details: .preferences(month: p.monthKey, days: p.duration,
                                               stars: p.tier.selectableHotelStars.sorted()))
    }

    static func package(_ journey: JourneyStore) -> Selection? {
        guard SmartConfiguratorStore.validReview(journey), let outbound = journey.selectedOutbound,
              let inbound = journey.selectedInbound, let vehicle = journey.selectedTransferVehicle else { return nil }
        let trip = journey.trip
        let route: AIJourneyRoute = trip.scope == .makkahOnly ? .makkah :
            (trip.arrivalAirport == .madinah ? .madinahFirst : .makkahFirst)
        func leg(_ flight: FlightOffer, day: Date) -> Selection.Leg {
            Selection.Leg(day: SmartConfiguratorPreferences.key(day), from: flight.origin, to: flight.destination,
                          stops: flight.stops, number: flight.flightNumber)
        }
        func stay(_ city: String) -> Selection.Stay? {
            guard let room = journey.localJourneyRooms.values.first(where: { $0.city == city }) else { return nil }
            return Selection.Stay(nights: TripStayWindow(checkIn: room.checkin, checkOut: room.checkout).nights,
                                  stars: room.hotel.roundedStars)
        }
        guard let makkah = stay("makkah"), inbound.origin == trip.returnOriginCode else { return nil }
        return Selection(version: journey.tripSummaryRevision, origin: trip.originCode, route: route,
                         adults: trip.adults, children: trip.children, infants: trip.infants,
                         details: .package(out: leg(outbound, day: trip.departureDate),
                                           back: leg(inbound, day: trip.returnDate), rooms: trip.rooms,
                                           makkah: makkah, madinah: stay("madinah"), vehicle: vehicle,
                                           train: journey.haramainTrainSelected))
    }
}
#endif
