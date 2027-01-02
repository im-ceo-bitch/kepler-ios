import Foundation

enum TogetherCalendar {
    static func day(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 10_800) ?? .gmt
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// This QR cannot be redeemed as a read-only observer invitation.
struct TogetherTicket: Equatable {
    private static let prefix = "iumrah://family/together/"
    let code: String
    let presentationID = UUID()
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.code == rhs.code }
    init?(code: String) {
        guard IumrahFamilyPolicy.invite(code) else { return nil }
        self.code = code
    }
    init?(scanned text: String) {
        guard text.hasPrefix(Self.prefix), text.utf8.count == Self.prefix.utf8.count + 64 else { return nil }
        self.init(code: String(text.dropFirst(Self.prefix.count)))
    }
    var link: String { Self.prefix + code }
}

struct TogetherCommand: Encodable {
    let action = "together"
    let op: String
    var roomID: String? = nil
    var target: String? = nil
    var label: String? = nil
    var kind: String? = nil
    var enabled: Bool? = nil
    var latitude: Double? = nil
    var longitude: Double? = nil
    var at: Double? = nil
    var bookingID: String? = nil
    var code: String? = nil
    var adult: Bool? = nil
    var requestKey: String? = nil
    var targets: [String]? = nil
    var until: Double? = nil
    var accuracyMeters: Double? = nil
    var measuredAt: Double? = nil
    var batteryPercent: Int? = nil
    var peer: String? = nil
    var installation: String? = nil
    var revision: Int64? = nil
    var token: String? = nil
    var environment: String? = nil
    var locale: String? = nil
    var eventID: String? = nil
}

struct TogetherResponse: Decodable {
    let ok: Bool
    let claimed: Bool?
    let rooms: [TogetherRoom]?
    let room: TogetherRoom?
    let code: String?
    let expiresAt: Double?
    let host: String?
    let peer: String?
    var kind: String? = nil
}

struct TogetherMeeting: Codable, Equatable {
    let latitude, longitude: Double
    let label: String
    let at: Double
}

struct TogetherMember: Codable, Identifiable, Equatable {
    let id, name: String
    var point: FamilySharedPoint?
    var until: Double?
    var signal: String?
    var signalAt: Double?
    let sound: Bool
    var soundFrom: String?
    var soundAt: Double?
    var nearbyFrom: String?
    var nearbyAt: Double?
}

struct TogetherRoom: Codable, Identifiable, Equatable {
    let id: String
    let bookingID: String?
    let me, owner: String
    let until: Double
    var members: [TogetherMember]
    var meeting: TogetherMeeting?

    func visible(at now: Date) -> Self? {
        let ms = now.timeIntervalSince1970 * 1000
        let ids = Set(members.map(\.id))
        guard ms < until, !id.isEmpty, !ids.contains(""), ids.count == members.count,
              ids.contains(me), ids.contains(owner), members.count <= 24,
              bookingID == nil || me == owner else { return nil }
        var result = self
        result.members = members.map { person in
            var item = person
            if let expiry = item.until, expiry > ms, expiry <= until {
                if item.point?.usable(at: now) != true { item.point = nil }
            } else {
                item.until = nil
                item.point = nil
            }
            if item.id != me || item.soundFrom == me || !ids.contains(item.soundFrom ?? "") || !item.sound ||
                (item.soundAt ?? 0) > ms + 10_000 ||
                (item.soundAt ?? 0) + 120_000 <= ms {
                item.soundFrom = nil
                item.soundAt = nil
            }
            if item.id != me || item.nearbyFrom == me || !ids.contains(item.nearbyFrom ?? "") ||
                (item.nearbyAt ?? 0) > ms + 10_000 ||
                (item.nearbyAt ?? 0) + 120_000 <= ms {
                item.nearbyFrom = nil
                item.nearbyAt = nil
            }
            if (item.signalAt ?? 0) > ms + 10_000 || (item.signalAt ?? 0) + 3_600_000 <= ms {
                item.signal = nil
                item.signalAt = nil
            }
            return item
        }
        if let pin = meeting, !(-90...90).contains(pin.latitude) || !(-180...180).contains(pin.longitude) {
            result.meeting = nil
        }
        return result
    }
}
