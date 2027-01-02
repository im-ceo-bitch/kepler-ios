#if IUMRAH_AI_PILOT
import Foundation
import CryptoKit
import Security

struct IumrahAIStorage: Sendable {
    // Serialize all file mutations, including those from a previous page instance.
    // Restore and erasure are barriers. Keystrokes and terminal events never wait
    // for JSON encoding, encryption, or the atomic replacement of the history.
    private static let files = DispatchQueue(label: "app.iumrah.pilot.history", qos: .utility)
    // Logical budget + drafts + worst-case JSON escaping and encryption overhead.
    // Check before reading the file into memory, even if it cannot authenticate.
    private static let maxFileSize = 32 * 1024 * 1024
    private struct Credential: Codable {
        let token: String
        let expiresAt: Int
        // A v1 grant had no preference. Only migrate an existing local file.
        let historyEnabled: Bool?
        var companion: CompanionPreferences07?
        var grant: AIGrant { AIGrant(token: token, expiresAt: expiresAt) }
    }
    let scope: String
    init(account: String?, session: String?) {
        let key = "iumrah.ai.installation"
        let install = UserDefaults.standard.string(forKey: key) ?? UUID().uuidString
        if UserDefaults.standard.string(forKey: key) == nil { UserDefaults.standard.set(install, forKey: key) }
        let parts = [install, account ?? "guest", session ?? ""]
        scope = SHA256.hash(data: Data(parts.joined(separator: "\u{0}").utf8)).map { String(format:"%02x",$0) }.joined()
    }
    private var credential: [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:"app.iumrah.ai.pilot.v1",
         kSecAttrAccount as String:scope]
    }
    func save(_ grant: AIGrant, historyEnabled: Bool) throws {
        let old = try entry()
        try put(Credential(token: grant.token, expiresAt: grant.expiresAt, historyEnabled: historyEnabled,
                           companion: old?.token == grant.token && old?.expiresAt == grant.expiresAt ? old?.companion : nil))
    }
    // This denial bit can only veto the Keychain value. It carries no
    // credential or trip data. A failed opt-out must survive a relaunch.
    private var pendingDenial: String { "iumrah.ai.disable-pending." + scope }
    private func effectivePreferences(_ stored: CompanionPreferences07?) -> CompanionPreferences07 {
        UserDefaults.standard.bool(forKey: pendingDenial) ? .init() : stored ?? .init()
    }
    func companionPreferences(for grant: AIGrant) throws -> CompanionPreferences07 {
        guard grant.valid, let saved = try entry(), saved.token == grant.token,
              saved.expiresAt == grant.expiresAt, saved.grant.valid else { throw AIFailure("unpaired") }
        return effectivePreferences(saved.companion)
    }
    // Update an existing Keychain entry only. Never re-create a revoked grant
    // from a delayed UI event. Forgetting the device also removes preferences.
    func setCompanion(_ value: CompanionPreferences07, for grant: AIGrant) throws {
        guard grant.valid else { throw AIFailure("unpaired") }
        let current: Credential?
        do { current = try entry() }
        catch {
            if !value.enabled { UserDefaults.standard.set(true, forKey: pendingDenial) }
            throw error
        }
        guard var saved = current, saved.token == grant.token,
              saved.expiresAt == grant.expiresAt, saved.grant.valid else { throw AIFailure("unpaired") }
        // A late control from a different grant cannot disable this one.
        if !value.enabled { UserDefaults.standard.set(true, forKey: pendingDenial) }
        saved.companion = value == CompanionPreferences07() ? nil : value
        let attributes: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(saved)]
        guard SecItemUpdate(credential as CFDictionary, attributes as CFDictionary) == errSecSuccess
        else { throw AIFailure("storage") }
        UserDefaults.standard.removeObject(forKey: pendingDenial)
    }
    private func put(_ entry: Credential) throws {
        let data = try JSONEncoder().encode(entry)
        let fields: [String:Any] = [
            kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String:data
        ]
        let result = SecItemAdd(credential.merging(fields) { _,rhs in rhs } as CFDictionary, nil)
        if result == errSecDuplicateItem {
            guard SecItemUpdate(credential as CFDictionary, fields as CFDictionary) == errSecSuccess
            else { throw AIFailure("storage") }
        } else if result != errSecSuccess { throw AIFailure("storage") }
    }
    func load() throws -> AIGrant? { try entry()?.grant }
    private func entry() throws -> Credential? {
        var q = credential
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw AIFailure("storage") }
        return try JSONDecoder().decode(Credential.self, from: data)
    }
    func forget() throws {
        let status = SecItemDelete(credential as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound { throw AIFailure("storage") }
        UserDefaults.standard.removeObject(forKey: pendingDenial)
    }
    private func file() throws -> URL {
        var directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true).appendingPathComponent("AI-Pilot", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory.appendingPathComponent(scope + ".bin")
    }
    private func key(_ grant: AIGrant) -> SymmetricKey {
        SymmetricKey(data: SHA256.hash(data: Data((scope + grant.token).utf8)))
    }
    func restore() async throws -> AIStoredSession? {
        try await withCheckedThrowingContinuation { continuation in
            Self.files.async {
                do { continuation.resume(returning: try readSession()) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }
    /// On the serial archive queue only. A rejected paste stays editable in
    /// memory, without being saved as the dialog title after relaunch.
    private static func scrubDrafts(_ value: AIHistory) -> AIHistory {
        var result = value
        for i in result.dialogs.indices {
            func blocked(_ value: String) -> Bool {
                CompanionPrivacy08.blocked(CompanionPrivacy08.normalized(value))
            }
            if let title = result.dialogs[i].customTitle, blocked(title) {
                result.dialogs[i].customTitle = nil
            }
            // Also sanitize older files and interrupted requests for which
            // an explicit server refusal may never have reached this device.
            let refused = Set(result.dialogs[i].turns.compactMap { turn -> String? in
                if turn.error == "private_input" || blocked(turn.question) { return turn.id }
                if let hotelName = turn.manualQuery?.hotelName, blocked(hotelName) { return turn.id }
                return nil
            })
            if !refused.isEmpty {
                if let anchor = result.dialogs[i].readingID, refused.contains(anchor) {
                    result.dialogs[i].readingID = nil
                }
                result.dialogs[i].turns.removeAll { refused.contains($0.id) }
            }
            let text = result.dialogs[i].draft
            guard !text.isEmpty else { continue }
            if text.utf8.count > AIHistory.maxDraft || CompanionPrivacy08.blocked(CompanionPrivacy08.normalized(text)) {
                result.dialogs[i].draft = ""
            }
        }
        return result
    }
    private func readSession() throws -> AIStoredSession? {
        guard let saved = try entry() else { return nil }
        let grant = saved.grant
        guard grant.valid else {
            return AIStoredSession(grant: grant, historyEnabled: false, history: AIHistory())
        }
        let url = try file()
        let exists = FileManager.default.fileExists(atPath: url.path)
        let enabled = saved.historyEnabled ?? exists
        guard enabled, exists else {
            // Also finish an interrupted opt-out before exposing the session.
            if exists { try FileManager.default.removeItem(at: url) }
            return AIStoredSession(grant: grant, historyEnabled: enabled, history: AIHistory())
        }
        guard let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              bytes <= Self.maxFileSize else { throw AIFailure("storage") }
        let box = try AES.GCM.SealedBox(combined: Data(contentsOf: url))
        let clear = try AES.GCM.open(box, using: key(grant))
        let decoded = try JSONDecoder().decode(AIHistory.self, from: clear)
        let history = Self.scrubDrafts(decoded)
        return AIStoredSession(grant: grant, historyEnabled: true, history: history,
                               needsMigration: saved.historyEnabled == nil ||
                                   decoded.dialogs.map(\.draft) != history.dialogs.map(\.draft) ||
                                   decoded.dialogs.map(\.customTitle) != history.dialogs.map(\.customTitle) ||
                                   decoded.dialogs.map({ $0.turns.count }) != history.dialogs.map({ $0.turns.count }))
    }
    func write(_ history: AIHistory, grant: AIGrant,
               completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        Self.files.async {
            do {
                guard grant.valid, let saved = try entry(), saved.token == grant.token,
                      saved.expiresAt == grant.expiresAt, saved.historyEnabled != false else { throw AIFailure("unpaired") }
                let data = try JSONEncoder().encode(Self.scrubDrafts(history))
                guard let blob = try AES.GCM.seal(data, using: key(grant)).combined,
                      blob.count <= Self.maxFileSize else {
                    throw AIFailure("storage")
                }
                try blob.write(to: file(), options: [.atomic, .completeFileProtection])
                Task { @MainActor in completion(true) }
            } catch {
                Task { @MainActor in completion(false) }
            }
        }
    }
    func erase() throws {
        try Self.files.sync {
            let url = try file()
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        }
    }
}
#endif
