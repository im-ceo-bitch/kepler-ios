import Foundation

private actor Counter {
    var count = 0
    func increment() { count += 1 }
}

@main struct NuiteeRateSnapshotSmoke {
    static func main() async throws {
        let scope = NuiteeRateScope(hotelID: "lp1", checkin: "2026-12-10", checkout: "2026-12-14", adults: 2, children: [7])
        let base = """
        {"ok":true,"sandbox":false,"hotelId":"lp1","checkin":"2026-12-10","checkout":"2026-12-14","adults":2,"children":[7],"cached":false,"availabilityConfirmed":true,"rates":[RATES]}
        """
        let a = """
        {"offerId":"a","roomId":"101","roomName":"Twin","mealPlan":"Room Only","price":315.45,"currency":"USD","refundable":false,"cancellationTag":"NRFN","cancellationDescription":"","cancellationDeadlines":[],"chargeOnArrival":[]}
        """
        let b = a.replacingOccurrences(of: "\"a\"", with: "\"b\"").replacingOccurrences(of: "315.45", with: "1266.22")
        let invalid = a.replacingOccurrences(of: "315.45", with: "null")
        func decode(_ content: String) throws -> NuiteeRatesEnvelope {
            try JSONDecoder().decode(NuiteeRatesEnvelope.self, from: Data(base.replacingOccurrences(of: "RATES", with: content).utf8))
        }
        let response = try decode([b, invalid, a, a].joined(separator: ","))
        func editedEnvelope(_ old: String, _ new: String) throws -> NuiteeRatesEnvelope {
            try JSONDecoder().decode(NuiteeRatesEnvelope.self, from: Data(base.replacingOccurrences(of: "RATES", with: a).replacingOccurrences(of: old, with: new).utf8))
        }
        let missingChildren = try editedEnvelope("\"children\":[7],", "")
        let wrongAdults = try editedEnvelope("\"adults\":2", "\"adults\":3")
        let wrongDates = try editedEnvelope("2026-12-14", "2026-12-15")
        let wrongHotel = try editedEnvelope("\"hotelId\":\"lp1\"", "\"hotelId\":\"lp2\"")
        precondition(!scope.matches(missingChildren) && !scope.matches(wrongAdults) && !scope.matches(wrongDates) && !scope.matches(wrongHotel))
        let adultOnly = NuiteeRateScope(hotelID: scope.hotelID, checkin: scope.checkin, checkout: scope.checkout, adults: scope.adults, children: [])
        precondition(adultOnly.matches(missingChildren))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let counter = Counter(), store = NuiteeRateSnapshotStore(directory: dir)
        let fetch: @Sendable () async throws -> NuiteeRatesEnvelope = {
            await counter.increment(); try await Task.sleep(nanoseconds: 30_000_000); return response
        }
        async let list = store.load(scope, fetch: fetch)
        async let detail = store.load(scope, fetch: fetch)
        let (l,d) = try await (list,detail)
        let requests = await counter.count
        precondition(requests == 1 && l.receivedAt == d.receivedAt)
        precondition(l.rates.count == 2 && d.rates.first?.roomId == "101")
        precondition(l.minimum(hotelID: "lp1")?.price == d.rates.first?.price)
        precondition(l.minimum(hotelID: "lp1")?.offerId == d.rates.first?.offerId)
        precondition(!d.isFresh(at: d.receivedAt.addingTimeInterval(301)))
        let restored = await NuiteeRateSnapshotStore(directory: dir).displayMinimums([scope])
        precondition(restored[scope.hotelID]?.price == 315.45 && restored[scope.hotelID]?.roomId == "101" && restored[scope.hotelID]?.offerId == nil)
        let sandbox = await NuiteeRateSnapshotStore(directory: dir).displayMinimums([scope], sandbox: true)
        precondition(sandbox.isEmpty)
        let expired = await NuiteeRateSnapshotStore(directory: dir).displayMinimums([scope], now: Date().addingTimeInterval(901))
        precondition(expired.isEmpty)
        let cached = try await store.load(scope, fetch: fetch)
        let requestsAfter = await counter.count
        precondition(requestsAfter == 1 && cached.receivedAt == l.receivedAt)
        let other = NuiteeRateScope(hotelID: "lp1", checkin: scope.checkin, checkout: scope.checkout, adults: 2, children: [8])
        do { _ = try await store.load(other, fetch: fetch); fatalError("accepted wrong occupancy") }
        catch NuiteeRateSnapshotError.mismatchedScope { }
        let wrong = NuiteeRateScope(hotelID: "lp2", checkin: scope.checkin, checkout: scope.checkout, adults: 2, children: [7])
        do { _ = try await store.load(wrong, fetch: fetch); fatalError("accepted wrong hotel") }
        catch NuiteeRateSnapshotError.mismatchedScope { }
        let damaged = try decode(invalid)
        precondition(damaged.rates.isEmpty && damaged.availabilityConfirmed == false)
        do { _ = try await store.load(scope, force: true) { damaged }; fatalError("accepted broken response") }
        catch NuiteeRateSnapshotError.incompleteOffers { }
        let retained = await store.previous(scope)
        precondition(retained?.rates == l.rates && retained?.receivedAt == l.receivedAt)
        let soldOut = try decode("")
        let empty = try await store.load(scope, force: true) { soldOut }
        precondition(empty.isConfirmedEmpty && empty.minimum(hotelID: "lp1") == nil)
        let latest = await store.previous(scope)
        precondition(latest?.rates.isEmpty == true)
        print("PASS: same list/detail offer, concurrent request coalescing, cache age, exact hotel/child scope, malformed sibling, failed refresh retention, confirmed sold-out")
    }
}
