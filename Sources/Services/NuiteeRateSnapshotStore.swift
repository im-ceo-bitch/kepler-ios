import Foundation

/// Exact stay identity. Language is presentation only; a translation cannot
/// invalidate the monetary offers or trigger a second supplier search.
struct NuiteeRateScope: Hashable, Sendable, Codable {
    let hotelID: String
    let checkin: String
    let checkout: String
    let adults: Int
    let children: [Int]

    func matches(_ value: NuiteeRatesEnvelope) -> Bool {
        value.ok && value.checkin == checkin && value.checkout == checkout && value.adults == adults
            && (value.hotelId == nil || value.hotelId == hotelID)
            && (value.children == children || (value.children == nil && children.isEmpty))
    }
}

struct NuiteeRateSnapshot {
    let envelope: NuiteeRatesEnvelope
    let receivedAt: Date
    var rates: [NuiteeRoomRate] {
        var seen = Set<String>()
        return envelope.rates.filter(\.isUsable).sorted { $0.price < $1.price }.filter { seen.insert($0.id).inserted }
    }
    var isConfirmedEmpty: Bool { envelope.rates.isEmpty && envelope.availabilityConfirmed == true }
    func isFresh(at now: Date = Date()) -> Bool {
        let age = now.timeIntervalSince(receivedAt)
        return age >= 0 && age < (isConfirmedEmpty ? 60 : 300)
    }
    func minimum(hotelID: String) -> NuiteeHotelMinimumRate? {
        rates.first.map { .init(hotelId: hotelID, price: $0.price, currency: $0.currency, offerId: $0.offerId, verifiedAt: receivedAt, roomId: $0.roomId, roomName: $0.roomName) }
    }
}

enum NuiteeRateSnapshotError: LocalizedError {
    case mismatchedScope, incompleteOffers, overloaded
    var errorDescription: String? { "Invalid or incomplete room-rate response" }
}

/// Full offers remain in memory; only display summaries persist to disk. Catalogue and detail
/// join the same request; neither is allowed to replace valid offers with an error.
actor NuiteeRateSnapshotStore {
    static let shared = NuiteeRateSnapshotStore()
    private let directory: URL
    private struct DisplayRecord: Codable { let scope: NuiteeRateScope; let minimum: NuiteeHotelMinimumRate; let sandbox: Bool }
    init(directory: URL? = nil) {
        self.directory = directory ?? (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory).appendingPathComponent("iumrah-room-display-v3", isDirectory: true)
    }
    private func displayURL(_ scope: NuiteeRateScope) -> URL? {
        guard let data = try? JSONEncoder().encode([scope.hotelID,scope.checkin,scope.checkout,String(scope.adults),scope.children.map(String.init).joined(separator:",")]) else { return nil }
        let key = data.base64EncodedString().replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "+", with: "-")
        return directory.appendingPathComponent(key + ".json")
    }
    private func validDisplay(_ rate: NuiteeHotelMinimumRate, now: Date) -> Bool {
        guard let time = rate.verifiedAt, time <= now, now.timeIntervalSince(time) < 900 else { return false }
        return rate.price.isFinite && rate.price > 0 && rate.currency == "USD" && !(rate.roomId ?? "").isEmpty && !(rate.roomName ?? "").isEmpty
    }
    func displayMinimums(_ scopes: [NuiteeRateScope], sandbox: Bool = false, now: Date = Date()) -> [String: NuiteeHotelMinimumRate] {
        var result: [String: NuiteeHotelMinimumRate] = [:]
        for scope in scopes {
            if let current = entries[scope] {
                if current.envelope.sandbox == sandbox, let rate = current.minimum(hotelID: scope.hotelID), validDisplay(rate, now: now) { result[scope.hotelID] = rate }
                continue
            }
            guard let url = displayURL(scope), let data = try? Data(contentsOf: url),
                  let record = try? JSONDecoder().decode(DisplayRecord.self, from: data), record.scope == scope, record.sandbox == sandbox,
                  record.minimum.hotelId == scope.hotelID, record.minimum.offerId == nil,
                  validDisplay(record.minimum, now: now) else { continue }
            result[scope.hotelID] = record.minimum
        }
        return result
    }
    private var lastTrim = Date.distantPast
    private func persistDisplay(_ snapshot: NuiteeRateSnapshot, scope: NuiteeRateScope) {
        guard let url = displayURL(scope) else { return }
        if snapshot.isConfirmedEmpty { try? FileManager.default.removeItem(at: url); return }
        guard let rate = snapshot.minimum(hotelID: scope.hotelID), validDisplay(rate, now: Date()) else { return }
        // Only a display estimate. No offer IDs, payment tokens or bookable data on disk.
        let display = NuiteeHotelMinimumRate(hotelId: rate.hotelId, price: rate.price, currency: rate.currency, offerId: nil, verifiedAt: rate.verifiedAt, roomId: rate.roomId, roomName: rate.roomName)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(DisplayRecord(scope: scope, minimum: display, sandbox: snapshot.envelope.sandbox)).write(to: url, options: .atomic)
            let now = Date()
            if now.timeIntervalSince(lastTrim) > 300 {
                lastTrim = now
                let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
                let ordered = files.compactMap { file -> (URL, Date)? in
                    guard let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return nil }; return (file,date)
                }.sorted { $0.1 > $1.1 }
                for (index, file) in ordered.enumerated() where index >= 500 || now.timeIntervalSince(file.1) > 900 { try? FileManager.default.removeItem(at: file.0) }
            }
        } catch { /* Cache failure is not a search failure. */ }
    }
    private var entries: [NuiteeRateScope: NuiteeRateSnapshot] = [:]
    private var pending: [NuiteeRateScope: Task<NuiteeRateSnapshot, Error>] = [:]

    private var active = 0
    private var catalogueActive = 0
    private struct Waiter { let interactive: Bool; let continuation: CheckedContinuation<Void, Error> }
    private var waiters: [Waiter] = []
    private func acquire(interactive: Bool) async throws {
        if active < 4 && (interactive || catalogueActive < 3) {
            active += 1; if !interactive { catalogueActive += 1 }; return
        }
        guard waiters.count < 32 else { throw NuiteeRateSnapshotError.overloaded }
        try await withCheckedThrowingContinuation { waiters.append(.init(interactive: interactive, continuation: $0)) }
    }
    private func release(interactive: Bool) {
        active -= 1; if !interactive { catalogueActive -= 1 }
        while active < 4 {
            guard let index = waiters.firstIndex(where: { $0.interactive }) ?? (catalogueActive < 3 && !waiters.isEmpty ? 0 : nil) else { break }
            let next = waiters.remove(at: index)
            active += 1; if !next.interactive { catalogueActive += 1 }
            next.continuation.resume()
        }
    }

    func previous(_ scope: NuiteeRateScope) -> NuiteeRateSnapshot? {
        guard let snapshot = entries[scope], Date().timeIntervalSince(snapshot.receivedAt) < 900 else { return nil }
        return snapshot
    }

    func load(_ scope: NuiteeRateScope, force: Bool = false, interactive: Bool = true,
              fetch: @escaping @Sendable () async throws -> NuiteeRatesEnvelope) async throws -> NuiteeRateSnapshot {
        if let task = pending[scope] { return try await task.value }
        if !force, let value = entries[scope], value.isFresh() { return value }
        let task = Task<NuiteeRateSnapshot, Error> {
            defer { pending[scope] = nil }
            try await acquire(interactive: interactive)
            defer { release(interactive: interactive) }
            let result = try await fetch()
            guard scope.matches(result) else { throw NuiteeRateSnapshotError.mismatchedScope }
            let now = Date()
            let sourceTime = result.observedAt.map { Date(timeIntervalSince1970: $0 / 1000) }
            let snapshot = NuiteeRateSnapshot(envelope: result, receivedAt: min(now, sourceTime ?? (result.cached ? now.addingTimeInterval(-300) : now)))
            guard !snapshot.rates.isEmpty || snapshot.isConfirmedEmpty else { throw NuiteeRateSnapshotError.incompleteOffers }
            // Commit before any joined caller can return.
            if entries.count >= 500, entries[scope] == nil,
               let oldest = entries.min(by: { $0.value.receivedAt < $1.value.receivedAt })?.key { entries[oldest] = nil }
            entries[scope] = snapshot
            persistDisplay(snapshot, scope: scope)
            return snapshot
        }
        pending[scope] = task
        return try await task.value
    }
}
