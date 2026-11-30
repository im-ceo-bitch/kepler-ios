import Foundation

/// Exact stay identity. Language is presentation only; a translation cannot
/// invalidate the monetary offers or trigger a second supplier search.
struct NuiteeRateScope: Hashable, Sendable {
    let hotelID: String
    let checkin: String
    let checkout: String
    let adults: Int
    let children: [Int]

    func matches(_ value: NuiteeRatesEnvelope) -> Bool {
        value.ok && value.checkin == checkin && value.checkout == checkout && value.adults == adults
            && (value.hotelId == nil || value.hotelId == hotelID)
            && (value.children == nil || value.children == children)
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
        return age >= 0 && age < 300
    }
    func minimum(hotelID: String) -> NuiteeHotelMinimumRate? {
        rates.first.map { .init(hotelId: hotelID, price: $0.price, currency: $0.currency, offerId: $0.offerId, verifiedAt: receivedAt) }
    }
}

enum NuiteeRateSnapshotError: LocalizedError {
    case mismatchedScope, incompleteOffers
    var errorDescription: String? { "Invalid or incomplete room-rate response" }
}

/// Memory only: no booking tokens are persisted to disk. Catalogue and detail
/// join the same request; neither is allowed to replace valid offers with an error.
actor NuiteeRateSnapshotStore {
    static let shared = NuiteeRateSnapshotStore()
    private var entries: [NuiteeRateScope: NuiteeRateSnapshot] = [:]
    private var pending: [NuiteeRateScope: Task<NuiteeRateSnapshot, Error>] = [:]

    func previous(_ scope: NuiteeRateScope) -> NuiteeRateSnapshot? { entries[scope] }

    func load(_ scope: NuiteeRateScope, force: Bool = false,
              fetch: @escaping @Sendable () async throws -> NuiteeRatesEnvelope) async throws -> NuiteeRateSnapshot {
        if let task = pending[scope] { return try await task.value }
        if !force, let value = entries[scope], value.isFresh() { return value }
        let task = Task<NuiteeRateSnapshot, Error> {
            defer { pending[scope] = nil }
            let result = try await fetch()
            guard scope.matches(result) else { throw NuiteeRateSnapshotError.mismatchedScope }
            let snapshot = NuiteeRateSnapshot(envelope: result, receivedAt: Date())
            guard !snapshot.rates.isEmpty || snapshot.isConfirmedEmpty else { throw NuiteeRateSnapshotError.incompleteOffers }
            // Commit before any joined caller can return.
            if entries.count >= 500, entries[scope] == nil,
               let oldest = entries.min(by: { $0.value.receivedAt < $1.value.receivedAt })?.key { entries[oldest] = nil }
            entries[scope] = snapshot
            return snapshot
        }
        pending[scope] = task
        return try await task.value
    }
}
