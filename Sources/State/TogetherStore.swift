import SwiftUI
import Combine
import CoreLocation

enum TogetherSheet: Identifiable {
    case invite(String), scan, join(TogetherTicket), nearby(String, String)
    var id: String {
        switch self {
        case .invite: return "invite"
        case .scan: return "scan"
        case .join(let ticket): return ticket.presentationID.uuidString
        case .nearby: return "nearby"
        }
    }
}

/// One source of truth across Home, Trips, the scanner and the proximity sheet.
/// Keep membership and measurements in memory only. Authorization comes from
/// the current login or from the anonymous family installation, never a tab.
@MainActor
final class TogetherStore: ObservableObject {
    @Published private(set) var rooms: [TogetherRoom] = []
    @Published private(set) var bookingID: String?
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private(set) var sharing = false
    @Published private(set) var stopping = false
    var sharingTargets: [String] { publishing?.targets ?? [] }
    private var publisherAuth: TogetherService.Credentials?
    private var stopTask: Task<Void, Never>?
    private var stopWait: Task<Void, Never>?
    private let stops = FamilyStopQueue(url: FileManager.default.urls(for: .applicationSupportDirectory,
        in: .userDomainMask).first?.appendingPathComponent(".family-together-stops-v7"))
    private var scopeName: String { owner.map { "account:" + $0 } ?? "guest" }
    @Published private(set) var selected: String?
    @Published private(set) var joined = UUID()
    @Published private(set) var hasMembership = false
    @Published var sheet: TogetherSheet?
    @Published var observerInvite: FamilyInvitation?
    private let vault = FamilyAccessVault()
    private var token: String?
    private var owner: String?
    private var configured = false
    private var generation = UUID()
    private var version = 0
    private var projection = UUID()
    private var readID = UUID()
    private var suspended = false
    private(set) var readFailures = 0
    @Published private(set) var confirmedEmpty = false
    private var read: Task<Void, Never>?
    private var deadline: Task<Void, Never>?
    private var lastRead: ContinuousClock.Instant?
    private var paused = false
    private var publishing: TogetherPublisher?
    private var language: AppSettingsStore.Language = .russian
    private weak var account: IumrahAccountStore?
    private var currentScope: Bool {
        configured && account != nil && owner == account?.iumrahID && token == account?.bearerToken
    }
    var room: TogetherRoom? {
        guard currentScope, !paused, !suspended else { return nil }
        if let selected { return rooms.first { $0.id == selected } }
        if let bookingID, let mine = rooms.first(where: { $0.bookingID == bookingID }) { return mine }
        return rooms.first(where: { $0.bookingID == nil }) ?? rooms.first
    }
    func matches(_ user: IumrahAccountStore) -> Bool {
        currentScope && user === account
    }

    func configure(_ user: IumrahAccountStore, booking: String?, preview: Bool, language: AppSettingsStore.Language) {
        self.language = language
        if !matches(user) || preview != paused {
            if publishing != nil { stop() }
            let first = !configured
            generation = UUID()
            projection = UUID()
            confirmedEmpty = false
            readFailures = 0
            version += 1
            read?.cancel()
            read = nil
            loading = false
            deadline?.cancel()
            rooms = []
            selected = nil
            hasMembership = false
            lastRead = nil
            error = nil
            if !first { sheet = nil; observerInvite = nil }
            token = user.bearerToken
            owner = user.iumrahID
            account = user
            paused = preview
            configured = true
            stopping = false
            stopWait?.cancel()
            stopWait = nil
            stopTask = nil
            if !preview, let auth = try? credentials(), auth.token != nil || auth.guest != nil {
                flushStops(auth)
            }
        }
        if bookingID != booking {
            if let old = bookingID, let hostRoom = rooms.first(where: { $0.bookingID == old }),
               hostRoom.id == publishing?.roomID { stop() }
            bookingID = booking
            if case .invite = sheet { sheet = nil }
            if let selected, selected.isEmpty || rooms.first(where: { $0.id == selected })?.bookingID != nil {
                self.selected = nil
            }
        }
    }

    func select(_ id: String) {
        guard id.isEmpty || rooms.contains(where: { $0.id == id }) else { return }
        let next = id
        if selected != next {
            if publishing != nil { stop() }
            selected = next
            error = nil
        }
    }

    func add() {
        guard currentScope, !paused, let bookingID else { scan(); return }
        sheet = .invite(bookingID)
    }
    func scan() { if !paused { sheet = .scan } }
    func nearby(_ id: String) {
        guard let room, room.me != id, room.members.contains(where: { $0.id == id }) else { return }
        sheet = .nearby(room.id, id)
    }

    private func credentials(_ join: Bool = false) throws -> TogetherService.Credentials {
        guard currentScope, !paused, (token == nil) == (owner == nil) else { throw FamilyAccessError.unavailable }
        if let token { return .init(token: token, guest: nil) }
        let key = try join ? vault.forAcceptance() : vault.existing()
        return .init(token: nil, guest: key)
    }

    private func perform(_ command: TogetherCommand) async throws -> TogetherResponse {
        let stamp = generation, epoch = projection
        guard !suspended || command.op == "endPeer" else { throw CancellationError() }
        let auth = try credentials(command.op == "join")
        let reply = try await TogetherService.send(command, credentials: auth)
        try Task.checkCancellation()
        guard stamp == generation, epoch == projection, currentScope, !paused, try credentials() == auth else { throw CancellationError() }
        return reply
    }

    func issue(_ booking: String, key: String) async throws -> TogetherResponse {
        guard bookingID == booking else { throw FamilyAccessError(code: "TRIP_UNAVAILABLE") }
        let serial = version
        let reply = try await perform(.init(op: "issue", bookingID: booking, requestKey: key))
        guard reply.code == key, let updated = reply.room?.visible(at: .now),
              updated.bookingID == booking, updated.owner == updated.me,
              bookingID == booking else { throw FamilyAccessError.unavailable }
        if serial == version { merge(updated) } else { await reconcileList() }
        guard roomForID(updated.id) != nil, bookingID == booking else { throw FamilyAccessError.unavailable }
        if let publishing, publishing.roomID != updated.id { stop() }
        selected = updated.id
        return reply
    }

    func status(_ key: String) async throws -> Bool {
        let serial = version
        let reply = try await perform(.init(op: "status", code: key))
        if serial == version, let updated = reply.room?.visible(at: .now), updated.bookingID == bookingID {
            merge(updated)
        } else if reply.claimed == true { await reconcileList() }
        return reply.claimed == true
    }

    func cancelInvitation(_ key: String) {
        guard let auth = try? credentials() else { return }
        Task { _ = try? await TogetherService.send(.init(op: "cancel", code: key), credentials: auth) }
    }

    func preview(_ ticket: TogetherTicket) async throws -> TogetherResponse {
        try await perform(.init(op: "preview", code: ticket.code))
    }

    func join(_ ticket: TogetherTicket, name: String) async throws {
        let cleaned = FamilySenderPolicy.cleanLabel(name).trimmingCharacters(in: .whitespacesAndNewlines)
        let serial = version
        let result = try await perform(.init(op: "join", label: cleaned.isEmpty ? nil : cleaned,
                                             code: ticket.code, adult: true))
        guard let updated = result.room?.visible(at: .now) else { throw FamilyAccessError.unavailable }
        if serial == version { merge(updated) } else { await reconcileList() }
        guard roomForID(updated.id) != nil else { throw FamilyAccessError.unavailable }
        if publishing?.roomID != nil && publishing?.roomID != updated.id { stop() }
        selected = updated.id
        sheet = nil
        joined = UUID()
    }

    private func roomForID(_ id: String) -> TogetherRoom? {
        guard currentScope, !paused, !suspended else { return nil }
        return rooms.first { $0.id == id }?.visible(at: .now)
    }

    private func reconcileList() async {
        let scope = generation, epoch = projection
        if let read { await read.value }
        guard scope == generation, epoch == projection, !Task.isCancelled else { return }
        await refresh()
    }

    var alertContext: (scope: String, auth: TogetherService.Credentials)? {
        guard let auth = try? credentials() else { return nil }
        let identity = owner.map { "account:" + $0 } ?? ("guest:" + (auth.guest ?? ""))
        return (TogetherAlerts.fingerprint(identity), auth)
    }

    /// A tap is navigation only. No sensor, sharing grant or challenge is started.
    func open(_ receipt: TogetherAlertReceipt) async throws {
        let serial = version
        let result = try await perform(.init(op: "resolve", eventID: receipt.event))
        guard TogetherAlerts.shared.receipt == receipt else { throw CancellationError() }
        guard serial == version else { throw FamilyAccessError.unavailable }
        guard let updated = receipt.room(from: result) else { throw FamilyAccessError.invalid }
        if let publishing, publishing.roomID != updated.id { stop() }
        merge(updated)
        selected = updated.id
        sheet = nil
        joined = UUID()
    }

    private func merge(_ value: TogetherRoom) {
        guard currentScope, !paused, !suspended else { return }
        version += 1
        var next = rooms
        if let index = next.firstIndex(where: { $0.id == value.id }) { next[index] = value }
        else { next.append(value) }
        replace(next)
        error = nil
    }

    private func replace(_ next: [TogetherRoom]) {
        if let selected, !selected.isEmpty, !next.contains(where: { $0.id == selected }) { self.selected = nil }
        if let pub = publishing, !next.contains(where: { pub.valid(in: $0) }) { stop() }
        if case let .nearby(roomID, memberID) = sheet,
           !next.contains(where: { $0.id == roomID && $0.members.contains { $0.id == memberID } }) { sheet = nil }
        if rooms != next { rooms = next }
        if confirmedEmpty != next.isEmpty { confirmedEmpty = next.isEmpty }
        if hasMembership != !next.isEmpty { hasMembership = !next.isEmpty }
        scheduleExpiry()
    }

    private func scheduleExpiry() {
        deadline?.cancel()
        let now = Date.now.timeIntervalSince1970 * 1000
        var dates = rooms.map(\.until)
        for member in rooms.flatMap(\.members) {
            if let until = member.until { dates.append(until) }
            if let at = member.point?.measuredAt { dates.append(at + 86_400_000) }
            if let at = member.soundAt { dates.append(at + 120_000) }
            if let at = member.nearbyAt { dates.append(at + 120_000) }
            if let at = member.signalAt { dates.append(at + 3_600_000) }
        }
        guard let next = dates.min() else { return }
        deadline = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(max(50, next - now + 5))) } catch { return }
            guard let self else { return }
            self.replace(self.rooms.compactMap { $0.visible(at: .now) })
        }
    }

    // A guest can belong to a room even when the account has no bookings.
    // Re-read after the existing guest-to-account migration has committed.
    func accountReady() async {
        guard currentScope, !paused, token != nil else { return }
        if let read { await read.value }
        if !hasMembership && !Task.isCancelled { await refreshIfNeeded(seconds: 1) }
    }

    func refreshIfNeeded(seconds: Int) async {
        if let lastRead, ContinuousClock.now - lastRead < .seconds(seconds) { return }
        await refresh()
    }
    func refresh() async {
        guard currentScope, !paused, !suspended, !Task.isCancelled else { return }
        if let read { await read.value; return }
        let stamp = generation, serial = version, requestID = UUID()
        readID = requestID
        let operation = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if stamp == generation && requestID == readID {
                    read = nil
                    if loading { loading = false }
                }
            }
            do {
                let auth = try credentials()
                if auth.token == nil && auth.guest == nil {
                    replace([])
                    readFailures = 0
                    lastRead = .now
                    return
                }
                if rooms.isEmpty { loading = true }
                let reply = try await perform(.init(op: "list"))
                guard let list = reply.rooms, Set(list.map(\.id)).count == list.count else { throw FamilyAccessError.unavailable }
                guard serial == version else { return }
                replace(list.compactMap { $0.visible(at: .now) })
                readFailures = 0
                publishing?.reconcile()
                if error != nil { error = nil }
                lastRead = .now
            } catch is CancellationError {
            } catch {
                guard stamp == generation, serial == version else { return }
                readFailures = min(8, readFailures + 1)
                self.obscure(error)
            }
        }
        read = operation
        await operation.value
    }

    private func invalidateProjection() {
        projection = UUID()
        version += 1
        readID = UUID()
        read?.cancel()
        read = nil
        deadline?.cancel()
        loading = false
        lastRead = nil
    }

    func connectionChanged(online: Bool) {
        if !online {
            obscure()
        } else {
            lastRead = nil
            readFailures = 0
            stopWait?.cancel()
        }
        publishing?.reconcile()
    }

    func obscure(_ failure: Error = FamilyAccessError.offline) {
        invalidateProjection()
        rooms = []
        publishing?.accessInterrupted()
        if case .nearby = sheet { sheet = nil }
        let problem = FamilyAccessError.sanitized(failure)
        if ["SESSION_INVALID", "ACCESS_DENIED", "ACCOUNT_REQUIRED"].contains(problem.code) {
            hasMembership = false
            confirmedEmpty = true
            if publishing != nil { stop() }
        }
        error = problem.message(language)
    }

    @discardableResult
    func send(_ command: TogetherCommand) async -> Bool {
        let stamp = generation, serial = version, epoch = projection
        guard let id = command.roomID, rooms.contains(where: { $0.id == id }) else { return false }
        do {
            let result = try await perform(command)
            if command.op == "leave" {
                invalidateProjection()
                replace(rooms.filter { $0.id != id })
            } else if serial != version {
                await reconcileList()
            } else if let value = result.room?.visible(at: .now), value.id == id {
                merge(value)
            } else { await refresh() }
            return true
        } catch {
            guard generation == stamp, epoch == projection, !Task.isCancelled else { return false }
            let problem = FamilyAccessError.sanitized(error)
            if ["ACCESS_DENIED", "TRIP_UNAVAILABLE", "ACCESS_CHANGED"].contains(problem.code) {
                // A single recipient may have left while other rooms are still valid.
                // Clear sensitive data and ask for the authoritative list before
                // deciding whether to tear down the installation subscription.
                obscure(FamilyAccessError.unavailable)
                await refresh()
                if stamp == generation && self.error == nil { self.error = problem.message(language) }
            } else if ["SESSION_INVALID", "OFFLINE"].contains(problem.code) {
                obscure(problem)
            } else { self.error = problem.message(language) }
            return false
        }
    }

    func exchange(roomID: String, target: String, peer: String) async throws -> String? {
        guard room?.id == roomID else { throw FamilyAccessError.unavailable }
        return try await perform(.init(op: "peer", roomID: roomID, target: target, peer: peer)).peer
    }

    func endPeer(roomID: String, target: String, peer: String) async {
        _ = try? await perform(.init(op: "endPeer", roomID: roomID, target: target, peer: peer))
    }

    func start(hours: Int, targets: [String], battery: Bool, background: Bool) {
        guard !sharing, !stopping, let room, let auth = try? credentials(),
              let source = TogetherPublisher(room: room, auth: auth, hours: hours, targets: targets,
                                            battery: battery, background: background) else { return }
        publisherAuth = auth
        publishing = source
        sharing = true
        error = nil
        source.validScope = { [weak self] in self?.currentScope == true }
        source.canResume = { [weak self, weak source] in
            guard let self, let source else { return false }
            return self.rooms.contains { source.valid(in: $0) }
        }
        source.onConfirmed = { [weak self, weak source] room in
            guard let self, let source, self.publishing === source else { return }
            guard self.roomForID(room.id) != nil else { self.version += 1; return }
            self.merge(room)
        }
        source.begin { [weak self, weak source] failure in
            guard let self, let source, self.publishing === source else { return }
            self.stop()
            if let failure {
                let copy = FamilyLocationCopy(language: self.language)
                switch failure.code {
                case "LOCATION_DENIED": self.error = copy.denied
                case "LOCATION_TIMEOUT": self.error = copy.timeout
                default: self.error = failure.message(self.language)
                }
            }
        }
    }

    func resumed() {
        suspended = false
        publishing?.reconcile()
    }

    func backgrounded() {
        if publishing?.background == false { stop() }
        // Revalidate before showing someone else's location after suspension.
        suspended = true
        invalidateProjection()
        if !rooms.isEmpty { rooms = [] }
        if case .nearby = sheet { sheet = nil }
    }
    func stop() {
        let command: TogetherCommand?
        let auth = publisherAuth ?? (try? credentials())
        if let source = publishing {
            command = source.stopCommand
            source.end()
        } else if let room, room.members.first(where: { $0.id == room.me })?.until != nil {
            command = .init(op: "stop", roomID: room.id)
        } else { return }
        publisherAuth = nil
        publishing = nil
        sharing = false
        guard let auth, let command, let id = command.roomID else { return }
        version += 1
        var until = Date.now.addingTimeInterval(86400).timeIntervalSince1970 * 1000
        if let i = rooms.firstIndex(where: { $0.id == id }) {
            var copy = rooms[i]
            if let j = copy.members.firstIndex(where: { $0.id == copy.me }) {
                until = min(until, copy.members[j].until ?? copy.until)
                copy.members[j].until = nil
                copy.members[j].point = nil
                rooms[i] = copy
            }
        }
        stops.set(.init(room: id, key: command.requestKey, until: until), pending: true, for: scopeName)
        flushStops(auth)
    }

    private func flushStops(_ auth: TogetherService.Credentials) {
        let name = scopeName, stamp = generation
        guard stopTask == nil, !stops.pending(for: name).isEmpty else { return }
        stopping = true
        // Finish one last attempt even on logout, with only the old authorization.
        // The protected outbox contains no position, QR, access token or guest key.
        stopTask = Task { [weak self, stops] in
            var delay = 2
            while !Task.isCancelled {
                let pending = stops.pending(for: name)
                if pending.isEmpty { break }
                for item in pending {
                    do {
                        _ = try await TogetherService.send(.init(op: "stop", roomID: item.id, requestKey: item.key),
                                                          credentials: auth)
                    } catch {
                        let code = FamilyAccessError.sanitized(error).code
                        if !["TRIP_UNAVAILABLE", "ACCESS_DENIED"].contains(code) { continue }
                    }
                    stops.set(item, pending: false, for: name)
                }
                guard let self, self.generation == stamp else { return }
                if stops.pending(for: name).isEmpty { break }
                let duration = delay
                let timer = Task<Void, Never> {
                    do { try await Task.sleep(for: .seconds(duration)) } catch {}
                }
                self.stopWait = timer
                await timer.value
                guard self.generation == stamp else { return }
                self.stopWait = nil
                delay = min(60, delay * 2)
            }
            guard let self, self.generation == stamp else { return }
            self.stopping = false
            self.stopTask = nil
            self.version += 1
            self.lastRead = nil
            await self.refresh()
        }
    }
}
