#if IUMRAH_AI_PILOT
import Foundation

struct TripFeed07Scope: Hashable {
    let source: TripFeed07Source
    let bookingID: String
    let language: AppSettingsStore.Language
    /// The only value here suitable to namespace a preference key.
    let namespace: String
    let validUntil: Date
    /// Eligibility for the existing read-only Care draft, not send permission.
    let canChat: Bool
}

/// A projection over the existing published BookingStore. The view must opt in
/// before reading, constrain its task to foreground visibility and cancel that
/// task on consent loss. No second cache, persisted itinerary or polling loop.
@MainActor
struct TripFeed07 {
    let bookings: BookingStore
    let account: IumrahAccountStore
    let settings: AppSettingsStore

    func scope(observer: Bool, now: Date = .now) -> TripFeed07Scope? {
        let token = account.bearerToken
        guard !observer, !account.isRestoring, token == nil || account.isAuthenticated,
              let live = bookings.journeySnapshot(accountToken: token),
              !live.presentation.isPreview else { return nil }

        // Do not silently substitute some other booking for a selected but
        // expired, inactive or invalid guest trip.
        if let id = live.actualBookingID {
            guard live.operationalBookingID == id, let phase = live.actualPhase,
                  live.actualStatus == .phase(phase), phase != .discovery,
                  let session = bookings.journeySessions(accountToken: token).first(where: { $0.id == id }),
                  session.booking.id == id, session.hasServerIdentity,
                  session.journeyCandidate.status == .phase(phase),
                  IumrahAIPilotAccess.valid(id: id, token: session.accessToken),
                  let until = bookings.pilotGuestDeadline, now < until else { return nil }
            let owner = IumrahTravelWalletVault.scope(account: account.iumrahID ?? "guest",
                                                       booking: session.accessToken)
            let namespace = IumrahTravelWalletVault.scope(account: owner, booking: "journey.07." + id)
            return .init(source: .journey, bookingID: id, language: settings.language,
                         namespace: namespace, validUntil: until, canChat: bookings.canUseCareChat(for: id))
        }

        // Paired reservations live outside the normal journey reducer. The
        // gateway lists newest first. They confer neither guest nor Care proof.
        guard bookings.pilotGuestDeadline == nil, let owner = bookings.aiVisibleScope05(account),
              let row = bookings.aiTrips05.first(where: { bookings.aiTrip05($0.id) != nil }),
              row.isValid(at: now) else { return nil }
        let until = bookings.aiTripDeadline05(row)
        guard now < until else { return nil }
        let namespace = IumrahTravelWalletVault.scope(account: owner, booking: "reservation.07." + row.requestId)
        return .init(source: .reservation, bookingID: row.id, language: settings.language,
                     namespace: namespace, validUntil: until, canChat: false)
    }

    func snapshot(_ expected: TripFeed07Scope, online: Bool, now: Date = .now) -> TripFeed07Snapshot? {
        guard scope(observer: false, now: now) == expected else { return nil }
        let id = expected.bookingID
        switch expected.source {
        case .reservation:
            guard let row = bookings.aiTrip05(id), let number = row.trip.bookingNumber,
                  let observed = IumrahFlightIntelligencePolicy.date(row.observedAt),
                  let phase = IumrahJourneyBookingStatus(row.trip.status).phase else { return nil }
            return TripFeed07Policy.snapshot(source: .reservation, id: id, number: number, phase: phase,
                startDate: row.booking.input.startDate, endDate: row.booking.input.endDate,
                observedAt: observed, deadline: expected.validUntil,
                online: online && !bookings.aiRetry05 && !bookings.aiLoading05, programme: nil, now: now)
        case .journey:
            guard let trip = bookings.journeyOperationalSession, trip.id == id,
                  let phase = trip.journeyCandidate.status.phase, let number = trip.bookingNumber,
                  let verified = bookings.journeyVerifiedAt[id] else { return nil }
            var programme: TripFeed07Policy.Programme?
            if let date = bookings.itineraryObservedAt[id],
               let rows = bookings.cachedItinerary(for: id, language: expected.language) {
                programme = .init(observedAt: date, online: !bookings.itineraryOffline.contains(id), items: rows)
            }
            return TripFeed07Policy.snapshot(source: .journey, id: id, number: number, phase: phase,
                startDate: trip.booking.input.startDate, endDate: trip.booking.input.endDate,
                observedAt: verified, deadline: expected.validUntil,
                online: online && bookings.journeySyncState == .current, programme: programme, now: now)
        }
    }

    /// Force on a time-sensitive question. The underlying store coalesces
    /// same-scope reads. Never refresh a different session after suspension.
    @discardableResult
    func refresh(_ expected: TripFeed07Scope, force: Bool = false, includeSchedule: Bool = true) async -> Bool {
        func valid() -> Bool { !Task.isCancelled && scope(observer: false) == expected }
        guard valid() else { return false }
        let prior = snapshot(expected, online: true)
        let needsStatus = force || prior?.isFresh != true
        let id = expected.bookingID
        switch expected.source {
        case .reservation:
            if needsStatus {
                guard await bookings.refreshAITrips05(force: true, id: id), valid() else { return false }
            }
        case .journey:
            if needsStatus {
                await bookings.refreshJourneyStatuses()
                guard valid() else { return false }
            }
            guard let current = snapshot(expected, online: true), current.isFresh else { return false }
            if includeSchedule && (current.phase == .travel || current.phase == .ready) && (force || !current.itineraryFresh) {
                do {
                    _ = try await bookings.loadItinerary(for: id, language: expected.language, force: true)
                } catch { return false }
                guard valid(), snapshot(expected, online: true)?.itineraryFresh == true else { return false }
            }
        }
        return valid() && snapshot(expected, online: true)?.isFresh == true
    }
}
#endif
