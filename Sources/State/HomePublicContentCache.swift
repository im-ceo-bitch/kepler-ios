import Foundation

/// Public, non-sensitive discovery cache. Only reads existing published offers
/// and catalogue metadata; never requests a package generation or live rate scan.
@MainActor
final class HomePublicContentCache {
    static let shared = HomePublicContentCache()
    struct PackageResult {
        let values: [StorefrontServerPackageSnapshot]
        let incomplete: Bool
        let failed: Bool
    }
    private struct PackageEntry { let validUntil: Date; let result: PackageResult }
    private struct HotelEntry { let date: Date; let value: NuiteeHotelListEnvelope? }
    private var packageEntries: [String: PackageEntry] = [:]
    private var packageTasks: [String: Task<PackageResult, Never>] = [:]
    private var hotelEntries: [String: HotelEntry] = [:]
    private var hotelTasks: [String: Task<NuiteeHotelListEnvelope?, Never>] = [:]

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

    func hotels(city: String, checkin: Date, nights: Int, adults: Int) async -> NuiteeHotelListEnvelope? {
        let checkout = Calendar.current.date(byAdding: .day, value: nights, to: checkin) ?? checkin
        let key = [city, SmartConfiguratorPreferences.key(checkin), SmartConfiguratorPreferences.key(checkout), String(adults)].joined(separator: "-")
        if let entry = hotelEntries[key], Date().timeIntervalSince(entry.date) < 900 { return entry.value }
        if let task = hotelTasks[key] { return await task.value }
        let task = Task { @MainActor () -> NuiteeHotelListEnvelope? in
            defer { hotelTasks[key] = nil }
            let service = NuiteeHotelService()
            let rates = await service.cachedHotels(city: city, checkin: checkin, checkout: checkout, adults: adults)
            let catalogue = await service.cachedHotels(city: city, checkin: checkin, checkout: checkout, adults: adults, catalogOnly: true)
            var result = rates ?? catalogue
            if result == nil {
                result = try? await service.hotels(city: city, checkin: checkin, checkout: checkout, adults: adults, catalogOnly: true, smartTimeout: true)
            }
            if hotelEntries.count >= 8 { hotelEntries.removeAll() }
            hotelEntries[key] = .init(date: Date(), value: result)
            return result
        }
        hotelTasks[key] = task
        return await task.value
    }
}
