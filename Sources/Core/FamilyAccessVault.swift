import Foundation
#if canImport(Security)
import Security
#endif

/// The container marker is unrelated to the secret. Neither a surviving Keychain
/// item nor an old backup of the app's preferences can restore access on its own.
protocol FamilyAccessStorage {
    func readMarker() throws -> String?
    func installMarker(_ value: String) throws
    func readCredential() throws -> Data?
    func writeCredential(_ data: Data?) throws
}

enum FamilyAccessRandom {
    static func secret() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        #if canImport(Security)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw FamilyAccessError.unavailable
        }
        #else
        var generator = SystemRandomNumberGenerator()
        for index in bytes.indices { bytes[index] = UInt8.random(in: 0...255, using: &generator) }
        #endif
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}

/// Serialize the read/claim/write transaction, including across app windows.
/// No bearer token, invitation code, trip data or server identity is stored.
@MainActor
struct FamilyAccessVault {
    private struct Entry: Codable {
        let key: String
        var pendingOwner: String?
    }

    private struct Envelope: Codable {
        let marker: String
        var entries: [Entry]
    }

    private let storage: FamilyAccessStorage
    init(storage: FamilyAccessStorage) { self.storage = storage }

    #if canImport(Security)
    init() { self.init(storage: FamilyAccessKeychain()) }
    #endif

    private func load() throws -> Envelope? {
        guard let data = try storage.readCredential() else { return nil }
        guard let marker = try storage.readMarker(),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.marker == marker, !marker.isEmpty,
              envelope.entries.allSatisfy({ IumrahFamilyPolicy.invite($0.key) }) else {
            try storage.writeCredential(nil)
            return nil
        }
        return envelope
    }

    private func save(_ envelope: Envelope) throws {
        let data = envelope.entries.isEmpty ? nil : try JSONEncoder().encode(envelope)
        try storage.writeCredential(data)
    }

    func existing() throws -> String? {
        try load()?.entries.first(where: { $0.pendingOwner == nil })?.key
    }

    /// Called exclusively by an explicit accept action. Persist before sending
    /// so an interrupted response can be recovered without another identity.
    func forAcceptance() throws -> String {
        var envelope: Envelope
        if let current = try load() {
            if let existing = current.entries.first(where: { $0.pendingOwner == nil }) { return existing.key }
            envelope = current
        } else {
            let marker = UUID().uuidString
            try storage.installMarker(marker)
            envelope = Envelope(marker: marker, entries: [])
        }
        let key = try FamilyAccessRandom.secret()
        envelope.entries.append(Entry(key: key, pendingOwner: nil))
        try save(envelope)
        return key
    }

    /// Reserve locally before the first network suspension. A different account
    /// cannot finish this operation, even after a logout, relaunch or offline retry.
    func claim(for owner: String) throws -> [String] {
        guard !owner.isEmpty, var envelope = try load() else { return [] }
        if let index = envelope.entries.firstIndex(where: { $0.pendingOwner == nil }) {
            envelope.entries[index].pendingOwner = owner
            try save(envelope)
        }
        return envelope.entries.filter { $0.pendingOwner == owner }.map(\.key)
    }

    func pending(for owner: String) throws -> [String] {
        try load()?.entries.filter { $0.pendingOwner == owner }.map(\.key) ?? []
    }

    func retire(_ key: String, owner: String?) throws {
        guard var envelope = try load() else { return }
        envelope.entries.removeAll { $0.key == key && $0.pendingOwner == owner }
        try save(envelope)
    }
}

#if canImport(Security)
private struct FamilyAccessKeychain: FamilyAccessStorage {
    private var base: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.iumrah.app.family-access",
            kSecAttrAccount as String: "installation-v2",
            kSecAttrSynchronizable as String: false,
            kSecUseDataProtectionKeychain as String: true
        ]
    }

    private func markerURL() throws -> URL {
        guard let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { throw FamilyAccessError.unavailable }
        return directory.appendingPathComponent(".iumrah-family-installation-v2")
    }

    func readMarker() throws -> String? {
        do { return String(data: try Data(contentsOf: markerURL()), encoding: .utf8) }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }

    func installMarker(_ value: String) throws {
        var url = try markerURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(value.utf8).write(to: url, options: [.atomic, .completeFileProtection])
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try url.setResourceValues(attributes)
        guard try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
        else { throw FamilyAccessError.unavailable }
    }

    func readCredential() throws -> Data? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let value = result as? Data else { throw FamilyAccessError.unavailable }
        return value
    }

    func writeCredential(_ data: Data?) throws {
        guard let data else {
            let status = SecItemDelete(base as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw FamilyAccessError.unavailable }
            return
        }
        let payload: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemUpdate(base as CFDictionary, payload as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound,
              SecItemAdd(base.merging(payload) { _, value in value } as CFDictionary, nil) == errSecSuccess else {
            throw FamilyAccessError.unavailable
        }
    }
}
#endif
