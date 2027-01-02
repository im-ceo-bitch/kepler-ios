#if IUMRAH_AI_PILOT
import Foundation

enum IumrahAIPilotAccess {
    static func valid(id: String, token: String) -> Bool {
        id.utf8.count == 16 && token.utf8.count == 43 &&
        id.range(of: #"^IUM-[0-9]{4}-[A-Z2-9]{7}$"#, options: .regularExpression) != nil &&
        token.range(of: #"^[A-Za-z0-9_-]{43}$"#, options: .regularExpression) != nil
    }

    /// A device clock skew must never extend a test grant. Both independently
    /// authorized reads must agree on the same short-lived credential.
    static func deadline(bookingObserved: String, tripObserved: String, bookingExpiry: Int, tripExpiry: Int,
                         now: Date, requested: Date) -> Date? {
        guard bookingExpiry == tripExpiry,
              let first = IumrahFlightIntelligencePolicy.date(bookingObserved),
              let last = IumrahFlightIntelligencePolicy.date(tripObserved),
              (-60...60).contains(now.timeIntervalSince(first)),
              (-60...60).contains(now.timeIntervalSince(last)),
              (0...60).contains(now.timeIntervalSince(requested)) else { return nil }
        let expiry = Date(timeIntervalSince1970: Double(bookingExpiry))
        let lifetime = expiry.timeIntervalSince(max(first, last))
        guard lifetime > 0, lifetime <= 3600 else { return nil }
        let cutoff = min(expiry, requested.addingTimeInterval(lifetime))
        return cutoff > now ? cutoff : nil
    }
}
#endif
