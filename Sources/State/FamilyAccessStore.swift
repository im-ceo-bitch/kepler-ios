import Foundation
#if canImport(Combine)
import Combine
#endif

/// One observer scope for all tabs. Only responses for the current account and
/// installation are publishable. Nothing in these arrays is written to disk.
@MainActor
final class FamilyAccessStore: ObservableObject {
    @Published private(set) var received: [FamilyAccessItem] = []
    @Published private(set) var sent: [FamilyAccessItem] = []
    @Published private(set) var isLoading = false
    @Published private(set) var lastError: FamilyAccessError?

    @Published private(set) var pendingRevocations: Set<String> = []
    @Published private(set) var personalTrips: [FamilyPersonalTrip] = []
    private let revocations: FamilyRevocationQueue
    private let stops: FamilyStopQueue
    private var locatorProjection = UUID()
    private var stopTask: Task<Void, Never>?
    private var sendingStops: Set<FamilyStopIntent> = []
    @Published private(set) var pendingLocationStops: Set<String> = []
    private var outstandingStops: Set<FamilyStopIntent> = [] {
        didSet {
            let ids = Set(outstandingStops.map(\.id))
            if pendingLocationStops != ids { pendingLocationStops = ids }
        }
    }
    private var revokeTask: Task<Void, Never>?
    private var revoking: Set<String> = []
    private var retryDelay = 3
    private var editing: Set<String> = []

    @Published private(set) var savedPackages: [FamilySavedPackage] = []
    @Published private(set) var shelfError = false
    private let shelf: FamilyPackageShelf
    private var exporting = Set<String>()
    private let service: FamilyAccessTransport
    private let vault: FamilyAccessVault
    @Published private var configured = false
    private var token: String?
    private var owner: String?
    // Keep a failed Keychain write reserved for its original login. A later
    // login must finish that reservation before touching an unclaimed key.
    private var interruptedClaim: String?
    private var scope = UUID()
    private var revision = 0
    @Published private(set) var verifiedAt: Date?
    private var lastVerified: ContinuousClock.Instant?

    /// One freshness window across all observer tabs. Re-entering a tab while
    /// fresh never starts another read. Foreground and pull-to-refresh can force one.
    func refreshIfStale(after seconds: Int) async {
        if let lastVerified, lastError == nil,
           ContinuousClock.now - lastVerified < .seconds(seconds) { return }
        await refresh()
    }

    private func markVerified() {
        lastVerified = .now
        verifiedAt = Date()
    }
    private var refreshTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var retrySeconds = 3
    private var expiryTask: Task<Void, Never>?
    private var accepting: (id: UUID, task: Task<FamilyAccessResponse, Error>)?
    private var previewed: (invitation: UUID, item: String, revision: Int?)?

    private struct IssueDraft: Hashable {
        let bookingID: String
        let contact: String?
        let replacing: String?
        let access: FamilyGrant
        let label: String?
        let replacingVersion: Int?
    }
    private var requestKeys: [IssueDraft: String] = [:]

    #if canImport(Security)
    convenience init() {
        self.init(service: FamilyAccessService(), vault: FamilyAccessVault(), revocations: FamilyRevocationQueue.installed(),
                  shelf: FamilyPackageShelf.installed(), stops: FamilyStopQueue.installed())
    }
    #endif

    init(service: FamilyAccessTransport, vault: FamilyAccessVault,
         revocations: FamilyRevocationQueue? = nil, shelf: FamilyPackageShelf? = nil, stops: FamilyStopQueue? = nil) {
        self.stops = stops ?? FamilyStopQueue()
        self.shelf = shelf ?? FamilyPackageShelf()
        self.revocations = revocations ?? FamilyRevocationQueue()
        self.service = service
        self.vault = vault
    }

    deinit {
        stopTask?.cancel()
        revokeTask?.cancel()
        retryTask?.cancel()
        expiryTask?.cancel()
        refreshTask?.cancel()
    }

    /// SwiftUI may render the new identity before its account task runs.
    /// Never show this store's previous scope in that intervening frame.
    func matchesAccount(token: String?, owner: String?) -> Bool {
        configured && self.token == token && self.owner == owner
    }

    func setAccount(token: String?, owner: String?) async {
        guard !Task.isCancelled else { return }
        if !configured || self.token != token || self.owner != owner {
            let sameOwner = self.owner != nil && self.owner == owner
            let signingIn = configured && self.owner == nil && owner != nil
            scope = UUID()
            stopTask?.cancel()
            stopTask = nil
            sendingStops = []
            outstandingStops = []
            exporting.removeAll()
            savedPackages = []
            shelfError = false
            lastVerified = nil
            verifiedAt = nil
            refreshTask?.cancel()
            refreshTask = nil
            retryTask?.cancel()
            retryTask = nil
            retrySeconds = 3
            expiryTask?.cancel()
            expiryTask = nil
            previewed = nil
            revoking.removeAll()
            editing.removeAll()
            revokeTask?.cancel()
            revokeTask = nil
            retryDelay = 3
            pendingRevocations = []
            personalTrips = []
            if !sameOwner { requestKeys.removeAll() }
            self.token = token
            self.owner = owner
            configured = (token == nil && owner == nil) || (token?.isEmpty == false && owner?.isEmpty == false)
            isLoading = false
            lastError = nil
            if !sameOwner || !configured { sent = [] }
            if (!sameOwner && !signingIn) || !configured { received = [] }
            guard configured else {
                lastError = FamilyAccessError(code: "ACCOUNT_REQUIRED")
                return
            }

            reloadSavedPackages()

            // Reserve before any suspension, not after a successful network call.
            do {
                try finishInterruptedClaim()
                if let owner {
                    outstandingStops = stops.pending(for: owner)
                    scheduleStops(after: 0)
                    pendingRevocations = (try? revocations.pending(for: owner)) ?? []
                    scheduleRevocation(delay: 0)
                    interruptedClaim = owner
                    let keys = try vault.claim(for: owner)
                    interruptedClaim = nil
                    if signingIn && keys.isEmpty { received = [] }
                }
            } catch {
                lastError = .unavailable
                retryUpgrade()
                return
            }
        }
        await refresh()
    }

    private func finishInterruptedClaim() throws {
        guard let interruptedClaim else { return }
        _ = try vault.claim(for: interruptedClaim)
        self.interruptedClaim = nil
    }

    /// Requests from foregrounding, polling and pull-to-refresh share a read.
    func refresh() async {
        guard configured, !Task.isCancelled else { return }
        expireInvitations()
        if let refreshTask { await refreshTask.value; return }
        let stamp = scope
        let startRevision = revision
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.load(scope: stamp, revision: startRevision)
        }
        refreshTask = task
        isLoading = true
        await task.value
    }

    private func load(scope stamp: UUID, revision start: Int) async {
        defer {
            if stamp == scope && start == revision {
                refreshTask = nil
                isLoading = false
            }
        }
        do {
            try check(stamp)
            try finishInterruptedClaim()
            if let token, let owner {
                // If sign-in raced a guest accept, let the server finish creating
                // that guest before presenting both credentials for upgrade.
                if let accepting { _ = await accepting.task.result }
                try check(stamp)
                for key in try vault.pending(for: owner) {
                    do {
                        _ = try await service.send(.init(action: .upgrade), token: token, session: key)
                        try check(stamp)
                        do {
                            try shelf.claim(guest: key, for: owner)
                            reloadSavedPackages()
                        } catch {
                            // Keep the authenticated reservation until local storage
                            // is available again. The upgrade endpoint is idempotent.
                            shelfError = true
                            continue
                        }
                        try vault.retire(key, owner: owner)
                    } catch let failure as FamilyAccessError where
                            failure.code == "SESSION_INVALID" || failure.code == "SESSION_CONFLICT" {
                        // Expired and already-claimed credentials are terminal.
                        // Never fall back to showing the old anonymous rows.
                        try check(stamp)
                        received = []
                        try vault.retire(key, owner: owner)
                        if failure.code == "SESSION_CONFLICT" { throw failure }
                    }
                }
                retryTask?.cancel()
                retryTask = nil
                retrySeconds = 3
            } else if try vault.existing() == nil {
                sent = []
                received = []
                lastError = nil
                markVerified()
                return
            }

            let result = try await send(.init(action: .list), scope: stamp)
            try check(stamp)
            guard start == revision else { return }
            guard let incoming = result.received, let outgoing = result.sent else { throw FamilyAccessError.unavailable }
            let fresh = try Self.unique(incoming.filter { ["active", "pending", "completed"].contains($0.state) }, for: .recipient)
            let shared = try Self.unique(token == nil ? [] : outgoing, for: .sender)
            if received != fresh { received = fresh }
            if sent != shared { sent = shared }
            let memberships = token == nil ? [] : (result.personalTrips ?? [])
            if personalTrips != memberships { personalTrips = memberships }
            if lastError != nil { lastError = nil }
            expireInvitations()
            markVerified()
        } catch {
            guard stamp == scope, start == revision, !Task.isCancelled else { return }
            let failure = FamilyAccessError.sanitized(error)
            locatorProjection = UUID()
            // Do not serve a cached recipient projection when verification fails.
            // An anonymous login reservation remains in the vault for retry.
            received.removeAll { $0.state == "active" || $0.state == "completed" }
            personalTrips = []
            if ["SESSION_INVALID", "SESSION_CONFLICT", "ACCOUNT_REQUIRED", "TRIP_UNAVAILABLE"].contains(failure.code) {
                received = []
                sent = []
                if token == nil, failure.code == "SESSION_INVALID" { savedPackages = [] }
                if token == nil, failure.code == "SESSION_INVALID", let key = try? vault.existing() {
                    try? vault.retire(key, owner: nil)
                }
            }
            lastVerified = nil
            verifiedAt = nil
            lastError = failure
            if owner != nil && ["OFFLINE", "FAMILY_UNAVAILABLE", "RATE_LIMITED"].contains(failure.code) {
                retryUpgrade()
            }
        }
    }

    private func retryUpgrade() {
        guard retryTask == nil, let owner,
              interruptedClaim != nil || (try? vault.pending(for: owner).isEmpty) != true else { return }
        let seconds = retrySeconds
        retrySeconds = min(seconds * 2, 60)
        let stamp = scope
        retryTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard let self, self.scope == stamp, !Task.isCancelled else { return }
            self.retryTask = nil
            await self.refresh()
        }
    }

    func preview(_ invite: FamilyInvitation) async throws -> FamilyAccessItem {
        let stamp = scope
        let response = try await send(.init(action: .preview, code: invite.code), scope: stamp)
        try check(stamp)
        guard let item = try response.item?.projected(for: .preview) else { throw FamilyAccessError.unavailable }
        if let deadline = item.deadline, deadline <= Date() { throw FamilyAccessError(code: "INVITE_EXPIRED") }
        previewed = (invite.id, item.id, item.version)
        return item
    }

    func accept(_ invite: FamilyInvitation) async throws -> FamilyAccessItem {
        let stamp = scope
        let command = FamilyAccessRequest(action: .accept, code: invite.code, adult: true,
                                          revision: previewed?.invitation == invite.id ? previewed?.revision : nil)
        let response: FamilyAccessResponse
        if token != nil {
            response = try await send(command, scope: stamp)
        } else {
            try check(stamp)
            guard accepting == nil else { throw FamilyAccessError(code: "RATE_LIMITED") }
            let key = try credentialForAcceptance()
            let id = UUID()
            let task = Task { [service] in try await service.send(command, token: nil, session: key) }
            accepting = (id, task)
            defer { if accepting?.id == id { accepting = nil } }
            do { response = try await task.value }
            catch {
                try check(stamp)
                let error = FamilyAccessError.sanitized(error)
                if error.code == "SESSION_INVALID" { try? vault.retire(key, owner: nil) }
                throw error
            }
        }
        try check(stamp)
        guard let item = try response.item?.projected(for: .recipient),
              item.state == "pending" || item.state == "active" else { throw FamilyAccessError.unavailable }
        if let deadline = item.deadline, deadline <= Date() { throw FamilyAccessError(code: "INVITE_EXPIRED") }
        received.removeAll { $0.id == item.id }
        received.insert(item, at: 0)
        changed()
        return item
    }

    func decline(_ invite: FamilyInvitation) async throws {
        let stamp = scope
        _ = try await send(.init(action: .decline, code: invite.code), scope: stamp)
        try check(stamp)
        if let previewed, previewed.invitation == invite.id {
            received.removeAll { $0.id == previewed.item && $0.state == "pending" }
        }
        changed()
    }

    func issue(bookingID: String, contact: String?, replacing: String? = nil,
               access: FamilyGrant = .standard, label: String? = nil) async throws -> FamilyIssued {
        try requireAccount()
        guard !bookingID.isEmpty, access.isValid, (label?.count ?? 0) <= 40 else { throw FamilyAccessError.invalid }
        let replacingVersion = replacing.flatMap { old in sent.first(where: { $0.id == old })?.version }
        let draft = IssueDraft(bookingID: bookingID, contact: contact, replacing: replacing, access: access,
                               label: label, replacingVersion: replacingVersion)
        let key = try requestKeys[draft] ?? FamilyAccessRandom.secret()
        requestKeys[draft] = key
        let stamp = scope
        let reply: FamilyAccessResponse
        do {
            reply = try await send(.init(action: .issue, bookingID: bookingID, contact: contact,
                                         replacing: replacing, requestKey: key, adult: true,
                                         access: access, label: label, revision: replacingVersion), scope: stamp)
        } catch let error as FamilyAccessError {
            if scope == stamp && !["OFFLINE", "FAMILY_UNAVAILABLE", "RATE_LIMITED"].contains(error.code) {
                requestKeys.removeValue(forKey: draft)
            }
            throw error
        }
        try check(stamp)
        guard reply.code == key, let item = try reply.item?.projected(for: .sender), item.access == access,
              item.bookingID == bookingID, item.addressed == (contact != nil),
              ["issued", "pending", "active"].contains(item.state) else { throw FamilyAccessError.unavailable }
        requestKeys.removeValue(forKey: draft)
        if let replacing { markRevoked(replacing) }
        updateSent(item)
        changed()
        return FamilyIssued(code: key, item: item)
    }

    func confirm(id: String, code: String) async throws {
        try requireAccount()
        guard FamilyAccessItem.validVerificationCode(code) else { throw FamilyAccessError(code: "WRONG_CODE") }
        let stamp = scope
        let current = sent.first(where: { $0.id == id })
        let reply = try await send(.init(action: .confirm, id: id, code: code, revision: current?.version), scope: stamp)
        try check(stamp)
        guard let item = try reply.item?.projected(for: .sender), item.id == id, item.state == "active"
        else { throw FamilyAccessError.unavailable }
        updateSent(item)
        changed()
    }

    func update(_ item: FamilyAccessItem, access: FamilyGrant, label: String?, paused: Bool) async throws {
        try requireAccount()
        guard access.isValid, (label?.count ?? 0) <= 40 else { throw FamilyAccessError.invalid }
        let id = item.id
        guard let version = item.version, sent.contains(where: { $0.id == id && $0.version == version }),
              !pendingRevocations.contains(id), editing.insert(id).inserted else {
            throw FamilyAccessError(code: "ACCESS_CHANGED")
        }
        let stamp = scope
        defer { if stamp == scope { editing.remove(id) } }
        do {
            let result = try await send(.init(action: .update, id: id, access: access, label: label ?? "",
                                              revision: version, paused: paused), scope: stamp)
            try check(stamp)
            guard let next = try result.item?.projected(for: .sender), next.id == id,
                  next.revision >= version, next.access == access, next.paused == paused,
                  !pendingRevocations.contains(id),
                  let recent = sent.first(where: { $0.id == id }), recent.revision <= next.revision,
                  ["issued", "pending", "active"].contains(recent.state) else {
                throw FamilyAccessError(code: "ACCESS_CHANGED")
            }
            updateSent(next)
            changed()
        } catch {
            if stamp == scope { await refresh() }
            throw error
        }
    }

    // Access-scoped locator. A response to an old request may never populate
    // another installation, grant revision, sharing session or signed-in user.
    var locatorIdentity: UUID { scope }
    static func makeLocationKey() throws -> String { try FamilyAccessRandom.secret() }

    private func verifiedLocator(_ item: FamilyAccessItem, _ permission: FamilyRight) -> Bool {
        guard lastError == nil, verifiedAt != nil, let version = item.version,
              let current = received.first(where: { $0.id == item.id }),
              current.version == version, current.state == "active", !current.paused,
              (current.deadline ?? .distantFuture) > .now,
              current.access.allows(permission), item.access.allows(permission) else { return false }
        return true
    }

    func ask(_ kind: String, for item: FamilyAccessItem) async throws {
        let right: FamilyRight
        switch kind {
        case "refresh": right = .refreshLocation
        case "checkIn": right = .checkIn
        default: throw FamilyAccessError.invalid
        }
        guard verifiedLocator(item, right) else { throw FamilyAccessError(code: "ACCESS_DENIED") }
        _ = try await send(.init(action: .ask, id: item.id, revision: item.revision, kind: kind), scope: scope)
        guard verifiedLocator(item, right) else { throw FamilyAccessError(code: "ACCESS_CHANGED") }
    }

    func history(for item: FamilyAccessItem) async throws -> [FamilySharedPoint] {
        let projection = locatorProjection
        func current() -> Bool {
            guard projection == locatorProjection, verifiedLocator(item, .history),
                  let live = received.first(where: { $0.id == item.id }),
                  live.locationUntil == item.locationUntil,
                  (live.locationUntil ?? .infinity) > Date().timeIntervalSince1970 * 1000 else { return false }
            return true
        }
        guard current() else { throw FamilyAccessError(code: "ACCESS_DENIED") }
        let response = try await send(.init(action: .history, id: item.id, revision: item.revision), scope: scope)
        guard current() else { throw FamilyAccessError(code: "ACCESS_CHANGED") }
        guard let rows = response.history, rows.count <= 5000 else { throw FamilyAccessError.unavailable }
        let instant = Date()
        var seen = Set<Double>()
        return rows.compactMap { raw -> FamilySharedPoint? in
            guard raw.usable(at: instant), seen.insert(raw.measuredAt).inserted else { return nil }
            var point = raw
            point.batteryPercent = nil
            return point
        }.sorted { $0.measuredAt < $1.measuredAt }
    }

    func acknowledge(_ request: FamilyLocatorRequest, for item: FamilyAccessItem) async throws {
        try requireAccount()
        guard let current = sent.first(where: { $0.id == item.id }), current.version == item.version,
              current.state == "active", !current.paused, current.requests?.contains(request) == true,
              request.visible(to: current.access, now: .now), !pendingRevocations.contains(item.id),
              (current.deadline ?? .distantFuture) > .now else { throw FamilyAccessError(code: "ACCESS_CHANGED") }
        _ = try await send(.init(action: .acknowledge, id: item.id, revision: item.revision,
                                  kind: request.kind, at: request.at), scope: scope)
        if let index = sent.firstIndex(where: { $0.id == item.id && $0.version == item.version }) {
            sent[index].requests?.removeAll { $0 == request }
        }
        changed()
    }

    func startLocation(for item: FamilyAccessItem, requestKey: String, until: Date) async throws -> Date {
        try requireAccount()
        let stamp = scope
        let requested = (until.timeIntervalSince1970 * 1000).rounded(.down)
        guard let owner, IumrahFamilyPolicy.invite(requestKey), until > .now,
              until.timeIntervalSinceNow <= 86_401 else { throw FamilyAccessError.invalid }
        func authorized() -> Bool {
            guard scope == stamp, !pendingRevocations.contains(item.id), !editing.contains(item.id),
                  !pendingLocationStops.contains(item.id), let version = item.version,
                  let live = sent.first(where: { $0.id == item.id && $0.version == version }),
                  live.state == "active", !live.paused, live.canSendLocation == true,
                  (live.deadline ?? .distantFuture) > .now, live.access.allows(.location) else { return false }
            return true
        }
        guard authorized() else { throw FamilyAccessError(code: "ACCESS_DENIED") }
        do {
            let result = try await send(.init(action: .startLocation, id: item.id, requestKey: requestKey,
                                              revision: item.revision, until: requested), scope: stamp)
            guard let end = result.locationUntil, end.isFinite, end <= requested,
                  end <= (item.validUntil ?? .infinity), end > Date().timeIntervalSince1970 * 1000,
                  authorized(), let index = sent.firstIndex(where: { $0.id == item.id }) else {
                throw FamilyAccessError(code: "ACCESS_CHANGED")
            }
            sent[index].locationUntil = end
            changed()
            return Date(timeIntervalSince1970: end / 1000)
        } catch {
            // A cancelled start, timeout or lost reply may still have reached the server.
            queueLocationStop(for: item, requestKey: requestKey, until: until, owner: owner)
            throw error
        }
    }

    func queueLocationStop(for item: FamilyAccessItem, requestKey: String?, until: Date, owner: String) {
        let intent = FamilyStopIntent(item: item, key: requestKey, until: until)
        guard intent.until.isFinite, !owner.isEmpty else { return }
        stops.set(intent, pending: true, for: owner)
        if self.owner == owner {
            if intent.until > Date().timeIntervalSince1970 * 1000 { outstandingStops.insert(intent) }
            scheduleStops(after: 0)
        }
    }

    func stopLocation(for item: FamilyAccessItem, requestKey: String?, until: Date) async throws {
        try requireAccount()
        guard let owner else { throw FamilyAccessError.invalid }
        let intent = FamilyStopIntent(item: item, key: requestKey, until: until)
        stops.set(intent, pending: true, for: owner)
        outstandingStops.insert(intent)
        defer { scheduleStops(after: 3) }
        try await deliverStop(intent, owner: owner, stamp: scope)
    }

    private func deliverStop(_ intent: FamilyStopIntent, owner: String, stamp: UUID) async throws {
        guard self.owner == owner, stamp == scope, sendingStops.insert(intent).inserted else { return }
        defer { if stamp == scope { sendingStops.remove(intent) } }
        if intent.until > Date().timeIntervalSince1970 * 1000 {
            do {
                _ = try await send(.init(action: .stopLocation, id: intent.id, requestKey: intent.key,
                    revision: intent.revision, until: intent.key == nil ? intent.until : nil), scope: stamp)
            } catch let error as FamilyAccessError where
                ["ACCESS_CHANGED", "TRIP_UNAVAILABLE", "INVITE_UNAVAILABLE", "INVITE_EXPIRED"].contains(error.code) {
                // Server invalidates location sessions on every revision change.
            }
        }
        try check(stamp)
        stops.set(intent, pending: false, for: owner)
        outstandingStops.remove(intent)
        // A stale stop can never dismiss a newer session. The list adjudicates.
        if let i = sent.firstIndex(where: { $0.id == intent.id && $0.revision == intent.revision }),
           sent[i].locationUntil == intent.until { sent[i].locationUntil = nil }
        changed()
    }

    func resumeLocationStops() {
        guard let owner, configured else { return }
        outstandingStops.formUnion(stops.pending(for: owner))
        if !outstandingStops.isEmpty && sendingStops.isEmpty {
            stopTask?.cancel()
            stopTask = nil
            scheduleStops(after: 0)
        }
    }

    private func scheduleStops(after delay: Int) {
        guard stopTask == nil, let owner, configured, !outstandingStops.isEmpty else { return }
        let stamp = scope
        stopTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, stamp == self.scope else { return }
            for row in self.outstandingStops {
                guard !Task.isCancelled, stamp == self.scope else { return }
                try? await self.deliverStop(row, owner: owner, stamp: stamp)
            }
            guard stamp == self.scope else { return }
            self.stopTask = nil
            self.scheduleStops(after: min(60, max(3, delay * 2)))
        }
    }

    func sendPosition(_ point: FamilySharedPoint, for item: FamilyAccessItem, requestKey: String? = nil) async throws {
        try requireAccount()
        guard let latest = sent.first(where: { $0.id == item.id }),
              let version = item.version, latest.revision == version,
              latest.state == "active", latest.canSendLocation == true, !latest.paused,
              latest.access.allows(.location), !pendingRevocations.contains(item.id),
              !pendingLocationStops.contains(item.id), !editing.contains(item.id), point.usable(forSending: true),
              requestKey == nil || (IumrahFamilyPolicy.invite(requestKey ?? "") &&
                 (latest.locationUntil ?? 0) > Date().timeIntervalSince1970 * 1000),
              (latest.deadline ?? .distantFuture) > .now else { throw FamilyAccessError(code: "ACCESS_DENIED") }
        let command = FamilyAccessRequest(action: .position, id: item.id, requestKey: requestKey, revision: version,
            latitude: point.latitude, longitude: point.longitude, accuracyMeters: point.accuracyMeters,
            measuredAt: point.measuredAt, batteryPercent: latest.access.allows(.battery) ? point.batteryPercent : nil)
        _ = try await send(command, scope: scope)
        if latest.requests?.contains(where: { $0.kind == "refresh" }) == true { changed() }
    }

    func revoke(id: String) async throws {
        try requireAccount()
        guard let owner, !id.isEmpty else { throw FamilyAccessError.invalid }
        let stamp = scope
        guard revoking.insert(id).inserted else { throw FamilyAccessError(code: "RATE_LIMITED") }
        pendingRevocations.insert(id)
        // If local storage is locked, the network attempt must still go ahead.
        try? revocations.set(id, pending: true, for: owner)
        defer {
            if stamp == scope {
                revoking.remove(id)
                scheduleRevocation(delay: retryDelay)
            }
        }
        do {
            _ = try await send(.init(action: .revoke, id: id), scope: stamp)
        } catch let failure as FamilyAccessError where
            ["TRIP_UNAVAILABLE", "INVITE_UNAVAILABLE", "INVITE_EXPIRED"].contains(failure.code) {
            // The grant no longer exists or is no longer valid.
        } catch {
            if stamp == scope { retryDelay = min(60, retryDelay * 2) }
            throw error
        }
        try check(stamp)
        pendingRevocations.remove(id)
        try? revocations.set(id, pending: false, for: owner)
        retryDelay = 3
        markRevoked(id)
        changed()
    }

    private func scheduleRevocation(delay: Int) {
        guard revokeTask == nil, !pendingRevocations.isEmpty, owner != nil else { return }
        let stamp = scope
        revokeTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, self.scope == stamp, !Task.isCancelled else { return }
            for id in self.pendingRevocations.sorted() {
                guard self.scope == stamp, !Task.isCancelled else { return }
                if self.pendingRevocations.contains(id), !self.revoking.contains(id) {
                    try? await self.revoke(id: id)
                }
            }
            guard stamp == self.scope else { return }
            self.revokeTask = nil
            self.scheduleRevocation(delay: self.retryDelay)
        }
    }

    private func packageScope() throws -> FamilyPackageShelf.Scope? {
        guard configured else { return nil }
        if let owner { return .account(owner) }
        return try vault.existing().map(FamilyPackageShelf.Scope.guest)
    }

    func reloadSavedPackages() {
        do {
            let rows = try packageScope().map { try shelf.packages(for: $0) } ?? []
            if savedPackages != rows { savedPackages = rows }
            if shelfError { shelfError = false }
        } catch {
            savedPackages = []
            shelfError = true
        }
    }

    func deletePackage(_ id: UUID) throws {
        guard let key = try packageScope(), savedPackages.contains(where: { $0.id == id }) else {
            throw FamilyAccessError(code: "ACCESS_DENIED")
        }
        try shelf.remove(id, from: key)
        reloadSavedPackages()
    }

    func savePackage(from item: FamilyAccessItem) async throws -> FamilySavedPackage {
        let stamp = scope
        let (template, repeatable) = try await exportPackage(item, purpose: .save)
        try check(stamp)
        guard verifiedAt != nil, lastError == nil,
              received.contains(where: { $0.id == item.id && $0.version == item.version &&
                  $0.state == "active" && !$0.paused && ($0.deadline ?? .distantFuture) > .now }) else {
            throw FamilyAccessError(code: "ACCESS_CHANGED")
        }
        do {
            guard let key = try packageScope() else { throw FamilyAccessError.unavailable }
            let result = try shelf.save(template, repeatable: repeatable, in: key)
            reloadSavedPackages()
            return result
        } catch { throw FamilyAccessError(code: "PACKAGE_STORAGE") }
    }

    func prepareRepeat(from item: FamilyAccessItem) async throws -> FamilyPackageTemplate {
        try await exportPackage(item, purpose: .repeatTrip).0
    }

    private func exportPackage(_ item: FamilyAccessItem, purpose: FamilyPackagePurpose) async throws
        -> (FamilyPackageTemplate, Bool) {
        let stamp = scope
        let start = revision
        func current() -> Bool {
            guard let version = item.version, lastError == nil, verifiedAt != nil,
                  start == revision, stamp == scope,
                  let grant = received.first(where: { $0.id == item.id }),
                  grant.version == version, grant.access == item.access, !grant.paused, grant.state == "active",
                  grant.access.allows(purpose.right), (grant.deadline ?? .distantFuture) > .now else { return false }
            return true
        }
        guard current(), exporting.insert(item.id).inserted else { throw FamilyAccessError(code: "ACCESS_CHANGED") }
        defer { if stamp == scope { exporting.remove(item.id) } }
        let response: FamilyAccessResponse
        do {
            response = try await send(.init(action: .template, id: item.id, revision: item.revision,
                                            purpose: purpose.rawValue), scope: stamp)
        } catch let error as FamilyAccessError {
            if ["ACCESS_CHANGED", "ACCESS_DENIED", "TRIP_UNAVAILABLE", "INVITE_UNAVAILABLE", "WRONG_RECIPIENT",
                "SESSION_INVALID", "INVITE_EXPIRED"].contains(error.code), stamp == scope {
                clearPrivateProjection()
                await refresh()
            }
            throw error
        }
        try check(stamp)
        guard current() else { throw FamilyAccessError(code: "ACCESS_CHANGED") }
        guard let options = response.template, options.allowed(by: item.access),
              let canRepeat = response.canRepeat, canRepeat == item.access.allows(.repeatTrip)
        else { throw FamilyAccessError.unavailable }
        return (options, canRepeat)
    }

    func submitCare(id: String, revision: Int, payload: FamilyCarePayload) async throws {
        guard lastError == nil, let item = received.first(where: { $0.id == id }),
              item.revision == revision, item.state == "active", !item.paused,
              (item.deadline ?? .distantFuture) > .now else { throw FamilyAccessError(code: "ACCESS_CHANGED") }
        _ = try await send(.init(action: .care, id: id, revision: revision, care: payload), scope: scope)
    }

    func sendSignal(_ kind: String, for item: FamilyAccessItem) async throws {
        try requireAccount()
        guard let latest = sent.first(where: { $0.id == item.id }),
              let version = item.version, latest.revision == version,
              latest.state == "active", !latest.paused, latest.access.allows(.signals), latest.canSendSignal == true,
              !pendingRevocations.contains(item.id), !editing.contains(item.id),
              (latest.deadline ?? .distantFuture) > .now,
              ["arrived", "ok", "help", "clear"].contains(kind) else {
            throw FamilyAccessError(code: "ACCESS_DENIED")
        }
        _ = try await send(.init(action: .signal, id: item.id, revision: version, kind: kind), scope: scope)
        changed()
    }

    func clearPrivateProjection() {
        locatorProjection = UUID()
        lastVerified = nil
        verifiedAt = nil
        revision &+= 1
        refreshTask?.cancel()
        refreshTask = nil
        isLoading = false
        received.removeAll { $0.state == "active" || $0.state == "completed" }
    }

    func leave(id: String) async throws {
        let stamp = scope
        _ = try await send(.init(action: .leave, id: id), scope: stamp)
        try check(stamp)
        received.removeAll { $0.id == id }
        changed()
    }

    private func send(_ request: FamilyAccessRequest, scope stamp: UUID) async throws -> FamilyAccessResponse {
        try check(stamp)
        do {
            try finishInterruptedClaim()
            let key = token == nil ? try vault.existing() : nil
            let response = try await service.send(request, token: token, session: key)
            try check(stamp)
            return response
        } catch {
            try check(stamp)
            throw FamilyAccessError.sanitized(error)
        }
    }

    private func check(_ stamp: UUID) throws {
        guard !Task.isCancelled, scope == stamp else { throw CancellationError() }
        guard configured else { throw FamilyAccessError.unavailable }
    }

    private func requireAccount() throws {
        guard token != nil && owner != nil else { throw FamilyAccessError(code: "ACCOUNT_REQUIRED") }
    }

    private func credentialForAcceptance() throws -> String {
        do {
            try finishInterruptedClaim()
            return try vault.forAcceptance()
        }
        catch { throw FamilyAccessError.unavailable }
    }

    private func markRevoked(_ id: String) {
        guard let index = sent.firstIndex(where: { $0.id == id }) else { return }
        let old = sent.remove(at: index)
        if let revoked = try? old.projected(for: .sender, state: "revoked") { sent.insert(revoked, at: index) }
    }

    private func updateSent(_ item: FamilyAccessItem) {
        sent.removeAll { $0.id == item.id }
        sent.insert(item, at: 0)
    }

    private static func unique(_ items: [FamilyAccessItem], for audience: FamilyAccessItem.Audience) throws -> [FamilyAccessItem] {
        var seen = Set<String>()
        return try items.compactMap { item in
            guard seen.insert(item.id).inserted else { throw FamilyAccessError.unavailable }
            return try item.projected(for: audience)
        }
    }

    /// A list in flight before a mutation cannot undo a more recent response.
    /// Publish the mutation first. Reconciliation is independent of UI lifetime.
    private func changed() {
        revision &+= 1
        refreshTask?.cancel()
        refreshTask = nil
        isLoading = false
        lastError = nil
        expireInvitations()
        let stamp = scope
        Task { @MainActor [weak self] in
            guard let self, stamp == self.scope else { return }
            await self.refresh()
        }
    }

    private func expireInvitations() {
        expiryTask?.cancel()
        expiryTask = nil
        let now = Date()
        if received.contains(where: { ($0.deadline ?? .distantFuture) <= now }) {
            received.removeAll { ($0.deadline ?? .distantFuture) <= now }
        }
        if sent.contains(where: { ($0.deadline ?? .distantFuture) <= now }) {
            sent = sent.compactMap { item in
                guard let end = item.deadline, end <= now else { return item }
                return try? item.projected(for: .sender, state: "expired")
            }
        }
        // A stream may expire long before the underlying trip grant. Do
        // not rely on the next list poll to retire a marker or request.
        var next = (sent + received).compactMap(\.deadline).min()
        func boundary(_ item: FamilyAccessItem) -> Date? {
            var deadlines: [Double] = []
            if let end = item.locationUntil { deadlines.append(end) }
            for request in item.requests ?? [] { deadlines.append(request.at + 1_800_000) }
            for event in item.details?.arrivals ?? [] { deadlines.append(event.at + 86_400_000) }
            if let signal = item.details?.signal { deadlines.append(signal.at + 86_400_000) }
            if let point = item.details?.location { deadlines.append(point.measuredAt + 86_400_000) }
            return deadlines.min().map { Date(timeIntervalSince1970: $0 / 1000) }
        }
        func retire(_ rows: [FamilyAccessItem], _ audience: FamilyAccessItem.Audience) -> [FamilyAccessItem] {
            rows.compactMap { item in
                guard let date = boundary(item) else { return item }
                if date > now {
                    next = min(next ?? .distantFuture, date)
                    return item
                }
                guard let fresh = try? item.projected(for: audience, now: now) else { return nil }
                if let following = boundary(fresh) { next = min(next ?? .distantFuture, following) }
                return fresh
            }
        }
        let visible = retire(received, .recipient)
        let owned = retire(sent, .sender)
        if visible != received { received = visible }
        if owned != sent { sent = owned }
        guard let next else { return }
        let delay = max(0.05, min(86_400, next.timeIntervalSince(now)))
        expiryTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.expireInvitations()
        }
    }
}
