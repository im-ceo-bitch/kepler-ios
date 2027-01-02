import Foundation
import CryptoKit
import SwiftUI

enum BookingStoreError: LocalizedError {
    case permanentDeleteUnavailable
    case authoritativeQuoteRequired
    case identityPending

    var errorDescription: String? {
        switch self {
        case .permanentDeleteUnavailable:
            return "Permanent booking deletion is not available on the server."
        case .identityPending:
            return "Booking saved. Waiting for server booking number and iumrah ID. Retry without creating another booking."
        case .authoritativeQuoteRequired:
            return "The package price must be confirmed by the secure iumrah PackageEngine before booking."
        }
    }
}

enum IumrahAccountTripsRestoreState: Equatable {
    case notRequested, loading, loaded, failed
}

@MainActor
final class BookingStore: ObservableObject {
    @Published private(set) var accountTripsRestoreState: IumrahAccountTripsRestoreState = .notRequested
    @Published private(set) var sessions: [StoredBookingSession] = [] {
        didSet {
            // A newer local/server mutation must not inherit a verification
            // timestamp that belonged to the previous lifecycle state.
            let oldStatuses = Dictionary(oldValue.map { ($0.id, $0.journeyCandidate.status) }, uniquingKeysWith: { first, _ in first })
            let newStatuses = Dictionary(sessions.map { ($0.id, $0.journeyCandidate.status) }, uniquingKeysWith: { first, _ in first })
            let retained = journeyVerifiedAt.filter { oldStatuses[$0.key] == newStatuses[$0.key] && newStatuses[$0.key] != nil }
            if retained != journeyVerifiedAt { journeyVerifiedAt = retained }
            reconcileJourneySelection()
        }
    }
    @Published private(set) var journeyMachine = IumrahJourneyStateMachine()
    @Published private(set) var journeySyncState: IumrahJourneySyncState = .notRequested
    @Published private(set) var journeyVerifiedAt: [String: Date] = [:]
    @Published private var journeyAccountVerifiedIDs: Set<String> = []
    @Published private var journeyAccountListLoaded = false
    private var journeyRefreshTask: Task<Void, Never>?
    private var journeyRefreshID: UUID?
    private var journeyRefreshKind: JourneyRefreshKind = .poll
    private struct AccountRestoreResult {
        var attempted = Set<String>()
        var merged = Set<String>()
    }
    private var accountRestoreTask: Task<AccountRestoreResult, Never>?
    private var accountRestoreID: UUID?

    /// Keep the journey context restricted to the current credential scope.
    /// A recovered guest proof is usable locally; an account-only booking must
    /// match the current owner or have been verified by the account trip endpoint.
    var journeyScopedSessions: [StoredBookingSession] {
        #if IUMRAH_AI_PILOT
        guard let deadline = pilotGuestDeadline, deadline > Date(), !hasCareAccount else { return [] }
        return sessions.filter { !$0.accessToken.isEmpty }
        #else
        sessions.filter { session in
            let hasProof = !session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return IumrahJourneyScope.permits(hasAccount: hasCareAccount, hasGuestProof: hasProof,
                hasOwner: session.displayPilgrimID != nil,
                ownerMatches: IumrahSeamlessBookingPolicy.sameIdentity(session.displayPilgrimID, careAccountOwner),
                accountListKnown: journeyAccountListLoaded, listed: journeyAccountVerifiedIDs.contains(session.id))
        }
        #endif
    }
    private var journeyCandidates: [IumrahJourneyCandidate] {
        journeyScopedSessions.map { $0.journeyCandidate }
    }
    var journeySnapshot: IumrahJourneySnapshot {
        let knownEmpty = !hasCareAccount || accountTripsRestoreState == .loaded
        let sync: IumrahJourneySyncState
        if hasCareAccount && accountTripsRestoreState == .loading { sync = .loading }
        else if hasCareAccount && accountTripsRestoreState == .failed {
            sync = journeyScopedSessions.isEmpty ? .failed : .partial
        } else if hasCareAccount && accountTripsRestoreState == .notRequested { sync = .notRequested }
        else { sync = journeySyncState }
        return journeyMachine.snapshot(candidates: journeyCandidates, sync: sync,
                                       verifiedAt: journeyVerifiedAt, emptyIsKnown: knownEmpty)
    }
    /// Use this from live views only; preview never hands out a booking payload.
    var journeyOperationalSession: StoredBookingSession? {
        guard let id = journeySnapshot.operationalBookingID else { return nil }
        return journeyScopedSessions.first { $0.id == id }
    }
    /// The root can render before credentials are bound during cold launch.
    /// Do not expose cached trips until the current account scope matches.
    func journeySessions(accountToken token: String?) -> [StoredBookingSession] {
        guard accountToken == token else { return [] }
        return journeyScopedSessions
    }
    /// Sidebar must not expose the prior account during a credential transition.
    func journeySnapshot(accountToken token: String?) -> IumrahJourneySnapshot? {
        guard accountToken == token else { return nil }
        return journeySnapshot
    }
    var journeyActualSession: StoredBookingSession? {
        guard let id = journeySnapshot.actualBookingID else { return nil }
        return journeyScopedSessions.first { $0.id == id }
    }
    @discardableResult func selectJourneyBooking(id: String) -> Bool {
        var next = journeyMachine
        guard next.selectBooking(id, candidates: journeyCandidates) else { return false }
        if next != journeyMachine { journeyMachine = next }
        return true
    }
    func showJourneyPreview(_ phase: IumrahJourneyPhase) {
        journeyMachine.showPreview(phase)
    }
    func returnToActualJourney() {
        if journeyMachine.previewPhase != nil { journeyMachine.returnToActual() }
    }
    func useAutomaticJourney() { journeyMachine.useAutomaticSelection() }
    private func reconcileJourneySelection() {
        var next = journeyMachine
        next.reconcile(journeyCandidates)
        if next != journeyMachine { journeyMachine = next }
    }
    private func resetJourneyScope() {
        journeyRefreshTask?.cancel(); journeyRefreshTask = nil; journeyRefreshID = nil
        accountRestoreTask?.cancel(); accountRestoreTask = nil; accountRestoreID = nil
        pushSyncRevision &+= 1
        pushSyncKey = nil
        journeyMachine.resetScope()
        journeyVerifiedAt = [:]
        journeyAccountVerifiedIDs = []
        journeyAccountListLoaded = false
        journeySyncState = .notRequested
    }
    @Published private(set) var chats: [String: [ChatMessage]] = [:]
    @Published private var travelESIMCache: [String: [ClientESIMProfile]] = [:]
    @Published private(set) var itineraryObservedAt: [String: Date] = [:]
    @Published private(set) var itineraryOffline: Set<String> = []
    @Published private(set) var travelPersonalEvents: [String: [IumrahTravelPersonalEvent]] = [:]
    @Published private(set) var travelSelections: [String: IumrahTravelSelection] = [:]
    @Published private(set) var travelContext: [String: IumrahTravelContext] = [:]
    private var travelContextObservedAt: [String: Date] = [:]
    @Published private(set) var travelOperationalResults: [String: [String: IumrahFlightDetailResult]] = [:]
    private struct ItineraryScope: Equatable {
        let accountGeneration: UUID
        let accessToken: String
        let status: String
        let language: AppSettingsStore.Language
        let startDate: String
        let endDate: String
    }
    private struct ItineraryRequest {
        let id: UUID
        let scope: ItineraryScope
        let task: Task<[BookingItineraryItem], Error>
    }
    private var itineraryRequests: [String: ItineraryRequest] = [:]
    private var itineraryScopes: [String: ItineraryScope] = [:]
    private var itineraryDenied: Set<String> = []
    @Published private(set) var itineraries: [String: [BookingItineraryItem]] = [:]
    @Published private(set) var pushRegistrationReady: Bool?
    @Published private(set) var pushRegistrationError: String?

    private let bookingService = BookingService()
    private let packageEngine = RemotePackageEngineClient()
    private let hotelCatalogService = HotelCatalogService()
    private let chatService = ChatService()
    private let clientPushService = ClientPushService()
    private let accountService = IumrahAccountService()
    private let legacyStorageKey = "iumrah.booking.sessions.v1"
    @Published private var accountToken: String?
    @Published private var careAccountOwner: String?
    private var chatCacheKeys: [String: String] = [:]
    private var chatCursors: [String: String] = [:]
    private var chatScopeVersions: [String: String] = [:]
    var hasCareAccount: Bool { accountToken?.isEmpty == false }
    // Home must never expose a cached booking from a different session while
    // account restoration is still in progress.
    func homeSessions(accountToken token: String?) -> [StoredBookingSession] {
        guard accountToken == token else { return [] }
        if token == nil { return sessions.filter { !$0.accessToken.isEmpty } }
        return sessions
    }
    private func careScope(for session: StoredBookingSession) -> String? {
        IumrahSeamlessBookingPolicy.careScope(status: session.effectiveStatus, bookingID: session.id,
            bookingToken: session.accessToken, owner: session.displayPilgrimID,
            accountOwner: careAccountOwner, accountToken: accountToken)
    }
    var defaultCareChatKey: String? {
        let scopes = sessions.compactMap { careScope(for: $0) }
        return scopes.contains("account") ? "account" : scopes.first
    }
    var canUseCareChat: Bool { defaultCareChatKey != nil }
    func canUseCareChat(for bookingID: String) -> Bool {
        careHeaders(for: careChatKey(for: bookingID)) != nil
    }
    /// Resolve only a locally authorized booking; a push payload is never proof of ownership.
    func careChatKey(for event: IumrahPushEvent) -> String? {
        guard event.type.hasPrefix("chat_"), let id = event.bookingID else { return nil }
        if id == "account" {
            if let owner = event.pilgrimID {
                if hasCareAccount, IumrahSeamlessBookingPolicy.sameIdentity(owner, careAccountOwner),
                   careHeaders(for: "account") != nil { return "account" }
                let matches = sessions.filter { IumrahSeamlessBookingPolicy.sameIdentity($0.displayPilgrimID, owner) && careScope(for: $0) != nil }
                // Do not guess a guest booking when several trips have the same owner.
                return matches.count == 1 ? careScope(for: matches[0]) : nil
            }
            return careHeaders(for: "account") != nil ? "account" : nil
        }
        guard let session = booking(id: id), let scope = careScope(for: session) else { return nil }
        if let owner = event.pilgrimID, !IumrahSeamlessBookingPolicy.sameIdentity(owner, session.displayPilgrimID) { return nil }
        return scope
    }
    private var bookingScopeGeneration = UUID()
    private struct CheckoutCacheEntry {
        let value: IumrahCheckoutResponse
        let status: String
        let accessToken: String
        let date: Date
    }
    @Published private var checkoutCache: [String: CheckoutCacheEntry] = [:]
    private struct CheckoutRequest {
        let id: UUID
        let status: String
        let accessToken: String
        let task: Task<IumrahCheckoutResponse, Error>
    }
    private var checkoutRequests: [String: CheckoutRequest] = [:]

    // Private in-memory cache only. Every read is scoped to the current session.
    func cachedCheckout(id: String, token: String?) -> IumrahCheckoutResponse? {
        guard token == accountToken, let session = booking(id: id),
              let entry = checkoutCache[id], entry.accessToken == session.accessToken, entry.status == session.effectiveStatus else { return nil }
        return entry.value
    }

    func loadCheckout(id: String, token: String?, force: Bool = false) async throws -> IumrahCheckoutResponse {
        guard token == accountToken, let session = booking(id: id) else { throw APIError.missingBookingToken }
        let status = session.effectiveStatus
        let access = session.accessToken
        let generation = bookingScopeGeneration
        if !force, let entry = checkoutCache[id], entry.accessToken == access,
           entry.status == status, Date().timeIntervalSince(entry.date) < 60 { return entry.value }
        if let running = checkoutRequests[id], running.status == status, running.accessToken == access {
            return try await running.task.value
        }
        checkoutRequests[id]?.task.cancel()
        let requestID = UUID()
        let service = accountService
        let task = Task { @MainActor [weak self] () throws -> IumrahCheckoutResponse in
            guard let self else { throw CancellationError() }
            defer {
                if self.checkoutRequests[id]?.id == requestID { self.checkoutRequests[id] = nil }
            }
            do {
                let value = try await service.checkout(bookingID: id, bookingToken: access, accountToken: token)
                guard !Task.isCancelled, self.bookingScopeGeneration == generation, self.accountToken == token,
                      self.booking(id: id)?.accessToken == access, self.booking(id: id)?.effectiveStatus == status,
                      self.checkoutRequests[id]?.id == requestID else { throw CancellationError() }
                self.checkoutCache[id] = CheckoutCacheEntry(value: value, status: status, accessToken: access, date: Date())
                if !self.journeySnapshot.presentation.isPreview { ClientNotificationCenter.shared.observeDocuments(value, bookingID: id, accountToken: token) }
                return value
            } catch {
                // Never retain a protected snapshot after authorization is rejected.
                if self.bookingScopeGeneration == generation, self.checkoutRequests[id]?.id == requestID {
                    switch error {
                    case APIError.status(let code) where [401, 403, 404].contains(code): self.checkoutCache[id] = nil
                    case APIError.server(let code, _) where [401, 403, 404].contains(code): self.checkoutCache[id] = nil
                    default: break
                    }
                }
                throw error
            }
        }
        checkoutRequests[id] = CheckoutRequest(id: requestID, status: status, accessToken: access, task: task)
        return try await task.value
    }

    func careChatKey(for bookingID: String) -> String {
        if bookingID == "account" { return "account" }
        return booking(id: bookingID).flatMap { careScope(for: $0) } ?? bookingID
    }
    private var chatLoads: [String: Task<[ChatMessage], Error>] = [:]
    private var chatAuthGeneration = UUID()


    init() {
        #if IUMRAH_AI_PILOT
        // Isolated guest credentials are never restored from a device vault.
        #else
        loadFromStorage()
        #endif
    }
    #if IUMRAH_AI_PILOT

    // MARK: - Paired device reservations
    // A pilot row never enters sessions. That array is used by payments, chat,
    // family, background notifications, account linking and widget snapshots.
    struct AITripNavigation05: Equatable {
        let nonce = UUID()
        let care: Bool
        let id: String?
    }

    @Published private(set) var aiStorage05: IumrahAIStorage?
    @Published private(set) var aiTrips05: [AITripRecord05] = []
    @Published private(set) var aiNavigation05: AITripNavigation05?
    @Published private(set) var aiLoading05 = false
    @Published private(set) var aiRetry05 = false
    private var aiDelivered05: UUID?
    private var aiGrant05: AIGrant?
    private var aiListed05 = false
    private var aiExpiry05: Task<Void, Never>?
    private var aiRefresh05: Task<Bool, Never>?
    private var aiRefreshingID05: String?
    private var aiEpoch05 = UUID()

    func bindAITrips(_ next: IumrahAIStorage?) {
        guard next?.scope != aiStorage05?.scope else { return }
        clearAITrips()
        aiStorage05 = next
    }

    private func stopAITripRefresh05() {
        aiEpoch05 = UUID()
        aiRefresh05?.cancel()
        aiRefresh05 = nil
        aiRefreshingID05 = nil
        aiLoading05 = false
    }

    // Keep rows and the user's draft on a tab switch. A true return from
    // the background rechecks the list the next time Trips becomes visible.
    func pauseAITrips05() {
        guard aiGrant05 != nil else { return }
        stopAITripRefresh05()
        aiListed05 = false
    }

    func clearAITrips(scope: String? = nil) {
        guard scope == nil || aiStorage05?.scope == scope else { return }
        stopAITripRefresh05()
        aiExpiry05?.cancel()
        aiExpiry05 = nil
        aiGrant05 = nil
        aiListed05 = false
        aiNavigation05 = nil
        aiDelivered05 = nil
        aiRetry05 = false
        aiTrips05 = []
    }

    // Keychain is rechecked across every suspension that could race logout,
    // account changes, re-pairing on this device or loss of foreground access.
    private func currentAIGrant05() -> AIGrant? {
        guard let grant = try? aiStorage05?.load(), grant.valid else {
            if aiGrant05 != nil { clearAITrips() }
            return nil
        }
        if aiGrant05?.token != grant.token || aiGrant05?.expiresAt != grant.expiresAt {
            clearAITrips()
            aiGrant05 = grant
        }
        return grant
    }

    func aiTrip05(_ id: String) -> AITripRecord05? {
        guard aiGrant05?.valid == true, !journeySnapshot.presentation.isPreview else { return nil }
        let now = Date().timeIntervalSince1970
        return aiTrips05.first { $0.id == id && Double($0.pilotExpiresAt) > now }
    }

    func aiTripDeadline05(_ row: AITripRecord05) -> Date {
        let deadline = min(row.pilotExpiresAt, (aiGrant05?.expiresAt ?? row.pilotExpiresAt) - 2)
        return Date(timeIntervalSince1970: Double(deadline))
    }

    private func scheduleAITripExpiry05() {
        aiExpiry05?.cancel()
        guard let grant = aiGrant05 else { return }
        let limit = min(grant.expiresAt - 2, aiTrips05.map(\.pilotExpiresAt).min() ?? grant.expiresAt)
        aiExpiry05 = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(0, Double(limit) - Date().timeIntervalSince1970))) }
            catch { return }
            guard let self, !Task.isCancelled else { return }
            guard grant.valid else { clearAITrips(); return }
            let now = Date().timeIntervalSince1970
            aiTrips05.removeAll { Double($0.pilotExpiresAt) <= now }
            if let id = aiNavigation05?.id, aiTrip05(id) == nil { aiNavigation05 = nil }
            scheduleAITripExpiry05()
        }
    }

    private func acceptAITrips05(_ rows: [AITripRecord05]) throws {
        let now = Date()
        guard rows.count <= 8,
              Set(rows.map(\.id)).count == rows.count,
              Set(rows.map(\.requestId)).count == rows.count,
              Set(rows.map(\.quoteId)).count == rows.count,
              Set(rows.map(\.receiptId)).count == rows.count,
              Set(rows.map { $0.trip.tripID }).count == rows.count else { throw AIFailure("invalid") }
        for row in rows {
            guard row.isValid(at: now), !sessions.contains(where: { $0.id == row.id }) else {
                throw AIFailure("invalid")
            }
            if let old = aiTrips05.first(where: { $0.id == row.id }), !row.matches(old) {
                throw AIFailure("changed")
            }
        }
        aiTrips05 = rows
        aiRetry05 = false
        if let id = aiNavigation05?.id, aiTrip05(id) == nil { aiNavigation05 = nil }
        scheduleAITripExpiry05()
    }

    func installAITrip(_ record: AITripRecord05, scope: String, grant: AIGrant) throws {
        guard !Task.isCancelled, !journeySnapshot.presentation.isPreview, aiStorage05?.scope == scope,
              let saved = currentAIGrant05(), grant.valid, saved.token == grant.token,
              saved.expiresAt == grant.expiresAt else { throw AIFailure("unpaired") }
        let others = aiTrips05.filter { $0.id != record.id && aiTrip05($0.id) != nil }
        try acceptAITrips05([record] + others.prefix(7))
        // A delayed list from before the commit cannot hide the new booking.
        stopAITripRefresh05()
    }

    /// Coalesce a pending list with the first view of Trips. Returning to an
    /// already restored tab reads memory. Pull to refresh always contacts Kepler.
    @discardableResult
    func refreshAITrips05(force: Bool = false, id: String? = nil) async -> Bool {
        guard !Task.isCancelled, !journeySnapshot.presentation.isPreview,
              let storage = aiStorage05, let grant = currentAIGrant05() else { return false }
        let epoch = aiEpoch05
        while let pending = aiRefresh05 {
            let sameRequest = aiRefreshingID05 == id
            let answer = await pending.value
            guard !Task.isCancelled, currentAIGrant05()?.token == grant.token, epoch == aiEpoch05 else { return false }
            if sameRequest { return answer }
        }
        guard id == nil || id.flatMap(aiTrip05) != nil else { return false }
        if id == nil, aiListed05, !force { return !aiRetry05 }
        aiLoading05 = true
        aiRefreshingID05 = id
        let request = Task { [weak self] () -> Bool in
            defer {
                // Only the task owning this slot can release it. A commit,
                // logout or re-pair invalidates the epoch before cancellation.
                if let self, epoch == self.aiEpoch05 {
                    self.aiRefresh05 = nil
                    self.aiRefreshingID05 = nil
                    self.aiLoading05 = false
                }
            }
            do {
                let rows: [AITripRecord05]
                if let id {
                    let row = try await IumrahAIConnection.shared.bookingStatus(id: id, grant: grant)
                    guard row.id == id else { throw AIFailure("changed") }
                    rows = [row]
                } else {
                    rows = try await IumrahAIConnection.shared.bookingList(grant: grant)
                }
                guard let self, !Task.isCancelled, aiStorage05?.scope == storage.scope,
                      currentAIGrant05()?.token == grant.token, epoch == aiEpoch05,
                      !journeySnapshot.presentation.isPreview else { return false }
                if let id {
                    guard aiTrip05(id) != nil, let row = rows.first else { return false }
                    try acceptAITrips05(aiTrips05.map { $0.id == id ? row : $0 })
                } else {
                    try acceptAITrips05(rows)
                    aiListed05 = true
                }
                return true
            } catch {
                guard let self, !Task.isCancelled, aiStorage05?.scope == storage.scope,
                      currentAIGrant05()?.token == grant.token, epoch == aiEpoch05 else { return false }
                let code = (error as? AIFailure)?.code
                if code == "unpaired" || code == "disabled" {
                    clearAITrips()
                } else if let id, ["changed", "expired", "missing"].contains(code ?? "") {
                    aiTrips05.removeAll { $0.id == id }
                    aiRetry05 = false
                    if aiNavigation05?.id == id { aiNavigation05 = nil }
                } else {
                    aiRetry05 = true
                }
                return false
            }
        }
        aiRefresh05 = request
        let answer = await request.value
        return !Task.isCancelled && epoch == aiEpoch05 && answer
    }

    @discardableResult
    func openAITrip(id: String?, chrome: AppChromeStore) -> Bool {
        requestAITrip05(id, care: false, chrome: chrome)
    }

    @discardableResult
    func openAICare(id: String?, chrome: AppChromeStore) -> Bool {
        requestAITrip05(id, care: true, chrome: chrome)
    }

    private func requestAITrip05(_ id: String?, care: Bool, chrome: AppChromeStore) -> Bool {
        guard !journeySnapshot.presentation.isPreview, currentAIGrant05() != nil,
              id == nil || id.flatMap(aiTrip05) != nil else { return false }
        aiNavigation05 = .init(care: care, id: id)
        chrome.openAIPilotSection05(care: care)
        return true
    }

    func takeAITripNavigation05(care: Bool) -> AITripNavigation05? {
        guard let route = aiNavigation05, route.care == care, aiDelivered05 != route.nonce,
              currentAIGrant05() != nil, aiNavigation05 == route,
              route.id == nil || route.id.flatMap(aiTrip05) != nil else { return nil }
        aiDelivered05 = route.nonce
        return route
    }
    // End paired device reservations.

    @Published private(set) var pilotGuestDeadline: Date?
    private var pilotExpiryTask: Task<Void, Never>?

    func installPilotGuest(_ guest: IumrahAIPilotGuest) throws {
        let session = guest.session
        guard !Task.isCancelled, accountToken == nil, sessions.isEmpty, !journeySnapshot.presentation.isPreview,
              guest.expires > Date(), session.hasServerIdentity,
              session.journeyCandidate.status == .phase(.travel) else { throw APIError.invalidResponse }
        resetJourneyScope()
        bookingScopeGeneration = UUID()
        let revision = bookingScopeGeneration
        pilotGuestDeadline = guest.expires
        sessions = [session]
        journeyVerifiedAt[session.id] = Date()
        journeySyncState = .current
        _ = selectJourneyBooking(id: session.id)
        let seconds = max(0, guest.expires.timeIntervalSinceNow)
        pilotExpiryTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard let self, self.bookingScopeGeneration == revision else { return }
            self.clearPilotGuest()
        }
    }

    func clearPilotGuest() {
        guard pilotGuestDeadline != nil else { return }
        pilotExpiryTask?.cancel()
        pilotExpiryTask = nil
        resetJourneyScope()
        bookingScopeGeneration = UUID()
        chatAuthGeneration = UUID()
        for session in sessions { purgeLocalBooking(id: session.id) }
        chatScopeVersions.removeAll()
        pilotGuestDeadline = nil
    }

    private func pilotAccessEnded(_ error: Error) -> Bool {
        if isAuthorizationFailure(error) { return true }
        switch error {
        case APIError.status(let code), APIError.server(let code, _): return code == 404 || code == 410
        default: return false
        }
    }
    #endif

    func create(
        trip: TripDraft,
        hotel: HotelSummary,
        madinahHotel: HotelSummary? = nil,
        room: HotelRoom?,
        roomCategory: IumrahRoomCategoryOption? = nil,
        madinahRoom: HotelRoom? = nil,
        madinahRoomCategory: IumrahRoomCategoryOption? = nil,
        authoritativeMakkahRoomId: String? = nil,
        authoritativeMadinahRoomId: String? = nil,
        intercityTransport: ServerIntercityTransport? = nil,
        transferVehicle: TransferVehicleKind? = nil,
        outbound: FlightOffer,
        inbound: FlightOffer?,
        quote: PackageQuote,
        language: AppSettingsStore.Language,
        pilgrimProfile: BookingPilgrimProfile?,
        notificationIntent: BookingCreationNotificationIntent? = nil,
        nuiteeRooms: [BookingNuiteeRoomSelection]? = nil
    ) async throws -> StoredBookingSession {
        guard quote.bookingAllowed != false, let quoteID = quote.quoteId,
              quoteID.hasPrefix("server-"),
              let quoteProof = quote.quoteProof,
              !quoteProof.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BookingStoreError.authoritativeQuoteRequired
        }

        let generation = bookingScopeGeneration
        let payload = BookingDraftBuilder.make(
            trip: trip,
            hotel: hotel,
            madinahHotel: madinahHotel,
            room: room,
            roomCategory: roomCategory,
            madinahRoom: madinahRoom,
            madinahRoomCategory: madinahRoomCategory,
            authoritativeMakkahRoomId: authoritativeMakkahRoomId,
            authoritativeMadinahRoomId: authoritativeMadinahRoomId,
            intercityTransport: intercityTransport,
            outbound: outbound,
            inbound: inbound,
            quote: quote,
            language: language,
            pilgrimProfile: pilgrimProfile,
            notificationIntent: notificationIntent,
            nuiteeRooms: nuiteeRooms
        )
        let attempt = notificationIntent.map { GuestBookingAttempt($0) }
        if let attempt {
            try await GuestBookingGuard.shared.begin(attempt)
            guard generation == bookingScopeGeneration, !Task.isCancelled else {
                await GuestBookingGuard.shared.finish(attempt, resolved: true)
                throw CancellationError()
            }
        }
        let response: BookingCreateResponse
        let token: String
        do {
            response = try await bookingService.createBooking(payload)
            guard let key = response.accessToken?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else {
                throw APIError.missingBookingToken
            }
            guard !response.booking.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  response.trip.map({ $0.bookingID == response.booking.id }) ?? true else { throw APIError.invalidResponse }
            token = key
            guard generation == bookingScopeGeneration else { throw CancellationError() }
        } catch {
            if let attempt {
                let rejected = GuestBookingGuard.definitelyRejected(error)
                await GuestBookingGuard.shared.finish(attempt, resolved: rejected)
                if !rejected, generation == bookingScopeGeneration { throw attempt }
            }
            throw error
        }
        // Keep the marker through synchronization. If the app exits before
        // returning the canonical session, a later attempt still sees it.
        var returnedSession = false
        defer {
            if let attempt {
                let resolved = returnedSession
                Task { await GuestBookingGuard.shared.finish(attempt, resolved: resolved) }
            }
        }
        let serverProfile = response.booking.pilgrimProfile ?? pilgrimProfile
        var session = StoredBookingSession(
            id: response.booking.id,
            accessToken: token,
            booking: response.booking,
            travelerName: serverProfile?.displayName,
            telegram: serverProfile?.telegram,
            whatsapp: serverProfile?.whatsapp,
            outboundFlight: outbound,
            inboundFlight: inbound,
            hotelSelection: BookingHotelSelectionSnapshot(hotel: hotel, room: room, roomCategory: roomCategory, authoritativeRoomId: authoritativeMakkahRoomId),
            madinahHotelSelection: madinahHotel.map { BookingHotelSelectionSnapshot(hotel: $0, room: madinahRoom, roomCategory: madinahRoomCategory, authoritativeRoomId: authoritativeMadinahRoomId) }
        )
        if let trip = response.trip, trip.bookingID == session.id {
            session.mergeOperationalTrip(trip)
        }
        session.transferVehicle = transferVehicle ?? .carnival
        // Keep only the opaque proof until PackageEngine accepts responsibility for
        // the server-owned cost report. Persist immediately after the canonical booking
        // response so an app termination during Business/profile synchronization cannot
        // lose the reconciliation job. No supplier pricing is readable here.
        session.pendingGeneratorQuoteProof = quote.quoteProof
        guard generation == bookingScopeGeneration else { throw CancellationError() }
        upsert(session)

        // Hand the confidential report to PackageEngine immediately after the
        // canonical booking exists. PackageEngine either commits it to an existing
        // Business trip or durably queues it server-side until that trip is created.
        // This closes the crash window before account/profile synchronization.
        var pricingReportCommitted = false
        if let proof = session.pendingGeneratorQuoteProof, !proof.isEmpty {
            pricingReportCommitted = await commitPricingReportWithRetry(
                id: session.id,
                accessToken: session.accessToken,
                quoteProof: proof
            )
            if pricingReportCommitted {
                session.pendingGeneratorQuoteProof = nil
                guard generation == bookingScopeGeneration else { throw CancellationError() }
                upsert(session)
            }
        }

        if let accountToken, !accountToken.isEmpty,
           let linked = try? await accountService.linkBooking(bookingID: session.id, bookingToken: session.accessToken, token: accountToken) {
            session.pilgrimID = linked.pilgrimID
            session.bookingNumber = linked.bookingNumber
            session.bookingDisplayNumber = linked.bookingDisplayNumber
        }
        // First synchronize only the public generator trace. The confidential
        // supplier-cost report is never accepted from the client anymore.
        let generatorReportResult = await syncGeneratorReportWithRetry(
            id: session.id,
            accessToken: session.accessToken,
            generatorTrace: payload.booking.generatorTrace
        )
        if let operational = generatorReportResult, operational.ok != false,
           operational.trip.bookingID == session.id {
            session.mergeOperationalTrip(operational.trip, statusHistory: operational.statusHistory)
            session.replaceTeam(operational.assignment)
        }

        if let profile = serverProfile, !profile.firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !profile.lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let response = try? await bookingService.syncBookingProfile(
                id: session.id,
                accessToken: session.accessToken,
                profile: profile,
                generatorTrace: generatorReportResult == nil ? payload.booking.generatorTrace : nil
            ), response.ok != false, response.trip.bookingID == session.id {
                session.mergeOperationalTrip(response.trip, statusHistory: response.statusHistory)
                if let assignment = response.assignment { session.replaceTeam(assignment) }
            }
        }

        // Profile sync may have created the Business trip after the first commit
        // attempt. Give the server-owned report one final immediate chance here; a
        // pending proof is also retried by refreshAll if a transient race remains.
        if !pricingReportCommitted,
           let proof = session.pendingGeneratorQuoteProof, !proof.isEmpty {
            pricingReportCommitted = await commitPricingReportWithRetry(
                id: session.id,
                accessToken: session.accessToken,
                quoteProof: proof
            )
        }
        if pricingReportCommitted {
            session.pendingGeneratorQuoteProof = nil
        }
        guard generation == bookingScopeGeneration else { throw CancellationError() }
        upsert(session)
        hotelWrites.insert(session.id)
        defer { if generation == bookingScopeGeneration { hotelWrites.remove(session.id) } }
        if let makkahSelection = session.hotelSelection {
            let result = try? await bookingService.updateHotelSelection(
                id: session.id,
                accessToken: session.accessToken,
                role: .makkah,
                snapshot: makkahSelection
            )
            guard generation == bookingScopeGeneration else { throw CancellationError() }
            if result?.ok == true {
                hotelReceipts[.init(bookingID: session.id, role: .makkah)] = .init(access: session.accessToken, snapshot: makkahSelection)
            }
        }
        if let madinahSelection = session.madinahHotelSelection {
            let result = try? await bookingService.updateHotelSelection(
                id: session.id,
                accessToken: session.accessToken,
                role: .madinah,
                snapshot: madinahSelection
            )
            if generation == bookingScopeGeneration, result?.ok == true {
                hotelReceipts[.init(bookingID: session.id, role: .madinah)] = .init(access: session.accessToken, snapshot: madinahSelection)
            }
        }
        guard generation == bookingScopeGeneration else { throw CancellationError() }
        returnedSession = true
        return session
    }

    /// Adopt the canonical receipt from a verified Business offer acceptance.
    /// The offer endpoint already created the booking; never call create() again.
    func adoptOfferBooking(_ response: BookingCreateResponse) throws -> StoredBookingSession {
        guard let token = response.accessToken?.trimmingCharacters(in: .whitespacesAndNewlines),
              !token.isEmpty else { throw APIError.missingBookingToken }
        let remote = response.booking
        guard !remote.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw APIError.invalidResponse
        }
        if let trip = response.trip, trip.bookingID != remote.id {
            throw APIError.invalidResponse
        }
        // A retried receipt must not replace a different credential or reset a
        // newer locally stored booking. An account-only record can be upgraded
        // with the guest token returned by this verified acceptance.
        if let existing = booking(id: remote.id), !existing.accessToken.isEmpty {
            guard existing.accessToken == token else { throw APIError.invalidResponse }
            return existing
        }
        let existing = booking(id: remote.id)
        let profile = remote.pilgrimProfile
        var session = StoredBookingSession(
            id: remote.id,
            accessToken: token,
            booking: remote,
            travelerName: profile?.displayName ?? existing?.travelerName,
            telegram: profile?.telegram ?? existing?.telegram,
            whatsapp: profile?.whatsapp ?? existing?.whatsapp,
            outboundFlight: existing?.outboundFlight,
            inboundFlight: existing?.inboundFlight,
            hotelSelection: remote.hotelSelection ?? existing?.hotelSelection,
            madinahHotelSelection: remote.madinahHotelSelection ?? existing?.madinahHotelSelection,
            guide: existing?.guide, driver: existing?.driver, agency: existing?.agency
        )
        if let existing {
            session.transferVehicle = existing.transferVehicle
            session.ziyaratMakkahOverride = existing.ziyaratMakkahOverride
            session.ziyaratMadinahOverride = existing.ziyaratMadinahOverride
            session.esimOverride = existing.esimOverride
            session.pendingChangeConfirmation = existing.pendingChangeConfirmation
            session.operationStatus = existing.operationStatus
            session.pilgrimID = existing.pilgrimID
            session.bookingNumber = existing.bookingNumber
            session.bookingDisplayNumber = existing.bookingDisplayNumber
            session.availabilityStartedAt = existing.availabilityStartedAt
            session.availabilityDeadlineAt = existing.availabilityDeadlineAt
            session.priceLockStartedAt = existing.priceLockStartedAt
            session.priceLockExpiresAt = existing.priceLockExpiresAt
            session.paymentReceivedAt = existing.paymentReceivedAt
            session.paymentConfirmationDeadlineAt = existing.paymentConfirmationDeadlineAt
            session.documentsStartedAt = existing.documentsStartedAt
            session.documentsDeadlineAt = existing.documentsDeadlineAt
            session.statusHistory = existing.statusHistory
            session.pendingGeneratorQuoteProof = existing.pendingGeneratorQuoteProof
            session.verifiedBookingEmail = existing.verifiedBookingEmail
            session.verifiedBookingPhone = existing.verifiedBookingPhone
        }
        if let trip = response.trip {
            session.mergeOperationalTrip(trip)
        }
        upsert(session)
        return session
    }

    private func syncGeneratorReportWithRetry(
        id: String,
        accessToken: String,
        generatorTrace: BookingGeneratorTrace?
    ) async -> ClientTripResponse? {
        guard generatorTrace != nil else { return nil }
        let retryDelaysMilliseconds = [0, 350, 900, 1_800]
        for (index, delayMilliseconds) in retryDelaysMilliseconds.enumerated() {
            if delayMilliseconds > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delayMilliseconds) * 1_000_000)
            }
            do {
                return try await bookingService.syncGeneratorReport(
                    id: id,
                    accessToken: accessToken,
                    generatorTrace: generatorTrace
                )
            } catch {
                if index == retryDelaysMilliseconds.count - 1 {
                    #if DEBUG
                    print("[BookingStore] generator trace sync failed after retries: \(error)")
                    #endif
                }
            }
        }
        return nil
    }

    private func commitPricingReportWithRetry(
        id: String,
        accessToken: String,
        quoteProof: String
    ) async -> Bool {
        let retryDelaysMilliseconds = [0, 350, 900, 1_800]
        for (index, delayMilliseconds) in retryDelaysMilliseconds.enumerated() {
            if delayMilliseconds > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delayMilliseconds) * 1_000_000)
            }
            guard !Task.isCancelled else { return false }
            do {
                try await packageEngine.commitPricingReport(
                    bookingID: id,
                    bookingToken: accessToken,
                    quoteProof: quoteProof
                )
                return true
            } catch {
                if index == retryDelaysMilliseconds.count - 1 {
                    #if DEBUG
                    print("[BookingStore] server pricing report commit failed after retries: \(error)")
                    #endif
                }
            }
        }
        return false
    }

    /// Reconcile a committed booking without issuing another create request.
    func resolveBookingIdentity(_ saved: StoredBookingSession) async throws -> StoredBookingSession {
        guard var session = booking(id: saved.id) else { throw APIError.missingBookingToken }
        let generation = bookingScopeGeneration
        if session.hasServerIdentity { return session }
        let operational = try await bookingService.fetchOperationalTrip(
            id: session.id, headers: ["x-booking-token": session.accessToken]
        )
        guard canMergeJourneyResponse(session, generation: generation) else { throw CancellationError() }
        guard operational.ok != false, operational.trip.bookingID == session.id else { throw BookingStoreError.identityPending }
        session.mergeOperationalTrip(operational.trip, statusHistory: operational.statusHistory)
        session.replaceTeam(operational.assignment)
        upsert(session)
        guard session.hasServerIdentity else { throw BookingStoreError.identityPending }
        return session
    }

    /// Refresh only the booking visible on the creation screen, without creating or syncing profiles.
    func refreshCreatedBookingStatus(id: String) async {
        guard let initial = booking(id: id), !initial.accessToken.isEmpty else { return }
        let generation = bookingScopeGeneration
        guard let response = try? await bookingService.fetchOperationalTrip(
            id: id, headers: ["x-booking-token": initial.accessToken]
        ), response.ok != false, response.trip.bookingID == id,
            canMergeJourneyResponse(initial, generation: generation),
            var current = booking(id: id) else { return }
        current.mergeOperationalTrip(response.trip, statusHistory: response.statusHistory)
        current.replaceTeam(response.assignment)
        if current != booking(id: id) { upsert(current) }
        journeyVerifiedAt[id] = Date()
    }

    func loadTravelESIMs(for bookingID: String) async throws {
        guard let session = booking(id: bookingID) else { throw APIError.missingBookingToken }
        let generation = bookingScopeGeneration
        var headers: [String: String] = [:]
        if !session.accessToken.isEmpty { headers["x-booking-token"] = session.accessToken }
        if let accountToken, !accountToken.isEmpty { headers["Authorization"] = "Bearer " + accountToken }
        guard !headers.isEmpty else { throw APIError.missingBookingToken }
        let response = try await bookingService.fetchOperationalTrip(id: bookingID, headers: headers)
        guard generation == bookingScopeGeneration, booking(id: bookingID)?.accessToken == session.accessToken,
              response.trip.bookingID == bookingID else { throw CancellationError() }
        travelESIMCache[bookingID] = response.esims ?? []
    }

    func travelESIMProfiles(for bookingID: String) -> [ClientESIMProfile] {
        guard booking(id: bookingID) != nil else { return [] }
        return travelESIMCache[bookingID] ?? []
    }

    /// A pull or bootstrap includes discovery of new account trips. A foreground
    /// reconciliation is read-only. Polls never hydrate hotels or re-submit data.
    private enum JourneyRefreshKind {
        case poll, reconcile, full, trips
        var includesAccount: Bool { self == .reconcile || self == .trips }
        var isFull: Bool { self == .full || self == .trips }
        func covers(_ other: Self) -> Bool {
            (!other.includesAccount || includesAccount) && (!other.isFull || isFull)
        }
    }

    func refreshAll() async { await runJourneyRefresh(.full) }
    func refreshTrips() async { await runJourneyRefresh(.trips) }
    func refreshJourneyStatuses(restoringAccount: Bool = false) async {
        await runJourneyRefresh(restoringAccount ? .reconcile : .poll)
    }

    private func runJourneyRefresh(_ kind: JourneyRefreshKind) async {
        #if IUMRAH_AI_PILOT
        // The full path can sync profiles. Only status reads are part of this pilot.
        guard let expiry = pilotGuestDeadline else { return }
        guard expiry > Date() else { clearPilotGuest(); return }
        if kind != .poll { await runJourneyRefresh(.poll); return }
        #endif
        let generation = bookingScopeGeneration
        if let running = journeyRefreshTask {
            let covered = journeyRefreshKind.covers(kind)
            await running.value
            guard !covered, !Task.isCancelled, generation == bookingScopeGeneration else { return }
            await runJourneyRefresh(kind)
            return
        }
        guard !Task.isCancelled else { return }
        if kind == .poll, !journeyScopedSessions.contains(where: needsStatusPoll) { return }
        let id = UUID()
        journeyRefreshID = id
        journeyRefreshKind = kind
        journeySyncState = .loading
        let task = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled, generation == self.bookingScopeGeneration else { return }
            defer {
                if self.journeyRefreshID == id {
                    self.journeyRefreshTask = nil
                    self.journeyRefreshID = nil
                }
            }
            var restored = AccountRestoreResult()
            if kind.includesAccount, let token = self.accountToken {
                restored = await self.restoreAccountTripDetails(token: token)
                guard !Task.isCancelled, generation == self.bookingScopeGeneration else { return }
            }
            if kind.isFull { await self.performFullRefresh(restored: restored) }
            else { await self.performJourneyStatusRefresh(restored: restored, polling: kind == .poll) }
        }
        journeyRefreshTask = task
        await task.value
    }

    private func needsStatusPoll(_ session: StoredBookingSession) -> Bool {
        let status = session.journeyCandidate.status
        if case .unknown = status { return true }
        return status.isActive
    }

    private func canMergeJourneyResponse(_ initial: StoredBookingSession, generation: UUID) -> Bool {
        guard !Task.isCancelled, generation == bookingScopeGeneration,
              let current = booking(id: initial.id), current.accessToken == initial.accessToken else { return false }
        // Discard an in-flight response if a mutation or another authoritative
        // restore has already updated the same booking's status snapshot.
        return current.booking == initial.booking && current.operationStatus == initial.operationStatus
            && current.statusHistory == initial.statusHistory
            && current.guide == initial.guide && current.driver == initial.driver && current.agency == initial.agency
    }

    /// Account recovery and ongoing status checks use the same authorization and
    /// mutation guards. Only a newly discovered account trip may create a row.
    private func fetchAccountDetail(id: String, token: String, generation: UUID,
                                    previous: StoredBookingSession?) async throws {
        let detail = try await accountService.tripDetail(bookingID: id, token: token)
        guard !Task.isCancelled, generation == bookingScopeGeneration, accountToken == token else { throw CancellationError() }
        guard detail.ok, detail.booking.id == id, detail.trip.bookingID == id else { throw APIError.invalidResponse }
        if let previous {
            guard canMergeJourneyResponse(previous, generation: generation) else { throw CancellationError() }
        } else if booking(id: id) != nil {
            throw CancellationError()
        }
        let trip = ClientTripResponse(ok: true, trip: detail.trip, assignment: detail.assignment,
                                      esims: detail.esims, statusHistory: detail.statusHistory)
        mergeRemoteBooking(detail.booking, operational: trip, bookingID: id, inserting: previous == nil)
        if !journeyAccountVerifiedIDs.contains(id) { journeyAccountVerifiedIDs.insert(id) }
        journeyVerifiedAt[id] = Date()
    }

    private func performJourneyStatusRefresh(restored: AccountRestoreResult, polling: Bool) async {
        let generation = bookingScopeGeneration
        var successes = restored.merged.count
        var failures = 0
        for initial in journeyScopedSessions {
            if restored.merged.contains(initial.id) || (polling && !needsStatusPoll(initial)) { continue }
            if restored.attempted.contains(initial.id), initial.accessToken.isEmpty { failures += 1; continue }
            guard !Task.isCancelled, generation == bookingScopeGeneration else { return }
            do {
                let response: ClientTripResponse
                if !initial.accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    do {
                        response = try await bookingService.fetchOperationalTrip(id: initial.id, headers: ["x-booking-token": initial.accessToken])
                    } catch {
                        guard let accountToken, isAuthorizationFailure(error), generation == bookingScopeGeneration,
                              !restored.attempted.contains(initial.id) else { throw error }
                        try await fetchAccountDetail(id: initial.id, token: accountToken, generation: generation, previous: initial)
                        successes += 1
                        continue
                    }
                } else if let accountToken {
                    try await fetchAccountDetail(id: initial.id, token: accountToken, generation: generation, previous: initial)
                    successes += 1
                    continue
                } else { failures += 1; continue }
                guard response.ok != false, response.trip.bookingID == initial.id else { throw APIError.invalidResponse }
                #if IUMRAH_AI_PILOT
                guard generation == bookingScopeGeneration, !Task.isCancelled else { return }
                guard response.ok == true, IumrahJourneyBookingStatus(response.trip.status) == .phase(.travel),
                      response.trip.pilgrimID == initial.pilgrimID, response.trip.bookingNumber == initial.bookingNumber
                else { clearPilotGuest(); return }
                #endif
                guard canMergeJourneyResponse(initial, generation: generation), let index = sessions.firstIndex(where: { $0.id == initial.id }) else { failures += 1; continue }
                var updated = sessions[index]
                updated.mergeOperationalTrip(response.trip, statusHistory: response.statusHistory)
                updated.replaceTeam(response.assignment)
                if updated != sessions[index] { sessions[index] = updated }
                journeyVerifiedAt[initial.id] = Date(); successes += 1
            } catch {
                #if IUMRAH_AI_PILOT
                if generation == bookingScopeGeneration, pilotAccessEnded(error) { clearPilotGuest(); return }
                #endif
                // Network or authorization errors do not turn an existing trip
                // into a new booking, a completed trip, or an empty account.
                failures += 1
            }
        }
        guard !Task.isCancelled, generation == bookingScopeGeneration else { return }
        journeySyncState = failures == 0 ? .current : successes == 0 ? .failed : .partial
        persist()
    }

    private func performFullRefresh(restored: AccountRestoreResult) async {
        let generation = bookingScopeGeneration
        var successes = 0
        var failures = 0
        var staleBookings: [StoredBookingSession] = []
        // Preserve existing guest-proof refresh/report recovery, even if that
        // guest trip is not the signed-in account's presentation context.
        let scopedIDs = Set(journeyScopedSessions.map(\.id))
        let refreshable = sessions.filter { scopedIDs.contains($0.id) || !$0.accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        for session in refreshable {
            guard !Task.isCancelled, generation == bookingScopeGeneration else { return }
            let bookingToken = session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
            do {
                // The account detail endpoint already returned the authoritative
                // booking and trip. Retain pending guest-proof work below.
                if restored.merged.contains(session.id) {
                    successes += 1
                    if !bookingToken.isEmpty, let profile = missingProfile(for: session, booking: session.booking),
                       let result = try? await bookingService.syncBookingProfile(id: session.id, accessToken: bookingToken, profile: profile),
                       result.ok != false, result.trip.bookingID == session.id,
                       canMergeJourneyResponse(session, generation: generation) {
                        mergeRemoteBooking(session.booking, operational: result, bookingID: session.id)
                    }
                } else if !bookingToken.isEmpty {
                    do {
                        let booking = try await bookingService.fetchBooking(id: session.id, accessToken: bookingToken)
                        guard booking.id == session.id, canMergeJourneyResponse(session, generation: generation) else { failures += 1; continue }
                        var operational: ClientTripResponse?
                        if let profile = missingProfile(for: session, booking: booking) {
                            operational = try? await bookingService.syncBookingProfile(
                                id: session.id,
                                accessToken: bookingToken,
                                profile: profile
                            )
                        }
                        guard !Task.isCancelled, generation == bookingScopeGeneration else { return }
                        if operational == nil {
                            operational = try? await bookingService.fetchOperationalTrip(
                                id: session.id,
                                headers: ["x-booking-token": bookingToken]
                            )
                        }
                        guard canMergeJourneyResponse(session, generation: generation) else { failures += 1; continue }
                        if let result = operational, result.ok == false || result.trip.bookingID != session.id { operational = nil }
                        mergeRemoteBooking(booking, operational: operational, bookingID: session.id)
                        if operational != nil || session.operationStatus == nil {
                            journeyVerifiedAt[session.id] = Date(); successes += 1
                        } else { failures += 1 }
                    } catch {
                        // Booking proofs are intentionally short-lived. A stale proof must not
                        // freeze the status page when the same booking already belongs to the
                        // authenticated permanent iumrah account. Fall back only for auth
                        // failures; real missing-booking responses still go through cleanup.
                        guard let accountToken, !accountToken.isEmpty, generation == bookingScopeGeneration,
                              !restored.attempted.contains(session.id), isAuthorizationFailure(error) else { throw error }
                        try await fetchAccountDetail(id: session.id, token: accountToken, generation: generation, previous: session)
                        successes += 1
                    }
                } else if let accountToken, !accountToken.isEmpty {
                    guard !restored.attempted.contains(session.id) else { failures += 1; continue }
                    try await fetchAccountDetail(id: session.id, token: accountToken, generation: generation, previous: session)
                    successes += 1
                }

                guard !Task.isCancelled, generation == bookingScopeGeneration else { return }
                if !bookingToken.isEmpty,
                   let pendingProof = session.pendingGeneratorQuoteProof,
                   !pendingProof.isEmpty,
                   await commitPricingReportWithRetry(id: session.id, accessToken: bookingToken, quoteProof: pendingProof),
                   let index = sessions.firstIndex(where: { $0.id == session.id }) {
                    if generation == bookingScopeGeneration, sessions[index].accessToken == session.accessToken {
                        sessions[index].pendingGeneratorQuoteProof = nil
                    }
                }

                guard !Task.isCancelled, generation == bookingScopeGeneration else { return }
                if let current = booking(id: session.id) {
                    await hydrateHotelSelectionIfNeeded(bookingID: session.id, role: .makkah)
                    if !Task.isCancelled, generation == bookingScopeGeneration, current.booking.input.includeMadinah {
                        await hydrateHotelSelectionIfNeeded(bookingID: session.id, role: .madinah)
                    }
                }
            } catch APIError.status(let code) where code == 404 || code == 410 {
                if canMergeJourneyResponse(session, generation: generation) { staleBookings.append(session) }
                failures += 1
            } catch APIError.server(let code, let message) where isRemoteMissing(code: code, message: message) {
                if canMergeJourneyResponse(session, generation: generation) { staleBookings.append(session) }
                failures += 1
            } catch {
                failures += 1
                continue
            }
        }

        guard !Task.isCancelled, generation == bookingScopeGeneration else { return }
        for stale in staleBookings where canMergeJourneyResponse(stale, generation: generation) {
            purgeLocalBooking(id: stale.id)
        }
        journeySyncState = failures == 0 ? .current : successes == 0 ? .failed : .partial
        persist()
    }

    func setAccountToken(_ token: String?, owner: String? = nil) {
        let next = token?.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextOwner = next?.isEmpty == false ? owner : nil
        let ownerChanged = careAccountOwner != nextOwner
        let hadOwner = careAccountOwner != nil
        // Capture the old namespace before replacing its owner. Preserve personal notes on same-owner token rotation.
        if ownerChanged || (accountToken != nil && next == nil) {
            for trip in sessions { if let scope = travelStorageScope(trip) { IumrahTravelWalletVault.revoke(scope: scope) } }
        }
        if ownerChanged { careAccountOwner = nextOwner }
        if next != accountToken || (ownerChanged && hadOwner) {
            #if IUMRAH_AI_PILOT
            clearPilotGuest()
            #endif
            resetJourneyScope()
            accountTripsRestoreState = .notRequested
            itineraryObservedAt.removeAll(); itineraryOffline.removeAll(); travelPersonalEvents.removeAll(); travelSelections.removeAll(); travelContext.removeAll(); travelContextObservedAt.removeAll(); travelOperationalResults.removeAll(); itineraryDenied.removeAll()
            for request in itineraryRequests.values { request.task.cancel() }
            itineraryRequests.removeAll()
            itineraryScopes.removeAll()
            hotelReceipts.removeAll()
            hotelWrites.removeAll()
            itineraries.removeAll()
            bookingScopeGeneration = UUID()
            for request in checkoutRequests.values { request.task.cancel() }
            checkoutRequests.removeAll()
            checkoutCache.removeAll()
            travelESIMCache.removeAll()
            if accountToken != nil {
                sessions.removeAll()
                itineraries.removeAll()
                pushRegistrationReady = nil
                pushRegistrationError = nil
                UserDefaults.standard.removeObject(forKey: legacyStorageKey)
                persist()
            }
            chatAuthGeneration = UUID()
            for task in chatLoads.values { task.cancel() }
            chatLoads.removeAll()
            chats.removeAll()
            chatCursors.removeAll()
            chatScopeVersions.removeAll()
            chatCacheKeys.removeAll()
            // Disk caches are credential-scoped; remove on account transition to avoid retaining private chat history.
            if accountToken != nil { try? FileManager.default.removeItem(at: chatCacheDirectory) }
        }
        if accountToken != next { accountToken = next }
        reconcileJourneySelection()
    }

    func restoreAccountTrips(token: String) async {
        _ = await restoreAccountTripDetails(token: token)
    }

    func hasVerifiedAccountTrip(_ id: String) -> Bool {
        journeyAccountVerifiedIDs.contains(id)
    }

    /// Track attempts as well as successes. A failed detail stays eligible for
    /// retry on the next cycle without repeating the same GET in this cycle.
    private func restoreAccountTripDetails(token: String) async -> AccountRestoreResult {
        guard accountToken == token, !Task.isCancelled else { return .init() }
        if let running = accountRestoreTask { return await running.value }
        let id = UUID()
        accountRestoreID = id
        let task = Task<AccountRestoreResult, Never> { @MainActor [weak self] in
            guard let self, !Task.isCancelled else { return .init() }
            defer {
                if self.accountRestoreID == id { self.accountRestoreTask = nil; self.accountRestoreID = nil }
            }
            return await self.performAccountTripsRestore(token: token)
        }
        accountRestoreTask = task
        return await task.value
    }

    private func performAccountTripsRestore(token: String) async -> AccountRestoreResult {
        guard accountToken == token else { return .init() }
        let generation = bookingScopeGeneration
        accountTripsRestoreState = .loading
        guard let trips = try? await accountService.trips(token: token) else {
            // A transient network failure must not masquerade as "no bookings".
            if !Task.isCancelled && generation == bookingScopeGeneration && accountToken == token && accountTripsRestoreState != .loaded {
                accountTripsRestoreState = .failed
            }
            return .init()
        }
        guard !Task.isCancelled, generation == bookingScopeGeneration, accountToken == token else { return .init() }
        // The account list is authenticated. Exclude account-only cache entries
        // not returned from journey presentation, but never delete a trip solely
        // because a list response omitted it.
        journeyAccountVerifiedIDs = Set(trips.map(\.bookingID))
        journeyAccountListLoaded = true
        reconcileJourneySelection()
        var failedTripDetails = false
        var restored = AccountRestoreResult()
        for trip in trips {
            guard restored.attempted.insert(trip.bookingID).inserted else { continue }
            guard !Task.isCancelled, generation == bookingScopeGeneration, accountToken == token else { return .init() }
            do {
                try await fetchAccountDetail(id: trip.bookingID, token: token, generation: generation,
                                             previous: booking(id: trip.bookingID))
                restored.merged.insert(trip.bookingID)
            } catch {
                failedTripDetails = true
            }
        }
        guard !Task.isCancelled, generation == bookingScopeGeneration, accountToken == token else { return .init() }
        let sorted = sessions.sorted { $0.booking.createdAt > $1.booking.createdAt }
        if sessions != sorted { sessions = sorted }
        accountTripsRestoreState = failedTripDetails ? .failed : .loaded
        reconcileJourneySelection()
        persist()
        return restored
    }

    func recordVerifiedContact(id: String, email: String?, phone: String?) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        if let email { sessions[index].verifiedBookingEmail = email }
        if let phone { sessions[index].verifiedBookingPhone = phone }
        persist()
    }

    // Only called after the server has authorized the link using BOTH proofs.
    func adoptVerifiedBooking(_ original: StoredBookingSession, link: IumrahAccountLinkBookingResponse) {
        var session = booking(id: original.id) ?? original
        session.pilgrimID = link.pilgrimID
        session.bookingNumber = link.bookingNumber ?? session.bookingNumber
        session.bookingDisplayNumber = link.bookingDisplayNumber ?? session.bookingDisplayNumber
        if link.ok, IumrahSeamlessBookingPolicy.sameIdentity(link.pilgrimID, careAccountOwner) {
            journeyAccountVerifiedIDs.insert(session.id)
        }
        upsert(session)
    }

    func applyCanonicalLink(_ value: IumrahAccountLinkBookingResponse, to bookingID: String) {
        guard let index = sessions.firstIndex(where: { $0.id == bookingID }) else { return }
        guard value.ok else { return }
        if IumrahSeamlessBookingPolicy.sameIdentity(value.pilgrimID, careAccountOwner) {
            journeyAccountVerifiedIDs.insert(bookingID)
        }
        var updated = sessions[index]
        updated.pilgrimID = value.pilgrimID
        updated.bookingNumber = value.bookingNumber ?? updated.bookingNumber
        updated.bookingDisplayNumber = value.bookingDisplayNumber ?? updated.bookingDisplayNumber
        if updated != sessions[index] { sessions[index] = updated; persist() }
    }

    private func mergeRemoteBooking(_ booking: RemoteBooking, operational: ClientTripResponse?,
                                    bookingID: String, inserting: Bool = false) {
        let index = sessions.firstIndex(where: { $0.id == bookingID })
        var updated: StoredBookingSession
        if let index {
            updated = sessions[index]
        } else if inserting {
            updated = StoredBookingSession(id: bookingID, accessToken: "", booking: booking, travelerName: nil,
                                           telegram: nil, whatsapp: nil, outboundFlight: nil, inboundFlight: nil,
                                           hotelSelection: booking.hotelSelection, madinahHotelSelection: booking.madinahHotelSelection)
        } else {
            return
        }
        updated.booking = booking
        if let trip = operational?.trip { updated.mergeOperationalTrip(trip, statusHistory: operational?.statusHistory) }
        if let operational { updated.replaceTeam(operational.assignment) }
        if let profile = booking.pilgrimProfile {
            if !profile.displayName.isEmpty { updated.travelerName = profile.displayName }
            updated.telegram = profile.telegram
            updated.whatsapp = profile.whatsapp
        }
        mergeRemoteHotelSelection(booking.hotelSelection, into: &updated.hotelSelection)
        mergeRemoteHotelSelection(booking.madinahHotelSelection, into: &updated.madinahHotelSelection)
        if let customization = booking.customization {
            updated.ziyaratMakkahOverride = customization.ziyaratMakkah
            updated.ziyaratMadinahOverride = customization.ziyaratMadinah
            updated.esimOverride = customization.esim
        }
        if let index {
            if updated != sessions[index] { sessions[index] = updated }
        } else {
            sessions.append(updated)
        }
    }

    func booking(id: String) -> StoredBookingSession? {
        sessions.first(where: { $0.id == id })
    }

    private func hydrateHotelSelectionIfNeeded(bookingID: String, role: HotelSelectionRole) async {
        guard let current = booking(id: bookingID) else { return }
        let generation = bookingScopeGeneration
        let existing = role == .madinah ? current.madinahHotelSelection : current.hotelSelection
        guard existing == nil else { return }

        let rawName = role == .madinah ? current.booking.hotelNames.madinah : current.booking.hotelNames.makkah
        let targetName = normalizedHotelName(rawName)
        guard !targetName.isEmpty else { return }

        let city = role == .madinah ? "Madinah" : "Makkah"
        guard let hotels = try? await hotelCatalogService.listHotels(city: city),
              let hotel = hotels.first(where: { normalizedHotelName($0.name) == targetName }),
              !Task.isCancelled, generation == bookingScopeGeneration,
              let index = sessions.firstIndex(where: { $0.id == bookingID && $0.accessToken == current.accessToken }),
              (role == .madinah ? sessions[index].madinahHotelSelection : sessions[index].hotelSelection) == nil,
              (role == .madinah ? sessions[index].booking.hotelNames.madinah : sessions[index].booking.hotelNames.makkah) == rawName else { return }

        let snapshot = BookingHotelSelectionSnapshot(hotel: hotel, room: nil, roomCategory: nil)
        if role == .madinah {
            sessions[index].madinahHotelSelection = snapshot
        } else {
            sessions[index].hotelSelection = snapshot
        }
    }

    private func normalizedHotelName(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func travelStorageScope(_ session: StoredBookingSession) -> String? {
        #if IUMRAH_AI_PILOT
        if pilotGuestDeadline != nil { return nil }
        #endif
        let proof = session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard session.hasServerIdentity, !proof.isEmpty || accountToken != nil else { return nil }
        // No credential is stored in plaintext; the namespace differs from the document vault.
        // Account identity and booking proof both participate in the scope.
        return IumrahTravelWalletVault.scope(account: (careAccountOwner ?? accountToken ?? "guest") + "|" + proof, booking: "travel-programme:" + session.id)
    }
    func travelSelection(id: String) -> IumrahTravelSelection? { travelSelections[id] }
    func setTravelSelection(id: String, stage: IumrahTripMoment?, city: IumrahTravelCity?) {
        guard !journeySnapshot.presentation.isPreview, journeyScopedSessions.contains(where: { $0.id == id && $0.journeyCandidate.status.phase == .travel }) else { return }
        travelSelections[id] = .init(stage: stage, city: city, updatedAt: .now)
    }
    /// Never use a stale offline programme to enqueue new confirmed-service reminders.
    var reminderItineraries: [String: [BookingItineraryItem]] {
        let now = Date()
        var result: [String: [BookingItineraryItem]] = [:]
        for (id, items) in itineraries {
            guard !itineraryOffline.contains(id), let observed = itineraryObservedAt[id], (0...600).contains(now.timeIntervalSince(observed)),
                  let trip = journeyScopedSessions.first(where: { $0.id == id }) else { continue }
            let facts = IumrahJourneyFlight.all(trip).compactMap { flight -> IumrahTravelFlightFact? in
                guard let departure = flight.departureDate else { return nil }
                let value = travelOperationalResults[id]?[flight.id], detail = value?.detail
                return .init(outbound: flight.outbound, scheduledDeparture: departure, scheduledArrival: flight.arrivalDate,
                             expectedArrival: IumrahFlightIntelligencePolicy.date(detail?.arrivalActualUTC ?? detail?.arrivalActual ?? detail?.arrivalEstimatedUTC ?? detail?.arrivalRevised), status: detail?.status,
                             fresh: value.map { IumrahFlightIntelligencePolicy.isFresh($0, now: now) } ?? false, destination: flight.leg.destination)
            }
            let conflicts = IumrahTravelContextPolicy.conflicts(events: items.map(\.travelEvent), flights: facts)
            result[id] = items.filter { !conflicts.contains($0.id) }
        }
        return result
    }
    func recordTravelFlight(id: String, flightID: String, result: IumrahFlightDetailResult) {
        guard !journeySnapshot.presentation.isPreview, journeySnapshot.operationalBookingID == id, journeySnapshot.actualPhase == .travel else { return }
        travelOperationalResults[id, default: [:]][flightID] = result
    }
    func publishTravelContext(id: String, value: IumrahTravelContext) {
        guard !journeySnapshot.presentation.isPreview, journeySnapshot.operationalBookingID == id, journeySnapshot.actualPhase == .travel else { return }
        travelContextObservedAt[id] = .now
        if travelContext[id] != value { travelContext[id] = value }
    }
    func currentTravelContext(id: String, now: Date = .now) -> IumrahTravelContext? {
        guard !journeySnapshot.presentation.isPreview, journeySnapshot.operationalBookingID == id, journeySnapshot.actualPhase == .travel,
              let observed = travelContextObservedAt[id], (0...600).contains(now.timeIntervalSince(observed)) else { return nil }
        return travelContext[id]
    }
    func loadTravelPersonal(id: String) throws {
        guard !itineraryDenied.contains(id), !journeySnapshot.presentation.isPreview, let trip = journeyScopedSessions.first(where: { $0.id == id }), let scope = travelStorageScope(trip), travelPersonalEvents[id] == nil else { return }
        travelPersonalEvents[id] = try IumrahTravelWalletVault.travelPersonal(scope: scope)
    }
    func saveTravelPersonal(id: String, entries: [IumrahTravelPersonalEvent]) throws {
        guard !itineraryDenied.contains(id), !journeySnapshot.presentation.isPreview, let trip = journeyScopedSessions.first(where: { $0.id == id && $0.journeyCandidate.status.phase == .travel }), let scope = travelStorageScope(trip) else { throw IumrahTravelWalletVault.Failure.unavailable }
        try IumrahTravelWalletVault.saveTravelPersonal(entries, scope: scope)
        travelPersonalEvents[id] = entries
    }

    private func itineraryScope(for session: StoredBookingSession, language: AppSettingsStore.Language) -> ItineraryScope {
        ItineraryScope(accountGeneration: bookingScopeGeneration, accessToken: session.accessToken,
            status: session.effectiveStatus, language: language, startDate: session.booking.input.startDate,
            endDate: session.booking.input.endDate)
    }

    func cachedItinerary(for id: String, language: AppSettingsStore.Language) -> [BookingItineraryItem]? {
        guard let session = booking(id: id), !itineraryDenied.contains(id),
              itineraryScopes[id] == itineraryScope(for: session, language: language) else { return nil }
        return itineraries[id]
    }

    /// A single memory snapshot per booking. A manual refresh bypasses the snapshot,
    /// but still joins an ongoing read of that same authenticated programme.
    func loadItinerary(for bookingID: String, language: AppSettingsStore.Language, force: Bool = true) async throws -> [BookingItineraryItem] {
        guard !Task.isCancelled else { throw CancellationError() }
        guard let session = booking(id: bookingID) else { throw APIError.missingBookingToken }
        let context = itineraryScope(for: session, language: language)
        if let current = itineraryRequests[bookingID], current.scope == context {
            return try await current.task.value
        }
        if !force, let cached = cachedItinerary(for: bookingID, language: language) { return cached }
        itineraryRequests[bookingID]?.task.cancel()
        let request = UUID()
        let task = Task { @MainActor [weak self] () throws -> [BookingItineraryItem] in
            guard let self, !Task.isCancelled else { throw CancellationError() }
            defer {
                if self.itineraryRequests[bookingID]?.id == request { self.itineraryRequests[bookingID] = nil }
            }
            return try await self.fetchItinerary(session, context: context, request: request)
        }
        itineraryRequests[bookingID] = ItineraryRequest(id: request, scope: context, task: task)
        return try await task.value
    }

    private func fetchItinerary(_ session: StoredBookingSession, context: ItineraryScope, request: UUID) async throws -> [BookingItineraryItem] {
        let bookingID = session.id
        let language = context.language
        let scope = travelStorageScope(session)
        func isCurrent() -> Bool {
            guard !Task.isCancelled, itineraryRequests[bookingID]?.id == request,
                  let current = booking(id: bookingID) else { return false }
            return itineraryScope(for: current, language: language) == context
        }
        guard isCurrent() else { throw CancellationError() }
        do {
            let (items, _) = try await performWithClientAuthorization(for: session) { headers in
                try await bookingService.fetchItinerary(id: bookingID, headers: headers, language: language)
            }
            guard isCurrent() else { throw CancellationError() }
            let scoped = items.filter { $0.bookingID == bookingID }
            guard scoped.count == items.count else { throw APIError.invalidResponse }
            itineraryScopes[bookingID] = context
            itineraries[bookingID] = scoped; itineraryObservedAt[bookingID] = .now; itineraryOffline.remove(bookingID); itineraryDenied.remove(bookingID)
            if let scope, session.journeyCandidate.status.phase == .travel, language == .russian {
                try? IumrahTravelWalletVault.saveTravelSnapshot(.init(items: scoped, observedAt: .now), scope: scope)
            }
            return scoped
        } catch {
            guard isCurrent() else { throw CancellationError() }
            let denied: Bool
            switch error as? APIError {
            case .status(let code)?, .server(let code, _)?: denied = [401,403,404,410].contains(code) || isAuthorizationFailure(error)
            case .missingBookingToken?: denied = true
            default: denied = isAuthorizationFailure(error)
            }
            if denied {
                #if IUMRAH_AI_PILOT
                if pilotGuestDeadline != nil { clearPilotGuest(); throw error }
                #endif
                itineraryDenied.insert(bookingID)
                itineraryScopes[bookingID] = nil
                itineraries[bookingID] = nil; itineraryObservedAt[bookingID] = nil; itineraryOffline.remove(bookingID); travelContext[bookingID] = nil; travelContextObservedAt[bookingID] = nil; travelOperationalResults[bookingID] = nil; travelSelections[bookingID] = nil; travelPersonalEvents[bookingID] = nil
                if let scope { IumrahTravelWalletVault.revoke(scope: scope) }
            } else {
                itineraryOffline.insert(bookingID)
                if !itineraryDenied.contains(bookingID), cachedItinerary(for: bookingID, language: language) == nil, language == .russian, let scope, let snapshot = try? IumrahTravelWalletVault.travelSnapshot(scope: scope), snapshot.items.allSatisfy({ $0.bookingID == bookingID }) {
                    itineraryScopes[bookingID] = context
                    itineraries[bookingID] = snapshot.items; itineraryObservedAt[bookingID] = snapshot.observedAt
                }
            }
            throw error
        }
    }

    private struct ChatCacheSnapshot: Codable {
        let cursor: String
        let messages: [ChatMessage]
        let scopeVersion: String?
    }

    private var chatCacheDirectory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("iumrah-care-private-v1", isDirectory: true)
    }

    private func careHeaders(for bookingID: String) -> [String: String]? {
        #if IUMRAH_AI_PILOT
        guard let deadline = pilotGuestDeadline, deadline > Date(), !hasCareAccount else { return nil }
        #endif
        if bookingID == "account" {
            guard let token = accountToken, !token.isEmpty,
                  sessions.contains(where: { careScope(for: $0) == "account" }) else { return nil }
            return ["Authorization": "Bearer \(token)"]
        }
        guard let session = booking(id: bookingID), careScope(for: session) == bookingID,
              !session.accessToken.isEmpty else { return nil }
        return ["x-booking-token": session.accessToken]
    }

    private func chatCacheKey(for bookingID: String) -> String? {
        guard let headers = careHeaders(for: bookingID), let credential = headers["Authorization"] ?? headers["x-booking-token"] else { return nil }
        return SHA256.hash(data: Data("v28|\(bookingID)|\(credential)".utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func cachedChat(for bookingID: String) -> [ChatMessage] {
        guard let key = chatCacheKey(for: bookingID) else { return [] }
        if chatCacheKeys[bookingID] == key { return chats[bookingID] ?? [] }
        chatCacheKeys[bookingID] = key
        #if IUMRAH_AI_PILOT
        if pilotGuestDeadline != nil { return chats[bookingID] ?? [] }
        #endif
        let url = chatCacheDirectory.appendingPathComponent(key + ".json")
        let snapshot = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(ChatCacheSnapshot.self, from: $0) }
        chatCursors[bookingID] = snapshot?.cursor ?? "0"
        chatScopeVersions[bookingID] = snapshot?.scopeVersion
        chats[bookingID] = snapshot?.messages ?? []
        return snapshot?.messages ?? []
    }

    private func persistChat(_ bookingID: String) {
        #if IUMRAH_AI_PILOT
        if pilotGuestDeadline != nil { return }
        #endif
        guard let key = chatCacheKey(for: bookingID), chatCacheKeys[bookingID] == key,
              let data = try? JSONEncoder().encode(ChatCacheSnapshot(cursor: chatCursors[bookingID] ?? "0", messages: chats[bookingID] ?? [], scopeVersion: chatScopeVersions[bookingID])) else { return }
        do {
            try FileManager.default.createDirectory(at: chatCacheDirectory, withIntermediateDirectories: true)
            try data.write(to: chatCacheDirectory.appendingPathComponent(key + ".json"), options: [.atomic, .completeFileProtection])
        } catch { /* Cache is disposable; authoritative messages remain on the server. */ }
    }

    private func mergeChat(_ incoming: [ChatMessage], for bookingID: String, readIDs: [String] = []) -> [ChatMessage] {
        var byID: [String: ChatMessage] = [:]
        for message in chats[bookingID] ?? [] { byID[message.id] = message }
        for var message in incoming {
            if byID[message.id]?.readByStaff == true { message.readByStaff = true }
            byID[message.id] = message
        }
        for id in readIDs { byID[id]?.readByStaff = true }
        return byID.values.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
    }

    func loadChat(for bookingID: String) async throws -> [ChatMessage] {
        guard let headers = careHeaders(for: bookingID), let key = chatCacheKey(for: bookingID) else { throw APIError.missingBookingToken }
        if let running = chatLoads[bookingID], chatCacheKeys[bookingID] == key { return try await running.value }
        _ = cachedChat(for: bookingID)
        let generation = chatAuthGeneration
        let task = Task { @MainActor in
            // A bounded page loop catches up on large histories without downloading old messages on each open.
            for _ in 0..<20 {
                try Task.checkCancellation()
                let cursor = chatCursors[bookingID] ?? "0"
                let unread = (chats[bookingID] ?? []).filter { $0.senderType == "client" && $0.readByStaff != true }.suffix(80).map(\.id)
                let response = try await chatService.loadChat(bookingID: bookingID, after: cursor, scope: chatScopeVersions[bookingID], unread: unread, headers: headers)
                try Task.checkCancellation()
                guard generation == chatAuthGeneration, chatCacheKeys[bookingID] == key, chatCacheKey(for: bookingID) == key else { throw CancellationError() }
                #if IUMRAH_AI_PILOT
                guard response.ok == true, response.bookingID == bookingID,
                      response.messages.allSatisfy({ $0.bookingID == bookingID })
                else { throw APIError.status(403) }
                #endif
                if response.reset == true {
                    chats[bookingID] = []
                    let files = (try? FileManager.default.contentsOfDirectory(at: chatCacheDirectory, includingPropertiesForKeys: nil)) ?? []
                    for file in files where file.lastPathComponent.hasPrefix(key + "-") { try? FileManager.default.removeItem(at: file) }
                }
                chatScopeVersions[bookingID] = response.scopeVersion
                if !response.messages.isEmpty || !(response.staffReadMessageIDs ?? []).isEmpty {
                    let merged = mergeChat(response.messages, for: bookingID, readIDs: response.staffReadMessageIDs ?? [])
                    if chats[bookingID] != merged { chats[bookingID] = merged }
                }
                chatCursors[bookingID] = response.nextCursor ?? "0"
                if response.reset == true || !response.messages.isEmpty || !(response.staffReadMessageIDs ?? []).isEmpty || cursor != chatCursors[bookingID] { persistChat(bookingID) }
                guard response.hasMore == true, let next = response.nextCursor, next != cursor || response.reset == true else { break }
            }
            return chats[bookingID] ?? []
        }
        chatLoads[bookingID] = task
        defer { if generation == chatAuthGeneration { chatLoads[bookingID] = nil } }
        #if IUMRAH_AI_PILOT
        do { return try await task.value }
        catch {
            if generation == chatAuthGeneration, pilotAccessEnded(error) { clearPilotGuest() }
            throw error
        }
        #else
        return try await task.value
        #endif
    }

    func send(message: String, for bookingID: String, clientMessageID: String = UUID().uuidString) async throws -> ChatMessage {
        #if IUMRAH_AI_PILOT
        throw APIError.status(405)
        #else
        guard let headers = careHeaders(for: bookingID) else { throw APIError.missingBookingToken }
        _ = cachedChat(for: bookingID)
        let generation = chatAuthGeneration
        let created = try await chatService.send(message: message, bookingID: bookingID, clientMessageID: clientMessageID, headers: headers)
        guard generation == chatAuthGeneration, careHeaders(for: bookingID) == headers else { throw CancellationError() }
        chats[bookingID] = mergeChat([created], for: bookingID)
        persistChat(bookingID)
        return created
        #endif
    }

    func sendPhoto(data: Data, for bookingID: String) async throws -> ChatMessage {
        #if IUMRAH_AI_PILOT
        throw APIError.status(405)
        #else
        guard let headers = careHeaders(for: bookingID) else { throw APIError.missingBookingToken }
        _ = cachedChat(for: bookingID)
        let generation = chatAuthGeneration
        let created = try await chatService.sendPhoto(data: data, bookingID: bookingID, headers: headers)
        guard generation == chatAuthGeneration, careHeaders(for: bookingID) == headers else { throw CancellationError() }
        chats[bookingID] = mergeChat([created], for: bookingID)
        persistChat(bookingID)
        return created
        #endif
    }

    func chatAttachmentData(path: String, bookingID: String) async throws -> Data {
        guard let headers = careHeaders(for: bookingID), let key = chatCacheKey(for: bookingID) else { throw APIError.missingBookingToken }
        let generation = chatAuthGeneration
        let pathHash = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined()
        let url = chatCacheDirectory.appendingPathComponent(key + "-" + pathHash + ".media")
        // An old local file is not evidence of current authorization. The
        // mobile endpoint checks membership and tombstones on every read.
        try? FileManager.default.removeItem(at: url)
        let data = try await chatService.loadAttachment(path: path, headers: headers)
        try Task.checkCancellation()
        guard generation == chatAuthGeneration, careHeaders(for: bookingID) == headers else { throw CancellationError() }
        return data
    }

    /// Status, contacts, hotel changes and row order don't change who receives push.
    struct SubscriptionCredential: Hashable {
        private let id: String
        private let proof: String
        private let owner: String?

        init(_ session: StoredBookingSession) {
            id = session.id
            proof = session.accessToken
            owner = session.displayPilgrimID
        }
    }

    private struct PushSyncKey: Equatable {
        let generation: UUID
        let token: String
        let locale: String
        let credentials: Set<SubscriptionCredential>
    }

    private var pushSyncKey: PushSyncKey?
    private var pushSyncTask: Task<Void, Never>?
    private var pushSyncRevision = 0

    func syncPushSubscriptions(deviceToken: String, locale: String) async {
        let token = deviceToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return }
        let key = PushSyncKey(generation: bookingScopeGeneration, token: token, locale: locale,
                              credentials: Set(sessions.map(SubscriptionCredential.init)))
        if pushSyncKey == key, let running = pushSyncTask {
            await running.value
            return
        }
        pushSyncKey = key
        pushSyncRevision &+= 1
        let revision = pushSyncRevision
        let previous = pushSyncTask
        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, self.pushSyncRevision == revision else { return }
            await self.registerBookingPushes(token: token, locale: locale, revision: revision)
        }
        pushSyncTask = task
        await task.value
        if pushSyncRevision == revision {
            pushSyncTask = nil
            pushSyncKey = nil
        }
    }

    private func registerBookingPushes(token: String, locale: String, revision: Int) async {
        let generation = bookingScopeGeneration
        var registeredAny = false
        var observedReady: Bool?
        var firstError: String?

        for session in sessions {
            guard pushSyncRevision == revision, generation == bookingScopeGeneration else { return }
            let candidates = pushHeaderCandidates(for: session)
            guard !candidates.isEmpty else { continue }

            var lastError: Error?
            var registered = false

            for headers in candidates {
                guard pushSyncRevision == revision, generation == bookingScopeGeneration else { return }
                do {
                    let ready = try await clientPushService.register(
                        deviceToken: token,
                        bookingID: session.id,
                        headers: headers,
                        locale: locale
                    )
                    guard pushSyncRevision == revision, generation == bookingScopeGeneration else { return }
                    registeredAny = true
                    registered = true
                    if let ready {
                        observedReady = (observedReady ?? true) && ready
                    }
                    break
                } catch {
                    lastError = error
                }
            }

            if !registered, firstError == nil, let lastError {
                // Prefer the permanent account session for push registration, but retry
                // the legacy booking token so older bookings keep receiving pushes.
                firstError = lastError.localizedDescription
            }
        }

        guard pushSyncRevision == revision, generation == bookingScopeGeneration else { return }
        pushRegistrationReady = registeredAny ? observedReady : nil
        pushRegistrationError = firstError
    }

    // The server can acknowledge a PATCH before the read model contains its
    // hotel snapshot. Reopening a tab must not send that write a second time.
    private struct HotelSelectionKey: Hashable {
        let bookingID: String
        let role: HotelSelectionRole
    }

    private struct HotelSelectionReceipt {
        let access: String
        let snapshot: BookingHotelSelectionSnapshot
    }

    private var hotelReceipts: [HotelSelectionKey: HotelSelectionReceipt] = [:]
    private var hotelWrites: Set<String> = []

    func syncHotelSelectionIfNeeded(bookingID: String) async {
        guard !Task.isCancelled, let session = booking(id: bookingID),
              hotelWrites.insert(bookingID).inserted else { return }
        let generation = bookingScopeGeneration
        defer { if generation == bookingScopeGeneration { hotelWrites.remove(bookingID) } }
        let headers = clientHeaders(for: session)
        guard !headers.isEmpty else { return }

        await syncHotelSelectionIfNeeded(
            bookingID: bookingID,
            role: .makkah,
            local: session.hotelSelection,
            remote: session.booking.hotelSelection,
            headers: headers
        )
        guard !Task.isCancelled, generation == bookingScopeGeneration,
              booking(id: bookingID)?.accessToken == session.accessToken else { return }
        await syncHotelSelectionIfNeeded(
            bookingID: bookingID,
            role: .madinah,
            local: session.madinahHotelSelection,
            remote: session.booking.madinahHotelSelection,
            headers: headers
        )
    }

    func updateHotelSelection(
        bookingID: String,
        role: HotelSelectionRole = .makkah,
        hotel: HotelSummary,
        room: HotelRoom?,
        roomCategory: IumrahRoomCategoryOption? = nil
    ) async throws {
        guard let session = booking(id: bookingID) else { throw APIError.missingBookingToken }
        let headers = clientHeaders(for: session)
        guard !headers.isEmpty else { throw APIError.missingBookingToken }
        let generation = bookingScopeGeneration
        let result = try await bookingService.updateHotelSelection(
            id: bookingID,
            headers: headers,
            role: role,
            hotel: hotel,
            room: room,
            roomCategory: roomCategory
        )
        guard generation == bookingScopeGeneration,
              let index = sessions.firstIndex(where: { $0.id == bookingID && $0.accessToken == session.accessToken }) else { return }
        let snapshot = BookingHotelSelectionSnapshot(hotel: hotel, room: room, roomCategory: roomCategory)
        if result.ok == true {
            hotelReceipts[.init(bookingID: bookingID, role: role)] = .init(access: session.accessToken, snapshot: snapshot)
        }
        if role == .madinah {
            sessions[index].madinahHotelSelection = snapshot
        } else {
            sessions[index].hotelSelection = snapshot
        }
        sessions[index].pendingChangeConfirmation = true
        persist()
    }

    func updateContacts(bookingID: String, telegram: String, whatsapp: String) async throws {
        let generation = bookingScopeGeneration
        guard let session = booking(id: bookingID) else { throw APIError.missingBookingToken }
        let headers = clientHeaders(for: session)
        guard !headers.isEmpty else { throw APIError.missingBookingToken }
        let cleanTelegram = telegram.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanWhatsApp = whatsapp.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = try await bookingService.updateContacts(
            id: bookingID,
            headers: headers,
            telegram: cleanTelegram,
            whatsapp: cleanWhatsApp
        )

        guard generation == bookingScopeGeneration,
              let index = sessions.firstIndex(where: { $0.id == bookingID && $0.accessToken == session.accessToken }) else { return }
        sessions[index].telegram = cleanTelegram
        sessions[index].whatsapp = cleanWhatsApp
        sessions[index].pendingChangeConfirmation = true
        if let profile = identityProfile(remote: sessions[index].booking.pilgrimProfile, session: sessions[index]) {
            let updatedProfile = BookingPilgrimProfile(
                firstName: profile.firstName,
                lastName: profile.lastName,
                telegram: cleanTelegram,
                whatsapp: cleanWhatsApp
            )
            if !session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let response = try? await bookingService.syncBookingProfile(
                id: bookingID,
                accessToken: session.accessToken,
                profile: updatedProfile
            ), response.ok != false, response.trip.bookingID == bookingID,
               canMergeJourneyResponse(session, generation: generation),
               let current = sessions.firstIndex(where: { $0.id == bookingID && $0.accessToken == session.accessToken }) {
                var refreshed = sessions[current]
                refreshed.mergeOperationalTrip(response.trip, statusHistory: response.statusHistory)
                if let assignment = response.assignment { refreshed.replaceTeam(assignment) }
                sessions[current] = refreshed
            }
        }
        persist()
    }

    func updateZiyarat(bookingID: String, makkah: Bool, madinah: Bool) async throws {
        guard let session = booking(id: bookingID) else { throw APIError.missingBookingToken }
        let headers = clientHeaders(for: session)
        guard !headers.isEmpty else { throw APIError.missingBookingToken }
        _ = try await bookingService.updateZiyarat(
            id: bookingID,
            headers: headers,
            makkah: makkah,
            madinah: madinah
        )
        guard let index = sessions.firstIndex(where: { $0.id == bookingID }) else { return }
        sessions[index].ziyaratMakkahOverride = makkah
        sessions[index].ziyaratMadinahOverride = madinah
        sessions[index].pendingChangeConfirmation = true
        persist()
    }


    func updateESIM(bookingID: String, enabled: Bool) async throws {
        guard let session = booking(id: bookingID) else { throw APIError.missingBookingToken }
        let headers = clientHeaders(for: session)
        guard !headers.isEmpty else { throw APIError.missingBookingToken }
        _ = try await bookingService.updateESIM(id: bookingID, headers: headers, enabled: enabled)
        guard let index = sessions.firstIndex(where: { $0.id == bookingID }) else { return }
        sessions[index].esimOverride = enabled
        sessions[index].pendingChangeConfirmation = true
        persist()
    }

    func requestChangeConfirmation(bookingID: String, message: String) async throws {
        _ = try await send(message: message, for: bookingID)
        guard let index = sessions.firstIndex(where: { $0.id == bookingID }) else { return }
        sessions[index].pendingChangeConfirmation = false
        persist()
    }

    private func syncHotelSelectionIfNeeded(
        bookingID: String,
        role: HotelSelectionRole,
        local: BookingHotelSelectionSnapshot?,
        remote: BookingHotelSelectionSnapshot?,
        headers: [String: String]
    ) async {
        guard let local else { return }
        let differs = remote?.hotelId != local.hotelId ||
            remote?.roomId != local.roomId ||
            remote?.roomCategory != local.roomCategory
        let key = HotelSelectionKey(bookingID: bookingID, role: role)
        guard differs, let session = booking(id: bookingID),
              (role == .madinah ? session.madinahHotelSelection : session.hotelSelection) == local else { return }
        if let receipt = hotelReceipts[key], receipt.access == session.accessToken, receipt.snapshot == local { return }
        let generation = bookingScopeGeneration
        do {
            let result = try await bookingService.updateHotelSelection(
                id: bookingID,
                headers: headers,
                role: role,
                snapshot: local
            )
            guard result.ok == true, generation == bookingScopeGeneration,
                  let current = booking(id: bookingID), current.accessToken == session.accessToken,
                  (role == .madinah ? current.madinahHotelSelection : current.hotelSelection) == local else { return }
            hotelReceipts[key] = .init(access: current.accessToken, snapshot: local)
        } catch {
            // Keep the local selection and retry on a later booking-detail refresh.
        }
    }

    func deleteBooking(id: String) async throws {
        guard let session = booking(id: id) else { throw APIError.missingBookingToken }
        let (response, _) = try await performWithClientAuthorization(for: session) { headers in
            try await bookingService.deleteBooking(id: id, headers: headers)
        }
        guard response.ok == true, response.deleted == true else { throw APIError.invalidResponse }
        purgeLocalBooking(id: id)
        persist()
    }

    private func clientHeaderCandidates(for session: StoredBookingSession) -> [[String: String]] {
        var candidates: [[String: String]] = []

        if let accountToken {
            let permanentToken = accountToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if !permanentToken.isEmpty {
                candidates.append(["Authorization": "Bearer \(permanentToken)"])
            }
        }

        let bookingToken = session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !bookingToken.isEmpty {
            candidates.append(["x-booking-token": bookingToken])
        }

        return candidates
    }

    private func clientHeaders(for session: StoredBookingSession) -> [String: String] {
        let bookingToken = session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !bookingToken.isEmpty { return ["x-booking-token": bookingToken] }
        if let accountToken {
            let permanentToken = accountToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if !permanentToken.isEmpty { return ["Authorization": "Bearer \(permanentToken)"] }
        }
        return [:]
    }

    private func performWithClientAuthorization<T>(
        for session: StoredBookingSession,
        operation: ([String: String]) async throws -> T
    ) async throws -> (T, [String: String]) {
        let candidates = clientHeaderCandidates(for: session)
        guard !candidates.isEmpty else { throw APIError.missingBookingToken }

        var lastAuthorizationError: Error?
        for headers in candidates {
            do {
                return (try await operation(headers), headers)
            } catch {
                guard isAuthorizationFailure(error) else { throw error }
                lastAuthorizationError = error
            }
        }

        throw lastAuthorizationError ?? APIError.missingBookingToken
    }

    private func isAuthorizationFailure(_ error: Error) -> Bool {
        switch error {
        case APIError.status(let code):
            return code == 401 || code == 403
        case APIError.server(let code, let message):
            let normalized = message.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return code == 401 || code == 403
                || normalized.contains("UNAUTHORIZED")
                || normalized.contains("BOOKING_PROOF_INVALID")
                || normalized.contains("TOKEN_EXPIRED")
        default:
            return false
        }
    }

    func canOpenBookingFromPush(id: String) -> Bool {
        guard let session = booking(id: id) else { return false }
        return !pushHeaderCandidates(for: session).isEmpty
    }

    private func pushHeaderCandidates(for session: StoredBookingSession) -> [[String: String]] {
        var candidates: [[String: String]] = []

        if let accountToken, IumrahSeamlessBookingPolicy.sameIdentity(session.displayPilgrimID, careAccountOwner) {
            let permanentToken = accountToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if !permanentToken.isEmpty {
                candidates.append(["Authorization": "Bearer \(permanentToken)"])
            }
        }

        let bookingToken = session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !bookingToken.isEmpty {
            candidates.append(["x-booking-token": bookingToken])
        }

        return candidates
    }

    private func remoteBookingIsMissing(id: String, accessToken: String) async -> Bool {
        do {
            _ = try await bookingService.fetchBooking(id: id, accessToken: accessToken)
            return false
        } catch APIError.status(let code) where code == 404 || code == 410 {
            return true
        } catch APIError.server(let code, let message) where isRemoteMissing(code: code, message: message) {
            return true
        } catch {
            return false
        }
    }
    private func purgeLocalBooking(id: String) {
        journeyVerifiedAt[id] = nil
        journeyAccountVerifiedIDs.remove(id)
        checkoutRequests[id]?.task.cancel()
        checkoutRequests[id] = nil
        checkoutCache[id] = nil
        travelESIMCache[id] = nil
        if let trip = booking(id: id), let scope = travelStorageScope(trip) { IumrahTravelWalletVault.revoke(scope: scope) }
        itineraryObservedAt[id] = nil; itineraryOffline.remove(id); travelPersonalEvents[id] = nil; travelSelections[id] = nil; travelContext[id] = nil; travelContextObservedAt[id] = nil; travelOperationalResults[id] = nil; itineraryDenied.remove(id)
        itineraryRequests.removeValue(forKey: id)?.task.cancel()
        itineraryScopes[id] = nil
        hotelReceipts[.init(bookingID: id, role: .makkah)] = nil
        hotelReceipts[.init(bookingID: id, role: .madinah)] = nil
        hotelWrites.remove(id)
        sessions.removeAll(where: { $0.id == id })
        chatLoads[id]?.cancel()
        chatLoads[id] = nil
        if let key = chatCacheKeys.removeValue(forKey: id) {
            let files = (try? FileManager.default.contentsOfDirectory(at: chatCacheDirectory, includingPropertiesForKeys: nil)) ?? []
            for file in files where file.lastPathComponent == key + ".json" || file.lastPathComponent.hasPrefix(key + "-") { try? FileManager.default.removeItem(at: file) }
        }
        chatCursors[id] = nil
        chats[id] = nil
        itineraries[id] = nil
    }

    private func isRemoteMissing(code: Int, message: String) -> Bool {
        let normalized = message.uppercased()
        return code == 404 || code == 410 || normalized.contains("NOT_FOUND") || normalized.contains("NOT FOUND")
    }

    private func mergeRemoteHotelSelection(_ remote: BookingHotelSelectionSnapshot?, into local: inout BookingHotelSelectionSnapshot?) {
        guard let remote else { return }
        if remote.roomCategory == nil,
           remote.roomId == nil,
           let current = local,
           current.hotelId == remote.hotelId,
           current.roomCategory != nil {
            return
        }
        local = remote
    }

    /// Do not write a complete server profile back on every refresh. Legacy
    /// bookings can still recover their missing identity from a verified profile.
    private func missingProfile(for session: StoredBookingSession, booking: RemoteBooking) -> BookingPilgrimProfile? {
        if session.hasServerIdentity, let profile = booking.pilgrimProfile,
           !profile.firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !profile.lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        return identityProfile(remote: booking.pilgrimProfile, session: session)
    }

    private func identityProfile(remote: BookingPilgrimProfile?, session: StoredBookingSession) -> BookingPilgrimProfile? {
        if let remote,
           !remote.firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !remote.lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return remote
        }
        let parts = (session.travelerName ?? "")
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        guard parts.count >= 2 else { return nil }
        return BookingPilgrimProfile(
            firstName: parts[0],
            lastName: parts.dropFirst().joined(separator: " "),
            telegram: session.telegram ?? "",
            whatsapp: session.whatsapp ?? ""
        )
    }

    private func upsert(_ session: StoredBookingSession) {
        if let index = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[index] = session
        } else {
            sessions.insert(session, at: 0)
        }
        persist()
    }

    private func persist() {
        #if IUMRAH_AI_PILOT
        return
        #else
        _ = BookingSessionVault.save(sessions)
        #endif
    }

    private func loadFromStorage() {
        let secureSessions = BookingSessionVault.load()
        if !secureSessions.isEmpty {
            sessions = migrateLegacyPrimaryRooms(in: secureSessions)
            _ = BookingSessionVault.save(sessions)
            UserDefaults.standard.removeObject(forKey: legacyStorageKey)
            return
        }

        guard let data = UserDefaults.standard.data(forKey: legacyStorageKey),
              let decoded = try? JSONDecoder().decode([StoredBookingSession].self, from: data) else {
            return
        }

        sessions = migrateLegacyPrimaryRooms(in: decoded)
        if BookingSessionVault.save(sessions) {
            UserDefaults.standard.removeObject(forKey: legacyStorageKey)
        }
    }

    private func migrateLegacyPrimaryRooms(in values: [StoredBookingSession]) -> [StoredBookingSession] {
        values.map { value in
            var migrated = value
            if let selection = migrated.hotelSelection {
                migrated.hotelSelection = selection.migratedLegacyPrimaryRoom
            }
            return migrated
        }
    }
}
