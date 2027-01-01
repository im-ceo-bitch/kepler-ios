import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

enum FamilyPackagePurpose: String, Sendable {
    case save, repeatTrip = "repeat"
    var right: FamilyRight { self == .save ? .saveTemplate : .repeatTrip }
}

extension FamilyPackageTemplate {
    /// Validate the response independently of the button that issued the request.
    /// Access to a hotel or a flight alone does not disclose stay length or airports.
    func allowed(by grant: FamilyGrant) -> Bool {
        guard valid && grant.isValid else { return false }
        if !grant.allows(.route) {
            guard route.isEmpty, nights == nil, hotels.allSatisfy({ $0.nights == nil }),
                  flights.allSatisfy({ $0.origin == nil && $0.destination == nil }) else { return false }
        }
        return (flights.isEmpty || grant.allows(.flights)) &&
            (hotels.isEmpty || grant.allows(.hotels)) &&
            (transfers.isEmpty || grant.allows(.transfers)) &&
            (guide == nil || grant.allows(.guide)) && (extras.isEmpty || grant.allows(.extras))
    }
}

struct FamilySavedPackage: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let template: FamilyPackageTemplate
    let canRepeat: Bool
}

/// The shelf is local, private to this installation and account. No invitation,
/// booking, traveler, session secret or live price is written to a saved entry.
/// All read-modify-writes are serialized across the app's windows.
@MainActor
final class FamilyPackageShelf {
    private typealias Entries = [String: [FamilySavedPackage]]
    private let url: URL?
    private var memory: Entries = [:]

    init(url: URL? = nil) { self.url = url }

    static func installed() -> FamilyPackageShelf {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return .init(url: folder.appendingPathComponent("FamilySelections", isDirectory: true)
            .appendingPathComponent("v1.json"))
    }

    enum Scope: Equatable {
        case account(String)
        case guest(String)
    }

    private func bucket(_ scope: Scope) throws -> String {
        let payload: String
        switch scope {
        case .guest(let value) where !value.isEmpty: payload = "guest/" + value
        case .account(let value) where !value.isEmpty: payload = "account/" + value
        default: throw FamilyAccessError.unavailable
        }
        #if canImport(CryptoKit)
        return SHA256.hash(data: Data(payload.utf8)).map { String(format: "%02x", $0) }.joined()
        #else
        // Non-Apple tests have no Keychain or CryptoKit. Never put a plain key on disk.
        guard url == nil else { throw FamilyAccessError.unavailable }
        return payload
        #endif
    }

    func packages(for scope: Scope) throws -> [FamilySavedPackage] {
        try read()[bucket(scope)] ?? []
    }

    func save(_ template: FamilyPackageTemplate, repeatable: Bool, in scope: Scope) throws -> FamilySavedPackage {
        guard template.valid else { throw FamilyAccessError.invalid }
        let key = try bucket(scope)
        var all = try read()
        if let existing = all[key]?.first(where: { $0.template == template && $0.canRepeat == repeatable }) {
            return existing
        }
        let entry = FamilySavedPackage(id: UUID(), template: template, canRepeat: repeatable)
        all[key, default: []].insert(entry, at: 0)
        try write(all)
        return entry
    }

    func remove(_ id: UUID, from scope: Scope) throws {
        let key = try bucket(scope)
        var all = try read()
        all[key]?.removeAll { $0.id == id }
        if all[key]?.isEmpty == true { all[key] = nil }
        try write(all)
    }

    /// Called for the same guest key that the server just upgraded. Consume the
    /// guest shelf and publish the account shelf together, including after a retry.
    func claim(guest: String, for owner: String) throws {
        let before = try bucket(.guest(guest))
        let after = try bucket(.account(owner))
        var all = try read()
        guard let guestEntries = all.removeValue(forKey: before), !guestEntries.isEmpty else { return }
        let existing = all[after] ?? []
        let additions = guestEntries.filter { entry in
            !existing.contains { $0.template == entry.template && $0.canRepeat == entry.canRepeat }
        }
        all[after] = additions + existing
        try write(all)
    }

    private func read() throws -> Entries {
        guard let url else { return memory }
        do {
            let data = try Data(contentsOf: url)
            let values = try JSONDecoder().decode(Entries.self, from: data)
            guard values.values.allSatisfy({ Set($0.map(\.id)).count == $0.count }) else {
                throw FamilyAccessError.unavailable
            }
            return values
        } catch CocoaError.fileReadNoSuchFile { return [:] }
    }

    private func write(_ entries: Entries) throws {
        guard let url else { memory = entries; return }
        let data = try JSONEncoder().encode(entries)
        var folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS)
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try folder.setResourceValues(attributes)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }
}
