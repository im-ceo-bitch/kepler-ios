import Foundation

enum FamilyMode: String, CaseIterable, Codable {
    case pilgrim, observer
    var symbol: String { self == .pilgrim ? "suitcase.rolling.fill" : "eye.fill" }
}

/// Harmless installation preferences only. No session, invite, location, identity
/// or booking payload ever belongs here. Do not use these flags as authorization.
struct FamilyModeState: Equatable {
    enum Entry: Equatable { case choice, smart, connect, workspace }

    private struct Checkpoint: Codable, Equatable {
        var mode: FamilyMode?
        var pilgrimReady = false
        var observerReady = false
        var pilgrimTab = "home"
        var observerTab = "home"
    }

    static let key = "iumrah.family.workspaces.v2"
    static let previousKey = "iumrah.hasCompletedOnboarding.cinematic.v4"
    private var checkpoint: Checkpoint
    private(set) var entry: Entry
    private(set) var mounted = Set<FamilyMode>()
    private(set) var invitation: FamilyInvitation?

    var mode: FamilyMode? { checkpoint.mode }
    var visible: FamilyMode? { entry == .workspace ? mode : nil }
    var hasWorkspace: Bool { mode != nil }
    var needsPilgrimIntroduction: Bool { !checkpoint.pilgrimReady }
    var canReturnToChoice: Bool { mode == nil && invitation == nil }

    init(defaults: UserDefaults = .standard, incoming: FamilyInvitation? = nil) {
        let previous = defaults.bool(forKey: Self.previousKey) ||
            defaults.bool(forKey: "iumrah.hasCompletedOnboarding.family.v1")
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(Checkpoint.self, from: data),
           let mode = saved.mode, (mode == .observer ? saved.observerReady : saved.pilgrimReady) {
            checkpoint = saved
            if saved.pilgrimTab != "together" && !Self.validTabs.contains(saved.pilgrimTab) { checkpoint.pilgrimTab = "home" }
            if !Self.validTabs.contains(saved.observerTab) { checkpoint.observerTab = "home" }
        } else {
            checkpoint = Checkpoint(mode: previous ? .pilgrim : nil, pilgrimReady: previous)
        }
        entry = checkpoint.mode == nil ? .choice : .workspace
        if let incoming { open(incoming) }
        else if let mode = checkpoint.mode { mounted.insert(mode) }
    }

    mutating func select(_ target: FamilyMode, hasOwnJourney: Bool) {
        invitation = nil
        switch target {
        case .pilgrim where !checkpoint.pilgrimReady && !hasOwnJourney:
            entry = .smart
        case .observer where !checkpoint.observerReady:
            entry = .connect
        default:
            enter(target)
        }
    }

    mutating func open(_ incoming: FamilyInvitation? = nil) {
        invitation = incoming
        entry = .connect
    }

    mutating func finishIntroduction() {
        switch entry {
        case .connect: enter(.observer)
        case .smart: enter(.pilgrim)
        case .workspace, .choice: break
        }
    }

    mutating func back() {
        invitation = nil
        if let mode { enter(mode) } else { entry = .choice }
    }

    /// Used for an explicit handoff, e.g. a newly created booking.
    mutating func enter(_ destination: FamilyMode) {
        invitation = nil
        if destination == .pilgrim { checkpoint.pilgrimReady = true }
        else { checkpoint.observerReady = true }
        mounted.insert(destination)
        checkpoint.mode = destination
        entry = .workspace
    }

    func tab(_ space: FamilyMode) -> String {
        let name = space == .pilgrim ? checkpoint.pilgrimTab : checkpoint.observerTab
        return Self.validTabs.contains(name) || (space == .pilgrim && name == "together") ? name : "home"
    }
    private static let validTabs: Set<String> = ["home", "hotels", "booking", "care", "account"]
    mutating func remember(_ tab: String, in space: FamilyMode) {
        guard Self.validTabs.contains(tab) || (space == .pilgrim && tab == "together") else { return }
        if space == .pilgrim { checkpoint.pilgrimTab = tab }
        else { checkpoint.observerTab = tab }
    }

    func save(to defaults: UserDefaults = .standard) {
        guard hasWorkspace, let data = try? JSONEncoder().encode(checkpoint) else { return }
        defaults.set(data, forKey: Self.key)
        // Keep the installation guard and older clients aware of this installation.
        defaults.set(true, forKey: Self.previousKey)
    }
}

/// This type recognizes the client route. Only the service can confirm validity
/// or grant any access. Its random SwiftUI identity deliberately excludes the code.
struct FamilyInvitation: Identifiable, Equatable {
    let id = UUID()
    let code: String
    private init(code: String) { self.code = code }

    static func parse(_ input: String) -> Self? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if IumrahFamilyPolicy.invite(trimmed) { return Self(code: trimmed) }
        guard trimmed.utf8.count <= 512, let url = URL(string: trimmed) else { return nil }
        return from(url)
    }

    static func from(_ url: URL) -> Self? {
        guard url.absoluteString.utf8.count <= 512,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.fragment == nil, let host = parts.host?.lowercased(),
              let scheme = parts.scheme?.lowercased() else { return nil }

        let prefix: String
        switch scheme {
        case "https" where ["iumrah.app", "go.iumrah.app", "iumrah.uz", "go.iumrah.uz", "iumrah.us"].contains(host):
            prefix = "/family/invite"
        case "iumrah", "iumrahapp":
            guard host == "family" else { return nil }
            prefix = "/invite"
        default: return nil
        }

        let path = parts.percentEncodedPath
        let token: String
        if path == prefix, let items = parts.queryItems, items.count == 1,
           items[0].name == "code", let code = items[0].value {
            token = code
        } else if path.hasPrefix(prefix + "/"), parts.query == nil {
            token = String(path.dropFirst(prefix.count + 1))
        } else { return nil }
        guard IumrahFamilyPolicy.invite(token) else { return nil }
        return Self(code: token)
    }
}
