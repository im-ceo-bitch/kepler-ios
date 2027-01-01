import SwiftUI

/// Embedded in the pilgrim's scroll view. An unsigned visitor may sign in here,
/// but the screen never asks an observer to sign in to receive an invitation.
struct FamilySenderView: View {
    @EnvironmentObject private var access: FamilyAccessStore
    @Environment(\.iumrahRootNavigationSuppressed) private var hidden
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var bookings: BookingStore
    @State private var signingIn = false

    private var copy: FamilySenderCopy { .init(language: settings.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            IumrahFoundationSectionTitle(title: copy.title)
            if bookings.journeySnapshot.presentation.isPreview {
                Text(copy.preview).foregroundStyle(Color.iumrahMuted).iumrahCard()
            } else if account.isAuthenticated, account.bearerToken != nil, let owner = account.iumrahID {
                if access.matchesAccount(token: account.bearerToken, owner: owner) {
                    FamilySenderList(owner: owner).id(owner)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            } else {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                    Text(copy.signIn).foregroundStyle(Color.iumrahMuted)
                    Button(FamilyModeCopy.signIn(settings.language)) { signingIn = true }
                        .buttonStyle(IumrahPrimaryButtonStyle())
                }.iumrahCard()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: hidden) { _, value in if value { signingIn = false } }
        .sheet(isPresented: $signingIn) { FamilyEntrySignInView() }
    }
}

private struct FamilySenderPanel: Identifiable {
    let id = UUID()
    let invitationID: String?
}

struct FamilySenderTrip: Identifiable {
    let id: String
    let label: String
    let summary: String
    let endDate: String
    let personal: Bool
}

@MainActor
enum FamilySenderTrips {
    static func choices(_ bookings: BookingStore, _ account: IumrahAccountStore, _ access: FamilyAccessStore,
                        owner: String, language: AppSettingsStore.Language) -> [FamilySenderTrip] {
        guard account.isAuthenticated, owner == account.iumrahID, !bookings.journeySnapshot.presentation.isPreview,
              access.matchesAccount(token: account.bearerToken, owner: owner),
              let zone = TimeZone(secondsFromGMT: 3 * 3600) else { return [] }
        var choices = eligible(bookings, account, owner: owner).map {
            FamilySenderTrip(id: $0.id, label: label($0, language), summary: L10n.status($0.effectiveStatus, language),
                             endDate: $0.booking.input.endDate, personal: false)
        }
        var seen = Set(choices.map(\.id))
        let today = IumrahDiscoveryPolicy.dayKey(.now, timeZone: zone)
        for trip in access.personalTrips {
            guard String(trip.endDate.prefix(10)) >= today, seen.insert(trip.bookingID).inserted else { continue }
            let dates = L10n.date(trip.startDate, language) + " – " + L10n.date(trip.endDate, language)
            choices.append(FamilySenderTrip(id: trip.bookingID, label: dates,
                                            summary: FamilySharingCopy(language: language).joint,
                                            endDate: trip.endDate, personal: true))
        }
        return choices
    }

    static func eligible(_ bookings: BookingStore, _ account: IumrahAccountStore,
                         owner: String) -> [StoredBookingSession] {
        guard account.isAuthenticated, account.iumrahID == owner, let token = account.bearerToken,
              !bookings.journeySnapshot.presentation.isPreview else { return [] }
        guard let zone = TimeZone(secondsFromGMT: 3 * 3600) else { return [] }
        let today = IumrahDiscoveryPolicy.dayKey(.now, timeZone: zone)
        return bookings.journeySessions(accountToken: token).filter { trip in
            // A stale operational snapshot must not override a cancellation,
            // an unpaid booking or the end of the trip in Saudi Arabia.
            guard IumrahFamilyPolicy.active(trip.booking.status.uppercased()),
                  String(trip.booking.input.endDate.prefix(10)) >= today else { return false }
            return FamilySenderPolicy.eligible(bookingID: trip.id, status: trip.effectiveStatus,
                owner: trip.displayPilgrimID, accountOwner: owner,
                verifiedByAccount: bookings.hasVerifiedAccountTrip(trip.id))
        }
    }

    static func label(_ trip: StoredBookingSession, _ language: AppSettingsStore.Language) -> String {
        let route = trip.booking.route
        let routeLabel = [route.originCode, route.outboundDestination].filter { !$0.isEmpty }.joined(separator: " → ")
        let dates = L10n.date(trip.booking.input.startDate, language) + " – " + L10n.date(trip.booking.input.endDate, language)
        return [routeLabel, dates].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

private struct FamilySenderList: View {
    @Environment(\.iumrahTabIsActive) private var tabActive
    @Environment(\.iumrahRootNavigationSuppressed) private var hidden
    let owner: String
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var access: FamilyAccessStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.scenePhase) private var scene
    @State private var panel: FamilySenderPanel?
    @State private var refreshing = false
    // The URL is a bearer secret, not part of the invitation list. Retain
    // only while this account's sender screen is mounted and unclaimed.
    @State private var secrets: [String: String] = [:]

    private var copy: FamilySenderCopy { .init(language: settings.language) }
    private var sharing: FamilySharingCopy { .init(language: settings.language) }
    private var trips: [FamilySenderTrip] {
        FamilySenderTrips.choices(bookings, account, access, owner: owner, language: settings.language)
    }
    private var pending: Bool { access.sent.contains { ["pending", "issued"].contains($0.state) } }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            if trips.isEmpty {
                if bookings.accountTripsRestoreState == .loading || refreshing {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    Text(bookings.accountTripsRestoreState == .failed ? copy.tripError : copy.noTrips)
                        .foregroundStyle(Color.iumrahMuted).iumrahCard()
                }
            } else {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                    Text(sharing.whenSharing).foregroundStyle(Color.iumrahMuted)
                    Button {
                        panel = .init(invitationID: nil)
                    } label: {
                        Label(copy.invite, systemImage: "person.badge.plus")
                    }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .accessibilityIdentifier("family.sender.invite")
                }.iumrahCard()
            }
            if let error = access.lastError {
                Label(error.message(settings.language), systemImage: "exclamationmark.circle")
                    .font(IumrahType.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !access.sent.isEmpty || trips.isEmpty || access.lastError != nil {
                HStack {
                    if !access.sent.isEmpty {
                        Text(copy.list).font(IumrahType.cardTitle).accessibilityAddTraits(.isHeader)
                    }
                    Spacer(minLength: 0)
                    Button {
                        Task { await reload() }
                    } label: {
                        if refreshing || access.isLoading {
                            ProgressView().frame(minWidth: 44, minHeight: 44)
                        } else if trips.isEmpty {
                            Label(copy.refresh, systemImage: "arrow.clockwise").frame(minHeight: 44)
                        } else {
                            Image(systemName: "arrow.clockwise").frame(width: 44, height: 44)
                        }
                    }.buttonStyle(.plain).disabled(refreshing || access.isLoading)
                        .accessibilityLabel(copy.refresh)
                }
            }
            if !access.sent.isEmpty {
                invitations
            }
        }
        .sheet(item: $panel) { route in
            FamilySenderSheet(owner: owner, invitationID: route.invitationID, secrets: $secrets)
        }
        .onChange(of: hidden) { _, value in
            if value { panel = nil; secrets.removeAll() }
        }
        .task(id: tabActive && !hidden && scene == .active && panel == nil) {
            guard tabActive, !hidden, scene == .active, panel == nil else { return }
            // No timer in the background or after navigating away.
            while !Task.isCancelled && account.iumrahID == owner {
                await access.refreshIfStale(after: 8)
                if !access.isLoading && access.lastError == nil {
                    let issued = Set(access.sent.filter { $0.state == "issued" }.map(\.id))
                    secrets = secrets.filter { issued.contains($0.key) }
                }
                do { try await Task.sleep(for: .seconds(pending ? 10 : 45)) } catch { return }
            }
        }
        .onChange(of: account.bearerToken) { _, _ in
            panel = nil
            secrets.removeAll()
        }
    }

    private var invitations: some View {
        let entries = access.sent.sorted {
            if ($0.state == "pending") != ($1.state == "pending") { return $0.state == "pending" }
            return $0.expiresAt > $1.expiresAt
        }
        let labels = Dictionary(trips.map { ($0.id, $0.label) },
                                uniquingKeysWith: { first, _ in first })
        return LazyVStack(spacing: 0) {
            ForEach(entries) { item in
                if item.id != entries.first?.id { Divider() }
                Button {
                    panel = .init(invitationID: item.id)
                } label: {
                    let state = FamilySenderPolicy.state(item.state, deadline: item.expiresAt)
                    let revoking = access.pendingRevocations.contains(item.id)
                    let paused = item.paused && state == "active"
                    HStack(spacing: IumrahFoundation.Space.sm) {
                        Image(systemName: revoking ? "clock" : paused ? "pause.circle" : copy.symbol(state))
                            .font(.title3).frame(width: 30).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                            Text(item.label ?? copy.recipient(item)).font(.headline)
                            if item.label != nil, let contact = item.maskedContact {
                                Text(verbatim: contact).font(IumrahType.secondary)
                            }
                            Text(revoking ? sharing.pending : paused ? sharing.paused : copy.status(state))
                                .font(IumrahType.secondary)
                            if !revoking, !paused, state == "active", item.requests?.isEmpty == false {
                                Label(FamilyObserverCopy(language: settings.language).pendingAsk, systemImage: "bubble.left")
                                    .font(IumrahType.secondary.weight(.semibold))
                            }
                            if !revoking, !paused, state == "active", item.access.locationPaused {
                                Text(sharing.locationPaused).font(IumrahType.caption)
                            }
                            if let bookingID = item.bookingID, let label = labels[bookingID] {
                                Text(label)
                                    .font(IumrahType.caption).foregroundStyle(Color.iumrahMuted)
                            }
                            if let time = copy.time(item) {
                                Text(time).font(IumrahType.caption).foregroundStyle(Color.iumrahMuted)
                            }
                        }.fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary).accessibilityHidden(true)
                    }.padding(.vertical, IumrahFoundation.Space.sm)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, IumrahDesign.cardPadding)
        .padding(.vertical, IumrahFoundation.Space.xxs)
        .iumrahSurface()
        .privacySensitive()
        .opacity(scene == .background ? 0 : 1)
    }

    private func reload() async {
        guard !refreshing, let token = account.bearerToken, account.iumrahID == owner else { return }
        refreshing = true
        defer { refreshing = false }
        await access.refresh()
        guard token == account.bearerToken, account.iumrahID == owner else { return }
        await bookings.refreshTrips()
    }
}
