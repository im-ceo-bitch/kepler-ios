import Foundation

/// This queue holds no credential, contact, name or travel record. It only
/// records unsent revoke intents. Requests still require this owner's session.
@MainActor
final class FamilyRevocationQueue {
    private typealias Entries = [String: Set<String>]
    private var memory: Entries = [:]
    private let url: URL?

    init(url: URL? = nil) { self.url = url }

    static func installed() -> FamilyRevocationQueue {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        return FamilyRevocationQueue(url: folder?.appendingPathComponent(".family-revocations-v3"))
    }

    private func read() throws -> Entries {
        guard let url else { return memory }
        do { return try JSONDecoder().decode(Entries.self, from: Data(contentsOf: url)) }
        catch CocoaError.fileReadNoSuchFile { return [:] }
    }

    func pending(for owner: String) throws -> Set<String> { try read()[owner] ?? [] }

    func set(_ id: String, pending: Bool, for owner: String) throws {
        var entries = try read()
        if pending { entries[owner, default: []].insert(id) }
        else {
            entries[owner]?.remove(id)
            if entries[owner]?.isEmpty == true { entries[owner] = nil }
        }
        guard var url else { memory = entries; return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
        try JSONEncoder().encode(entries).write(to: url, options: [.atomic, .completeFileProtection])
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try url.setResourceValues(attributes)
        #else
        try JSONEncoder().encode(entries).write(to: url, options: .atomic)
        #endif
    }
}

/// Stopping must survive connectivity loss, account changes and relaunch.
/// A key identifies a send attempt, never grants access. No location, phone,
/// user token, passenger, booking or invitation URL is stored here.
struct FamilyStopIntent: Codable, Hashable, Sendable {
    let id: String
    let revision: Int
    let key: String?
    let until: Double

    init(room: String, key: String?, until: Double) {
        id = room
        revision = 0
        self.key = key
        self.until = until
    }

    init(item: FamilyAccessItem, key: String?, until: Date) {
        id = item.id
        revision = item.revision
        self.key = key
        self.until = (until.timeIntervalSince1970 * 1000).rounded()
    }
}

@MainActor
final class FamilyStopQueue {
    private typealias Entries = [String: Set<FamilyStopIntent>]
    private var additions: Entries = [:]
    private var removals: Entries = [:]
    private let url: URL?
    init(url: URL? = nil) { self.url = url }

    static func installed() -> FamilyStopQueue {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        return FamilyStopQueue(url: base?.appendingPathComponent(".family-location-stops-v1"))
    }

    func pending(for owner: String) -> Set<FamilyStopIntent> {
        // Keep a new stop in memory even if a locked file cannot be read yet.
        do { return try flush()[owner] ?? [] }
        catch { return additions[owner] ?? [] }
    }

    func set(_ intent: FamilyStopIntent, pending: Bool, for owner: String) {
        if pending {
            additions[owner, default: []].insert(intent)
            removals[owner]?.remove(intent)
        } else {
            additions[owner]?.remove(intent)
            removals[owner, default: []].insert(intent)
        }
        _ = try? flush()
    }

    private func flush() throws -> Entries {
        var entries: Entries = [:]
        if let url {
            do { entries = try JSONDecoder().decode(Entries.self, from: Data(contentsOf: url)) }
            catch CocoaError.fileReadNoSuchFile {}
        }
        let original = entries
        for (owner, rows) in additions { entries[owner, default: []].formUnion(rows) }
        for (owner, rows) in removals { entries[owner]?.subtract(rows) }
        let now = Date().timeIntervalSince1970 * 1000
        entries = entries.compactMapValues { rows in
            let active = rows.filter { $0.until > now }
            return active.isEmpty ? nil : active
        }
        guard var url else { additions = entries; removals = [:]; return entries }
        if original != entries {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            #if os(iOS)
            try JSONEncoder().encode(entries).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try url.setResourceValues(attributes)
            #else
            try JSONEncoder().encode(entries).write(to: url, options: .atomic)
            #endif
        }
        additions = [:]
        removals = [:]
        return entries
    }
}
