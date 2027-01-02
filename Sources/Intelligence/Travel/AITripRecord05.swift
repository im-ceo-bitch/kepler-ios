#if IUMRAH_AI_PILOT
import Foundation

/// Server projection only. This is deliberately not a StoredBookingSession.
/// No booker credential, checkout authority or persistent chat transcript.
struct AITripRecord05: Decodable, Hashable, Sendable, Identifiable {
    let v: Int
    let sandbox: Bool
    let state: String
    let requestId: String
    let quoteId: String
    let bookingID: String
    let booking: RemoteBooking
    let trip: ClientTripSnapshot
    let observedAt: String
    let pilotExpiresAt: Int
    let perPersonCents: Int
    let totalCents: Int
    let currency: String
    let draftId: String
    let revision: Int
    let offerId: String
    let receiptId: String

    var id: String { booking.id }
    var numberLabel: String { String(format: "#%04lld", Int64(trip.bookingNumber ?? 0)) }
    var route: AIJourneyRoute {
        if !booking.input.includeMadinah { return .makkah }
        return booking.route.outboundDestination == "MED" ? .madinahFirst : .makkahFirst
    }

    private func safe(_ text: String) -> Bool {
        (1...160).contains(text.unicodeScalars.count)
        && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && text.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
    }

    func isValid(at now: Date = Date()) -> Bool {
        let input = booking.input, people = input.travelers, stay = booking.stay
        guard v == 1, sandbox, state == "booked", currency == "USD",
              bookingID == id, id == trip.bookingID,
              id.range(of: #"\AIUM-[0-9]{4}-[A-Z2-9]{7}\z"#, options: .regularExpression) != nil,
              (trip.bookingNumber ?? 0) > 0, (1...128).contains(trip.tripID.utf8.count),
              trip.bookingDisplayNumber == nil || trip.bookingDisplayNumber == numberLabel,
              [requestId, draftId, receiptId, quoteId].allSatisfy({ UUID(uuidString: $0) != nil }),
              (1...1_000_000).contains(revision), (1...80).contains(offerId.utf8.count),
              booking.generatorTrace?.quoteId == quoteId,
              booking.status == "AVAILABILITY_CHECK", trip.status == "availability_check",
              IumrahJourneyBookingStatus(remote: booking.status, operational: trip.status) == .phase(.verification),
              safe(booking.flight), safe(booking.hotelNames.makkah),
              !input.includeMadinah || safe(booking.hotelNames.madinah),
              let observed = IumrahFlightIntelligencePolicy.date(observedAt),
              observed.timeIntervalSince(now) <= 60,
              Double(pilotExpiresAt) > max(now.timeIntervalSince1970, observed.timeIntervalSince1970),
              Double(pilotExpiresAt) <= observed.timeIntervalSince1970 + 3600,
              AIJourneyQuery.origins.contains(input.originCode), input.originCode == booking.route.originCode,
              input.arrivalAirportCode == route.destination, booking.route.outboundDestination == route.destination,
              booking.route.returnOrigin == route.returnOrigin, trip.startDate == input.startDate,
              trip.endDate == input.endDate, let nights = AIJourneyDays.nights(input.startDate, input.endDate),
              nights == stay.totalNights, (1...nights).contains(stay.makkahNights),
              (stay.madinahNights ?? 0) == nights - stay.makkahNights,
              (nights > stay.makkahNights) == input.includeMadinah,
              AIJourneyQuery.validParty(people.adults, people.children, people.infants, people.rooms),
              (1...1_000_000_000_000).contains(totalCents), (1...totalCents).contains(perPersonCents),
              abs(booking.totalUsd * 100 - Double(totalCents)) < 0.001,
              abs(booking.perPilgrimUsd * 100 - Double(perPersonCents)) < 0.001,
              abs(perPersonCents * people.totalPeople - totalCents) <= people.totalPeople else { return false }
        return true
    }

    /// A new server observation may refresh the status but never change the
    /// booking, party, quote, receipt, price or lifetime of an existing item.
    func matches(_ previous: Self) -> Bool {
        id == previous.id && trip.tripID == previous.trip.tripID && trip.bookingNumber == previous.trip.bookingNumber &&
        draftId == previous.draftId && revision == previous.revision && offerId == previous.offerId &&
        quoteId == previous.quoteId && receiptId == previous.receiptId && requestId == previous.requestId &&
        totalCents == previous.totalCents && perPersonCents == previous.perPersonCents &&
        booking.flight == previous.booking.flight && booking.planId == previous.booking.planId &&
        trip.pilgrimID == previous.trip.pilgrimID &&
        booking.input == previous.booking.input && booking.route == previous.booking.route &&
        booking.stay == previous.booking.stay && booking.hotelNames == previous.booking.hotelNames &&
        pilotExpiresAt == previous.pilotExpiresAt
    }
}
#endif
