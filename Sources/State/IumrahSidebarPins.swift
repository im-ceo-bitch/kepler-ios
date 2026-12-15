import Foundation
import Combine
import CryptoKit

/// Device-local convenience preference, not authorization. Only scoped digests
/// of opaque IDs are persisted; no booking payloads or credentials.
@MainActor
final class IumrahSidebarPins: ObservableObject {
    static let shared = IumrahSidebarPins()
    private let preferences: IumrahSidebarPinPreferences
    @Published private(set) var revision = 0
    init(defaults: UserDefaults = .standard) {
        preferences = .init(defaults: defaults, digest: { value in
            SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
        })
    }
    func contains(_ id: String, owner: String?) -> Bool { preferences.contains(id, owner: owner) }
    func toggle(_ id: String, owner: String?, allowedIDs: Set<String>) {
        if preferences.toggle(id, owner: owner, allowedIDs: allowedIDs) { revision &+= 1 }
    }
}
