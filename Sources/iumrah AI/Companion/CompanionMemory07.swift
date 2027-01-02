#if IUMRAH_AI_PILOT
import SwiftUI

@MainActor
final class CompanionMemory07: ObservableObject {
    private let store: IumrahAIStore
    private let chat: String
    private let owner: AIGrant?
    @Published private(set) var choice = CompanionPreferences07()
    @Published private(set) var failed = false
    @Published private(set) var loaded = false

    init(store: IumrahAIStore, chat: String) {
        self.store = store
        self.chat = chat
        self.owner = store.voiceGrant(in: chat)
    }

    var current: Bool {
        guard let owner, let grant = store.voiceGrant(in: chat) else { return false }
        return owner.token == grant.token && owner.expiresAt == grant.expiresAt
    }
    func restore() {
        guard current else { choice = .init(); loaded = false; return }
        guard !loaded, let grant = owner else { return }
        do {
            choice = try store.companionStorage07.companionPreferences(for: grant)
            failed = false
            loaded = true
        } catch { choice = .init(); failed = true }
    }
    func update(_ mutate: (inout CompanionPreferences07) -> Void) {
        guard current, let grant = owner else { choice = .init(); loaded = false; return }
        if !loaded { restore() }
        guard loaded else { return }
        var next = choice
        mutate(&next)
        if !next.enabled { next.resume() }
        do {
            try store.companionStorage07.setCompanion(next, for: grant)
            failed = false
            choice = next
        } catch {
            // End live processing immediately, even if Keychain is unavailable.
            choice.enabled = false
            failed = true
            loaded = false
        }
    }
    func bind<T>(_ key: WritableKeyPath<CompanionPreferences07,T>) -> Binding<T> {
        Binding(get: { self.choice[keyPath: key] },
                set: { value in self.update { $0[keyPath: key] = value } })
    }
    static func reasonKey(_ scope: TripFeed07Scope, _ reason: CompanionPolicy07.Reason) -> String {
        IumrahTravelWalletVault.scope(account: scope.namespace, booking: reason.stamp)
    }
}
#endif
