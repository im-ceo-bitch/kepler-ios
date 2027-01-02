#if IUMRAH_AI_PILOT
import Foundation

/// Only opaque preference keys and a toggle/snooze are persisted. The draft,
/// flight facts, trip ID and credentials never enter UserDefaults.
struct IumrahAITravelScope: Hashable {
    let bookingID: String
    let chatKey: String
    let language: AppSettingsStore.Language
    let namespace: String
    let sessionRevision: String
    var enabledKey: String { "iumrah.ai.transfer.v1." + namespace }
    var enabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    func silenceKey(_ reason: IumrahAITransferPolicy.Reason) -> String {
        // No observedAt, translated copy or server revision in a dismissal key.
        let facts = [reason.segmentID, reason.pickupID, String(reason.estimated.timeIntervalSince1970),
                     String(reason.pickup.timeIntervalSince1970), reason.confirmed ? "confirmed" : "planned"]
        let digest = IumrahTravelWalletVault.scope(account: namespace, booking: facts.joined(separator: "\n"))
        return "iumrah.ai.transfer.silence.v1." + digest
    }
}

struct IumrahAITravelReview: Hashable {
    let scope: IumrahAITravelScope
    let reason: IumrahAITransferPolicy.Reason
    var silenceKey: String { scope.silenceKey(reason) }
    func isSilenced(at now: Date) -> Bool {
        UserDefaults.standard.double(forKey: silenceKey) > now.timeIntervalSince1970
    }
}

@MainActor
struct IumrahAITravelContext {
    let bookings: BookingStore
    let account: IumrahAccountStore
    let settings: AppSettingsStore

    func scope(observer: Bool, now: Date = .now) -> IumrahAITravelScope? {
        let token = account.bearerToken
        guard !account.isRestoring, token == nil || account.isAuthenticated,
              let deadline = bookings.pilotGuestDeadline, now < deadline,
              let id = IumrahAITransferPolicy.verifiedTrip(bookings.journeySnapshot(accountToken: token),
                                                          observer: observer, now: now),
              let trip = bookings.journeySessions(accountToken: token).first(where: { $0.id == id }),
              trip.booking.id == id, IumrahAIPilotAccess.valid(id: id, token: trip.accessToken),
              let active = bookings.journeyOperationalSession, active.id == id, active.booking.id == id,
              active.accessToken == trip.accessToken,
              trip.hasServerIdentity, trip.journeyCandidate.status == .phase(.travel),
              bookings.canUseCareChat(for: id) else { return nil }
        let owner = IumrahTravelWalletVault.scope(account: account.iumrahID ?? "guest", booking: trip.accessToken)
        let namespace = IumrahTravelWalletVault.scope(account: owner, booking: id)
        return .init(bookingID: id, chatKey: bookings.careChatKey(for: id), language: settings.language,
                     namespace: namespace, sessionRevision: IumrahTravelWalletVault.scope(account: token ?? "", booking: namespace))
    }

    private func segments(_ trip: StoredBookingSession) -> [IumrahAITransferPolicy.Segment] {
        IumrahJourneyFlight.all(trip).map { flight in
            .init(id: flight.id, outbound: flight.outbound, number: flight.leg.stops == 0 ? flight.leg.verifiedNumber : nil,
                  airport: flight.leg.destination.uppercased(), departure: flight.departureDate, arrival: flight.arrivalDate)
        }
    }

    private func pickups(_ items: [BookingItineraryItem]) -> [IumrahAITransferPolicy.Pickup] {
        items.map { item in
            .init(bookingID: item.bookingID, id: item.id, kind: item.kind, state: item.executionState,
                  location: item.location, time: item.travelEvent.date)
        }
    }

    func advice(_ expected: IumrahAITravelScope, now: Date = .now) -> IumrahAITransferPolicy.Advice? {
        let id = expected.bookingID
        guard IumrahConnectivityMonitor.shared.status == .online,
              expected.enabled, scope(observer: false, now: now) == expected,
              let trip = bookings.journeyOperationalSession, trip.id == id, trip.booking.id == id,
              let items = bookings.cachedItinerary(for: id, language: expected.language),
              let results = bookings.travelOperationalResults[id] else { return nil }
        return IumrahAITransferPolicy.advice(bookingID: id, segments: segments(trip), results: results,
            events: pickups(items), itineraryChecked: bookings.itineraryObservedAt[id],
            offline: bookings.itineraryOffline.contains(id), now: now)
    }

    func current(_ review: IumrahAITravelReview, now: Date = .now) -> Bool {
        guard !review.isSilenced(at: now), let value = advice(review.scope, now: now) else { return false }
        return value.reason == review.reason && now < value.validUntil
    }

    /// Reuses Care's authenticated itinerary and coalescing flight service.
    /// Only run foreground reads after consent. Never fall back to offline
    /// data on failure, even when a previous snapshot still looks recent.
    @discardableResult func refresh(_ expected: IumrahAITravelScope, force: Bool) async -> Bool {
        let id = expected.bookingID
        func valid() -> Bool {
            !Task.isCancelled && IumrahConnectivityMonitor.shared.status == .online &&
            expected.enabled && scope(observer: false) == expected
        }
        guard valid() else { return false }
        if force || (bookings.journeyVerifiedAt[id]?.timeIntervalSinceNow ?? -.infinity) <= -120 {
            await bookings.refreshJourneyStatuses()
            guard valid(), bookings.journeySyncState == .current else { return false }
        }
        guard valid(), let trip = bookings.journeyOperationalSession,
              trip.id == id, trip.booking.id == id,
              let arrival = IumrahAITransferPolicy.finalArrival(segments(trip), now: .now),
              let flight = IumrahJourneyFlight.all(trip).first(where: { $0.id == arrival.id }) else { return false }
        let age = bookings.itineraryObservedAt[id].map { Date().timeIntervalSince($0) }
        if force || bookings.itineraryOffline.contains(id) || bookings.cachedItinerary(for: id, language: expected.language) == nil
            || age.map({ !(-60...120).contains($0) }) != false {
            do { _ = try await bookings.loadItinerary(for: id, language: expected.language, force: true) }
            catch { return false }
        }
        guard valid(), !bookings.itineraryOffline.contains(id),
              let items = bookings.cachedItinerary(for: id, language: expected.language),
              pickups(items).contains(where: { $0.matches(airport: arrival.airport) && ($0.time ?? .distantPast) > .now }) else { return false }
        if !force, let last = bookings.travelOperationalResults[id]?[flight.id],
           IumrahFlightIntelligencePolicy.isFresh(last), let date = IumrahFlightIntelligencePolicy.date(last.observedAt),
           Date().timeIntervalSince(date) < 120 { return true }
        let result = await flight.fetch(force: force)
        guard valid(), let latest = bookings.journeyOperationalSession, latest.id == id, latest.booking.id == id,
              IumrahJourneyFlight.all(latest).last(where: { $0.outbound }) == flight else { return false }
        bookings.recordTravelFlight(id: id, flightID: flight.id, result: result)
        return IumrahFlightIntelligencePolicy.isFresh(result)
    }
}
#endif
