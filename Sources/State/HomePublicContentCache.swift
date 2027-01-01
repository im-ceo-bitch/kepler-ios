import Foundation

/// Coalesce published package reads across the client. Hotel results and rates
/// have a separate lifecycle in NuiteeCatalogModel.
@MainActor
final class HomePublicContentCache {
    static let shared = HomePublicContentCache()
    struct PackageResult {
        let values: [StorefrontServerPackageSnapshot]
        let incomplete: Bool
        let failed: Bool
    }
    private struct PackageEntry { let validUntil: Date; let result: PackageResult }
    private var packageEntries: [String: PackageEntry] = [:]
    private var packageTasks: [String: Task<PackageResult, Never>] = [:]

    func packages(origin: String, force: Bool = false) async -> PackageResult {
        let key = origin.uppercased()
        if let task = packageTasks[key] { return await task.value }
        if !force, let entry = packageEntries[key], Date() < entry.validUntil { return entry.result }
        let task = Task { @MainActor () -> PackageResult in
            defer { packageTasks[key] = nil }
            // Use the two existing server registries; no parallel client quote generation.
            async let hotelPage = Self.page(mode: "hotel-first", origin: key)
            async let flightPage = Self.page(mode: "flight-first", origin: key)
            let (hotel, flight) = await (hotelPage, flightPage)
            let now = Date()
            let pages = [hotel, flight].compactMap { $0 }.filter { page in
                guard let value = page.expiresAt, let expiry = IumrahDiscoveryPolicy.timestamp(value) else { return true }
                return expiry > now
            }
            let result = PackageResult(values: pages.flatMap(\.items),
                incomplete: pages.count < 2 || pages.contains { !$0.complete || $0.refreshRecommended || $0.totalItemCount > $0.items.count },
                failed: pages.isEmpty)
            if packageEntries.count >= 8 { packageEntries.removeAll() }
            // Failed or partially failed reads should remain immediately retryable.
            if pages.count == 2 {
                let expiry = pages.compactMap { $0.expiresAt.flatMap(IumrahDiscoveryPolicy.timestamp) }.min() ?? now.addingTimeInterval(300)
                packageEntries[key] = .init(validUntil: min(expiry, now.addingTimeInterval(300)), result: result)
            }
            else { packageEntries.removeValue(forKey: key) }
            return result
        }
        packageTasks[key] = task
        return await task.value
    }

    private static func page(mode: String, origin: String) async -> StorefrontServerPackagesPage? {
        try? await HotelStorefrontService().serverPackagesPage(mode: mode, origin: origin)
    }
}
