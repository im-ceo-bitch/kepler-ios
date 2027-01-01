import Foundation

/// Local checks keep unrelated bookings out of the picker. The server still
/// authenticates the owner and validates the booking on every operation.
enum FamilySenderPolicy {
    static func eligible(bookingID: String, status: String, owner: String?,
                         accountOwner: String?, verifiedByAccount: Bool) -> Bool {
        guard !bookingID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let accountOwner, !accountOwner.isEmpty,
              IumrahFamilyPolicy.active(status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
        else { return false }
        // A recovered guest proof alone never implies ownership. A missing
        // owner can be resolved only by the authenticated list of bookings.
        guard let owner else { return verifiedByAccount }
        return IumrahSeamlessBookingPolicy.sameIdentity(owner, accountOwner)
    }

    static func contact(_ raw: String, phone: Bool) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if phone {
            guard value.first == "+" else { return nil }
            var digits = ""
            for ch in value.dropFirst() {
                if " -()".contains(ch) { continue }
                guard let number = ch.wholeNumberValue, ch.isNumber, (0...9).contains(number) else { return nil }
                digits += String(number)
            }
            guard (8...15).contains(digits.count), digits.first != "0" else { return nil }
            return "+" + digits
        }
        guard value.utf8.count <= 254,
              value.range(of: #"^[^@\s]+@[^@\s.]+(?:\.[^@\s.]+)+$"#, options: .regularExpression) != nil
        else { return nil }
        return value.lowercased()
    }

    static func digits(_ raw: String) -> String {
        raw.compactMap { character -> String? in
            guard let n = character.wholeNumberValue, (0...9).contains(n) else { return nil }
            return String(n)
        }.prefix(6).joined()
    }

    static func state(_ state: String, deadline: Double, now: Date = .now) -> String {
        guard state == "issued" || state == "pending" else { return state }
        return deadline.isFinite && deadline > now.timeIntervalSince1970 * 1000 ? state : "expired"
    }

    static func shareURL(_ code: String) -> URL? {
        guard IumrahFamilyPolicy.invite(code) else { return nil }
        return URL(string: "https://iumrah.app/family/invite/" + code)
    }
}

extension FamilySenderPolicy {
    // Mirror the server's scalar limit and strip controls that could disguise
    // a private alias as a different contact or change the surrounding layout.
    static func cleanLabel(_ raw: String) -> String {
        let scalars = raw.unicodeScalars.filter { scalar in
            switch scalar.value {
            case 0...31, 127...159, 0x2028...0x202e, 0x2066...0x2069: return false
            default: return true
            }
        }
        return String(String.UnicodeScalarView(scalars.prefix(40)))
    }

    static func validThrough(_ duration: FamilyDuration, tripEnd: String, now: Date = .now) -> Double? {
        let lastDay = tripEnd.prefix(10) + "T23:59:59+03:00"
        guard let end = ISO8601DateFormatter().date(from: String(lastDay)) else { return nil }
        switch duration {
        case .day: return min(now.addingTimeInterval(86_400), end).timeIntervalSince1970 * 1000
        case .week: return min(now.addingTimeInterval(604_800), end).timeIntervalSince1970 * 1000
        case .trip: return end.timeIntervalSince1970 * 1000
        }
    }
}
