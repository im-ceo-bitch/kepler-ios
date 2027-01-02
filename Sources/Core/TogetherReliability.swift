import Foundation

/// No URL, booking, mode or destination supplied by the notification is trusted.
struct TogetherAlertReceipt: Equatable {
    let event: String
    let received: Date

    static func matches(_ payload: [AnyHashable: Any]) -> Bool {
        payload["type"] as? String == "family_together"
    }

    init?(_ payload: [AnyHashable: Any], now: Date = .now) {
        guard Self.matches(payload), let raw = payload["eventID"] as? String,
              raw.utf8.count == 36, let uuid = UUID(uuidString: raw),
              uuid.uuidString.lowercased() == raw.lowercased() else { return nil }
        event = uuid.uuidString.lowercased()
        received = now
    }

    func valid(at now: Date) -> Bool { (0..<600).contains(now.timeIntervalSince(received)) }

    func room(from result: TogetherResponse, now: Date = .now) -> TogetherRoom? {
        guard valid(at: now), result.ok, let room = result.room?.visible(at: now),
              let me = room.members.first(where: { $0.id == room.me }) else { return nil }
        switch result.kind {
        case "askSound": return me.soundFrom == nil ? nil : room
        case "askNearby": return me.nearbyFrom == nil ? nil : room
        case "help": return room.members.contains { $0.id != me.id && $0.signal == "help" } ? room : nil
        case "meeting": return room.meeting == nil ? nil : room
        default: return nil
        }
    }
}

struct TogetherAlertInbox {
    private var opened: [String] = []
    private(set) var pending: TogetherAlertReceipt?

    mutating func open(_ item: TogetherAlertReceipt) -> Bool {
        guard !opened.contains(item.event) else { return false }
        opened = Array(opened.suffix(31)) + [item.event]
        pending = item
        return true
    }

    mutating func clear(_ item: TogetherAlertReceipt) {
        if pending == item { pending = nil }
    }
}

enum TogetherCadence {
    static func poll(nearby: Bool, visible: Bool, sending: Bool, lowPower: Bool) -> Int {
        if nearby { return lowPower ? 6 : 4 }
        if visible { return lowPower ? 16 : 8 }
        if sending { return lowPower ? 45 : 30 }
        return lowPower ? 120 : 60
    }

    static func retry(_ failures: Int, jitter: Int = Int.random(in: 0...2)) -> Int {
        min(60, (2 << min(5, max(0, failures - 1))) + min(2, max(0, jitter)))
    }
}

/// The installation capability can only unregister notifications. The ledger
/// contains neither login/guest credentials nor APNs tokens, receipts or rooms.
struct TogetherAlertLedger: Codable, Equatable {
    let installation: String
    private(set) var revision: Int64 = 0
    private(set) var subscriber: String?
    private(set) var revoking = false

    mutating func optIn(_ scope: String) {
        subscriber = scope
        revoking = false
    }

    mutating func optOut() {
        revoking = revoking || subscriber != nil
        subscriber = nil
    }

    mutating func issue() throws -> Int64 {
        guard revision >= 0, revision < 9_007_199_254_740_991 else { throw FamilyAccessError.invalid }
        revision += 1
        return revision
    }

    mutating func acknowledge(_ serial: Int64) {
        if revoking && revision == serial { revoking = false }
    }

    static func load(_ url: URL) throws -> Self? {
        do {
            let item = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
            guard IumrahFamilyPolicy.invite(item.installation), item.revision >= 0,
                  !item.revoking || item.subscriber == nil else { throw FamilyAccessError.invalid }
            return item
        } catch CocoaError.fileReadNoSuchFile { return nil }
    }

    func persist(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
        var file = url
        try JSONEncoder().encode(self).write(to: file, options: [.atomic, .completeFileProtection])
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try file.setResourceValues(flags)
        #else
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
        #endif
    }
}
