import Foundation

/// Read-only presentation rules. The backend remains the authority for payment,
/// availability and document publication. No timer advances a booking status.
enum IumrahBookingExperiencePolicy {
    enum CheckoutState: Equatable { case unavailable, verification, payment, other, conflict }
    enum ReceiptState: Equatable { case none, reviewing, approved, rejected, unknown }

    static func checkoutState(phase: IumrahJourneyPhase?, checkoutStatus: String?) -> CheckoutState {
        guard let phase, let checkoutStatus else { return .unavailable }
        guard IumrahJourneyBookingStatus(checkoutStatus).phase == phase else { return .conflict }
        switch phase {
        case .verification: return .verification
        case .payment: return .payment
        default: return .other
        }
    }
    static func receiptState(statuses: [String], received: Bool) -> ReceiptState {
        let normalized = statuses.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        if normalized.contains("approved") { return .approved }
        if !normalized.isEmpty && normalized.allSatisfy({ ["rejected", "declined"].contains($0) }) { return .rejected }
        if received || normalized.contains(where: { ["pending", "submitted", "reviewing", "under_review"].contains($0) }) { return .reviewing }
        if normalized.isEmpty { return .none }
        return .unknown
    }
    static func canSubmitReceipt(state: CheckoutState, accountMatches: Bool, hasToken: Bool, methodAvailable: Bool, hasAuthoritativeAmount: Bool, receiptCount: Int, received: Bool) -> Bool {
        state == .payment && accountMatches && hasToken && methodAvailable && hasAuthoritativeAmount && receiptCount == 0 && !received
    }
    static func validMoney(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value >= 0 else { return nil }; return value
    }
    static func passportProgress(expected: Int, returned: Int?, attached: Int?) -> (attached: Int, expected: Int)? {
        guard expected > 0, let returned, let attached, returned == expected, (0...returned).contains(attached) else { return nil }
        return (attached, expected)
    }
    static func parseDate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = f.date(from: raw) { return date }
        f.formatOptions = [.withInternetDateTime]; return f.date(from: raw)
    }
    static func remaining(until: Date, now: Date) -> Int {
        let seconds = until.timeIntervalSince(now)
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return Int(min(seconds.rounded(.up), Double(Int32.max)))
    }
}
