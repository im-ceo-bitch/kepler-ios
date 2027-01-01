"""Run the production package state machine and public cache against an in-memory transport."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1] / 'Sources'
model = (root / 'Views/Tabs/IumrahPackageCatalog.swift').read_text().split('struct IumrahPackageCatalog: View')[0]
model = model.replace('import SwiftUI', 'import Foundation').replace(': ObservableObject', '').replace('@Published ', '')
policy = (root / 'Core/IumrahDiscoveryPolicy.swift').read_text()
cache = (root / 'State/HomePublicContentCache.swift').read_text()
fixture = r"""
enum FlightReferenceCatalog {
    static func timeZone(for: String) -> TimeZone? { TimeZone(secondsFromGMT: 0) }
}
struct StorefrontServerPackageSnapshot {
    struct Leg { let origin, destination, departureAt: String; let stops: Int }
    let id, originCode, startDate, endDate: String
    let totalDays: Int
    let status = "ready", currency = "USD"
    let pricePerPerson: Decimal? = 750
    let outbound, inbound: Leg
    init(_ origin: String, _ days: Int, _ code: String, stops: Int = 0) {
        id = code; originCode = origin; totalDays = days
        let departure = Date().addingTimeInterval(86400 * 3)
        let formatter = ISO8601DateFormatter()
        startDate = formatter.string(from: departure)
        endDate = formatter.string(from: departure.addingTimeInterval(86400 * Double(days)))
        outbound = .init(origin: origin, destination: "JED", departureAt: startDate, stops: stops)
        inbound = .init(origin: "MED", destination: origin, departureAt: endDate, stops: 0)
    }
}
struct StorefrontServerPackagesPage {
    var expiresAt: String? = nil
    let complete = true, refreshRecommended = false
    let items: [StorefrontServerPackageSnapshot]
    var totalItemCount: Int { items.count }
}
@MainActor struct HotelStorefrontService {
    static var requests = [String]()
    static var offline = false
    static var holdOrigin: String?
    func serverPackagesPage(mode: String, origin: String) async throws -> StorefrontServerPackagesPage {
        Self.requests.append(origin + "/" + mode)
        while Self.holdOrigin == origin { await Task.yield() }
        if Self.offline { throw URLError(.notConnectedToInternet) }
        return .init(items: [
            .init(origin, 7, "1111111111"), .init(origin, 3, "2222222222"),
            .init("XXX", 5, "3333333333"), .init(origin, 5, "4444444444", stops: 1)
        ])
    }
}
@main struct TestCatalog {
    @MainActor static func main() async {
        typealias API = HotelStorefrontService
        let model = IumrahPackageCatalogModel()
        async let first: Void = model.load(origin: "TAS")
        async let second: Void = model.load(origin: "TAS")
        _ = await (first, second)
        precondition(API.requests.sorted() == ["TAS/flight-first", "TAS/hotel-first"])
        precondition(model.items.map(\.totalDays) == [3,7])
        for _ in 0..<20 {
            await model.load(origin: "TAS")
            model.requestedDuration = 7
            precondition(model.items.map(\.totalDays) == [7])
            model.requestedDuration = 5
            precondition(model.items.isEmpty)
            model.requestedDuration = nil
        }
        precondition(API.requests.count == 2)
        API.holdOrigin = "SKD"
        let stale = Task { await model.load(origin: "SKD") }
        while API.requests.count < 4 { await Task.yield() }
        await model.load(origin: "TAS")
        API.holdOrigin = nil
        await stale.value
        precondition(model.loadedOrigin == "TAS" && API.requests.count == 4)
        await model.load(origin: "SKD")
        precondition(model.loadedOrigin == "SKD" && API.requests.count == 4)
        precondition(model.items.map(\.originCode) == ["SKD", "SKD"])
        API.offline = true
        await model.load(origin: "SKD", force: true)
        precondition(API.requests.count == 6 && model.failed && model.items.count == 2)
        await model.load(origin: "TAS")
        precondition(model.failed == false && model.items.map(\.originCode) == ["TAS", "TAS"])
        API.offline = false
        await model.load(origin: "TAS", force: true)
        precondition(API.requests.count == 8 && !model.failed && !model.incomplete)
        print("PASS: concurrent loads, 20 re-entries, local filters, stale response, cache reuse, offline refresh and recovery")
    }
}
"""
with tempfile.TemporaryDirectory() as tmp:
    file = Path(tmp) / 'Catalog.swift'
    exe = file.with_suffix('')
    file.write_text('\n'.join([policy, model, cache, fixture]))
    subprocess.run(['swiftc', '-parse-as-library', '-swift-version', '5', str(file), '-o', str(exe)], check=True, timeout=70)
    subprocess.run([str(exe)], check=True, timeout=20)
