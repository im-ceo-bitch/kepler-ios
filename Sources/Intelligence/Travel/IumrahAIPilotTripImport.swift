#if IUMRAH_AI_PILOT
import SwiftUI

struct IumrahAIPilotGuest {
    let session: StoredBookingSession
    let expires: Date

    private struct BookingRead: Decodable {
        let ok: Bool
        let booking: RemoteBooking
        let pilotExpiresAt: Int
        let observedAt: String
    }
    private struct TripRead: Decodable {
        let ok: Bool
        let trip: ClientTripSnapshot
        let pilotExpiresAt: Int
        let observedAt: String
    }

    static func read(id: String, token: String) async throws -> Self {
        guard AppConfig.apiBaseURL.absoluteString == "https://kepler-pilot.iumrah.app",
              IumrahAIPilotAccess.valid(id: id, token: token) else { throw APIError.invalidResponse }
        let requested = Date()
        let headers = ["x-booking-token": token]
        let booking: BookingRead = try await APIClient.shared.get("/api/bookings/\(id)", headers: headers, timeoutInterval: 12)
        guard !Task.isCancelled, booking.ok, booking.booking.id == id else { throw APIError.invalidResponse }
        let trip: TripRead = try await APIClient.shared.get("/api/catalog/hotels/client/trips/\(id)", headers: headers, timeoutInterval: 12)
        guard !Task.isCancelled, trip.ok, trip.trip.bookingID == id, !trip.trip.tripID.isEmpty,
              IumrahJourneyBookingStatus(trip.trip.status) == .phase(.travel),
              let expiry = IumrahAIPilotAccess.deadline(bookingObserved: booking.observedAt, tripObserved: trip.observedAt,
                    bookingExpiry: booking.pilotExpiresAt, tripExpiry: trip.pilotExpiresAt, now: .now, requested: requested)
        else { throw APIError.invalidResponse }
        var session = StoredBookingSession(id: id, accessToken: token, booking: booking.booking, travelerName: nil,
                                            telegram: nil, whatsapp: nil, outboundFlight: nil, inboundFlight: nil,
                                            hotelSelection: nil)
        session.mergeOperationalTrip(trip.trip)
        return .init(session: session, expires: expiry)
    }
}

struct IumrahAIPilotTripImport: View {
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.scenePhase) private var scene
    @State private var expanded = false
    @State private var bookingID = ""
    @State private var token = ""
    @State private var request: UUID?
    @State private var failed = false

    private var eligible: Bool {
        !observer && !suppressed && account.bearerToken == nil && !account.isRestoring &&
        !bookings.journeySnapshot.presentation.isPreview
    }
    private var canRead: Bool { eligible && active && scene == .active && expanded }
    private var copy: IumrahAITravelCopy { .init(language: settings.language) }
    private var id: String { bookingID.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
    private var proof: String { token.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Group {
            if eligible {
                DisclosureGroup(isExpanded: $expanded) {
                    VStack(alignment: .leading, spacing: 12) {
                        if let expires = bookings.pilotGuestDeadline {
                            Text(copy.expires + " · " + expires.formatted(date: .omitted, time: .shortened))
                                .font(.footnote).foregroundStyle(.secondary)
                            Button(copy.disconnect) { bookings.clearPilotGuest(); clear() }
                                .buttonStyle(IumrahActionButtonStyle(appearance: .secondary, compact: true))
                        } else {
                            form
                        }
                    }.padding(.vertical, 10)
                } label: {
                    Label(copy.testTrip, systemImage: bookings.pilotGuestDeadline == nil ? "lock" : "checkmark.circle")
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 44)
                }
                .tint(.primary)
                .accessibilityIdentifier("iumrah.ai.pilot.trip")
                .privacySensitive()
            }
        }
        .onChange(of: canRead) { _, value in
            if !value {
                // The tester may switch apps to copy the second field.
                request = nil
                token = ""
                if !eligible || !expanded { clear() }
            }
        }
        .onDisappear { clear() }
        .task(id: request) {
            guard let nonce = request, canRead else { return }
            let key = proof
            token = ""
            do {
                let guest = try await IumrahAIPilotGuest.read(id: id, token: key)
                guard !Task.isCancelled, nonce == request, canRead else { return }
                try bookings.installPilotGuest(guest)
                clear()
            } catch {
                guard !Task.isCancelled, nonce == request else { return }
                failed = true
                request = nil
            }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(copy.testOnly).font(.footnote).foregroundStyle(.secondary)
            Group {
                TextField("PILOT_BOOKING_ID", text: $bookingID)
                    .textInputAutocapitalization(.characters)
                    .accessibilityIdentifier("iumrah.ai.pilot.bookingID")
                SecureField("x-booking-token", text: $token)
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("iumrah.ai.pilot.token")
            }
            .autocorrectionDisabled()
            .environment(\.layoutDirection, .leftToRight)
            .iumrahField(.standard, invalid: failed)
            .frame(minHeight: 44)
            .disabled(request != nil)
            if failed { Text(copy.importFailed).font(.footnote).foregroundStyle(.secondary) }
            Button {
                failed = false
                request = UUID()
            } label: {
                if request != nil { ProgressView().tint(Color.iumrahPrimaryButtonText) }
                else { Text(copy.connect) }
            }
            .buttonStyle(IumrahActionButtonStyle(appearance: .primary, compact: true))
            .disabled(!canRead || request != nil || !IumrahAIPilotAccess.valid(id: id, token: proof))
        }
    }

    private func clear() {
        request = nil
        token = ""
        bookingID = ""
        failed = false
    }
}
#endif
