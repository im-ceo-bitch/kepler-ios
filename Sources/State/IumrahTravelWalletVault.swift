import Foundation
import CryptoKit
import Security

/// All persistent bytes (including catalogue metadata) are encrypted. The key
/// never leaves Keychain, and files are excluded from backup. Only a separately
/// authenticated view may read them. No auth tokens are written to disk.
enum IumrahTravelWalletVault {
    enum Failure: LocalizedError {
        case unavailable, invalidFile, capacity, keychain
        var errorDescription: String? {
            switch self {
            case .unavailable: return "Защищённое хранилище недоступно."
            case .invalidFile: return "Файл повреждён или его формат не поддерживается."
            case .capacity: return "Недостаточно места в защищённом кошельке."
            case .keychain: return "Не удалось получить ключ защищённого хранилища."
            }
        }
    }
    private static let service = "com.iumrah.app.travel-wallet.v1"
    private static var fm: FileManager { .default }
    private static var root: URL? { fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("IumrahTravelWallet-v1", isDirectory: true) }
    private static var keyQuery: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "encryption"] }
    static func scope(account: String, booking: String) -> String {
        digest((try? JSONEncoder().encode([account, booking])) ?? Data())
    }
    private static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private static func key(create: Bool) throws -> SymmetricKey {
        var query = keyQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 { return SymmetricKey(data: data) }
        guard status == errSecItemNotFound, create else { throw Failure.keychain }
        let value = SymmetricKey(size: .bits256)
        var add = keyQuery
        add[kSecValueData as String] = value.withUnsafeBytes { Data($0) }
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let added = SecItemAdd(add as CFDictionary, nil)
        if added == errSecDuplicateItem { return try key(create: false) }
        guard added == errSecSuccess else { throw Failure.keychain }
        return value
    }
    private static func directory(_ scope: String, create: Bool) throws -> URL {
        guard let root, scope.count == 64, scope.allSatisfy({ $0.isHexDigit }) else { throw Failure.unavailable }
        let dir = root.appendingPathComponent(scope, isDirectory: true)
        if create {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            var protectedRoot = root
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try protectedRoot.setResourceValues(values)
        }
        return dir
    }
    private static func file(_ doc: IumrahWalletDocument) -> String { digest(doc.versionData) + ".sealed" }
    private static func write(_ data: Data, scope: String, name: String) throws {
        let dir = try directory(scope, create: true)
        let aad = Data((scope + "/" + name).utf8)
        guard let encrypted = try AES.GCM.seal(data, using: key(create: true), authenticating: aad).combined else { throw Failure.unavailable }
        try encrypted.write(to: dir.appendingPathComponent(name), options: [.atomic, .completeFileProtection])
    }
    private static func read(scope: String, name: String) throws -> Data {
        let url = try directory(scope, create: false).appendingPathComponent(name)
        let blob = try Data(contentsOf: url)
        return try AES.GCM.open(AES.GCM.SealedBox(combined: blob), using: key(create: false), authenticating: Data((scope + "/" + name).utf8))
    }
    static func catalogue(scope: String) throws -> IumrahWalletCatalogue {
        try JSONDecoder().decode(IumrahWalletCatalogue.self, from: read(scope: scope, name: "catalogue.sealed"))
    }
    static func replaceCatalogue(_ value: IumrahWalletCatalogue, scope: String) throws {
        let bytes = try JSONEncoder().encode(value)
        guard bytes.count <= 2 * 1024 * 1024 else { throw Failure.capacity }
        try write(bytes, scope: scope, name: "catalogue.sealed")
        let dir = try directory(scope, create: false)
        let allowed = Set(value.documents.map(file) + ["catalogue.sealed"])
        for url in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) where !allowed.contains(url.lastPathComponent) { try fm.removeItem(at: url) }
    }
    // Separate hashed scope from the wallet catalogue; catalogue replacement cannot delete itinerary data.
    static func travelSnapshot(scope: String) throws -> IumrahTravelStoredProgramme {
        try JSONDecoder().decode(IumrahTravelStoredProgramme.self, from: read(scope: scope, name: "programme.sealed"))
    }
    static func saveTravelSnapshot(_ snapshot: IumrahTravelStoredProgramme, scope: String) throws {
        let bytes = try JSONEncoder().encode(snapshot)
        guard bytes.count <= 512 * 1024 else { throw Failure.capacity }
        try write(bytes, scope: scope, name: "programme.sealed")
    }
    static func travelPersonal(scope: String) throws -> [IumrahTravelPersonalEvent] {
        let dir = try directory(scope, create: false)
        guard fm.fileExists(atPath: dir.appendingPathComponent("personal.sealed").path) else { return [] }
        return try JSONDecoder().decode([IumrahTravelPersonalEvent].self, from: read(scope: scope, name: "personal.sealed"))
    }
    static func saveTravelPersonal(_ entries: [IumrahTravelPersonalEvent], scope: String) throws {
        let bytes = try JSONEncoder().encode(entries)
        guard entries.count <= 120, bytes.count <= 128 * 1024 else { throw Failure.capacity }
        try write(bytes, scope: scope, name: "personal.sealed")
    }
    static func revokeTravelProgramme(scope: String) {
        if let dir = try? directory(scope, create: false) { try? fm.removeItem(at: dir.appendingPathComponent("programme.sealed")) }
    }
    static func contains(_ doc: IumrahWalletDocument, scope: String) -> Bool {
        guard let dir = try? directory(scope, create: false) else { return false }
        return fm.fileExists(atPath: dir.appendingPathComponent(file(doc)).path)
    }
    static func original(_ doc: IumrahWalletDocument, scope: String) throws -> Data {
        // An old file is never accessible if absent from the latest catalogue.
        guard try catalogue(scope: scope).documents.contains(doc) else { throw Failure.unavailable }
        let bytes = try read(scope: scope, name: file(doc))
        guard IumrahWalletPolicy.fileExtension(bytes) != nil else { throw Failure.invalidFile }
        return bytes
    }
    static func save(_ bytes: Data, document: IumrahWalletDocument, scope: String) throws {
        guard IumrahWalletPolicy.fileExtension(bytes) != nil else { throw Failure.invalidFile }
        guard try catalogue(scope: scope).documents.contains(document) else { throw Failure.unavailable }
        let name = file(document)
        let dir = try directory(scope, create: false)
        let target = dir.appendingPathComponent(name)
        let oldSize = (try? target.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        var size = 0
        if let root, let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) {
            for case let url as URL in enumerator {
                let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                if info.isRegularFile == true { size += info.fileSize ?? 0 }
            }
        }
        guard size - oldSize + bytes.count + 64 <= IumrahWalletPolicy.maxVaultBytes else { throw Failure.capacity }
        try write(bytes, scope: scope, name: name)
    }
    static func removeOriginals(scope: String) throws {
        let dir = try directory(scope, create: false)
        guard fm.fileExists(atPath: dir.path) else { return }
        for url in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) where url.lastPathComponent != "catalogue.sealed" { try fm.removeItem(at: url) }
    }
    static func revoke(scope: String) { if let dir = try? directory(scope, create: false) { try? fm.removeItem(at: dir) } }
    static func cleanExportFiles() {
        if let entries = try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil) {
            for url in entries where url.lastPathComponent.hasPrefix("IumrahWalletExport-") { try? fm.removeItem(at: url) }
        }
    }
    static func purgeAll() {
        // Delete the key first: inaccessible ciphertext is not reusable after logout.
        SecItemDelete(keyQuery as CFDictionary)
        if let root { try? fm.removeItem(at: root) }
        cleanExportFiles()
    }
}
