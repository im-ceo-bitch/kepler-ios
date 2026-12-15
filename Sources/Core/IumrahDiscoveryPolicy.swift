import Foundation

/// Read-only discovery policy. Never generates prices or mutates a booking.
enum IumrahDiscoveryPolicy {
    static let durations = [3, 5, 7, 14, 20]
    static let horizonDays = 60
    struct Offer: Equatable {
        let id: String
        let origin: String
        let outboundOrigin: String
        let inboundDestination: String
        let startDay: String
        let endDay: String
        let days: Int
        let status: String
        let currency: String
        let price: Decimal?
        let direct: Bool
    }
    static func dayKey(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
    static func date(_ day: String, timeZone: TimeZone) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        guard day.count == 10, let date = formatter.date(from: day), formatter.string(from: date) == day else { return nil }
        return date
    }
    static func timestamp(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }
    static func eligible(_ offer: Offer, origin: String, now: Date, timeZone: TimeZone) -> Bool {
        let code = origin.uppercased()
        guard offer.id.range(of: "^[0-9]{10}$", options: .regularExpression) != nil,
              offer.origin.uppercased() == code, offer.outboundOrigin.uppercased() == code,
              offer.inboundDestination.uppercased() == code,
              offer.status.lowercased() == "ready", offer.currency.uppercased() == "USD",
              let price = offer.price, !price.isNaN, price > 0, offer.direct,
              durations.contains(offer.days),
              let start = date(offer.startDay, timeZone: timeZone),
              let end = date(offer.endDay, timeZone: timeZone), end > start else { return false }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: now)
        guard let cutoff = calendar.date(byAdding: .day, value: horizonDays, to: today) else { return false }
        return start >= today && start < cutoff
    }
    /// Round-robin across durations so short and long packages are both discoverable.
    static func ranked(_ offers: [Offer], duration: Int?, limit: Int = 15) -> [Offer] {
        guard limit > 0 else { return [] }
        let ordered = offers.filter { duration == nil || $0.days == duration }.sorted {
            if $0.startDay != $1.startDay { return $0.startDay < $1.startDay }
            if $0.price != $1.price { return ($0.price ?? 0) < ($1.price ?? 0) }
            return $0.id < $1.id
        }
        var seen = Set<String>()
        let unique = ordered.filter { seen.insert($0.id).inserted }
        if duration != nil { return Array(unique.prefix(limit)) }
        let groups = durations.map { day in unique.filter { $0.days == day } }
        var result: [Offer] = []
        let count = groups.map(\.count).max() ?? 0
        for index in 0..<count {
            for group in groups where group.indices.contains(index) {
                result.append(group[index])
                if result.count == limit { return result }
            }
        }
        return result
    }
    static func durationTitle(_ days: Int) -> String { "\(days) " + (days == 3 ? "дня" : "дней") }
}
