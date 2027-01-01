import Foundation

/// Run with the real router and family policy, without any SwiftUI dependency.
/// swiftc Sources/Core/FamilyModeState.swift Sources/Core/IumrahFamilyPolicy.swift Tests/FamilyModeStateSmoke.swift -o /tmp/family-mode-tests
@main
struct FamilyModeStateSmoke {
    private static let token = String(repeating: "0123456789abcdef", count: 4)
    private static let oldFamilyFlag = "iumrah.hasCompletedOnboarding.family.v1"

    static func main() throws {
        let suite = "family-mode-checks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        precondition(FamilyMode.allCases == [.pilgrim, .observer])
        precondition(FamilyMode.pilgrim.symbol == "suitcase.rolling.fill")
        precondition(FamilyMode.observer.symbol == "eye.fill")
        checkInstallation(defaults)
        defaults.removePersistentDomain(forName: suite)
        checkIntroductionsAndRestoration(defaults)
        defaults.removePersistentDomain(forName: suite)
        checkLinks()
        try checkInvitationLifetime(defaults, suite)
        defaults.removePersistentDomain(forName: suite)
        checkFallbacks(defaults)
        defaults.removePersistentDomain(forName: suite)
        let reset = FamilyModeState(defaults: defaults)
        precondition(reset.entry == .choice && reset.mounted.isEmpty && !reset.hasWorkspace)
        precondition(reset.invitation == nil && reset.tab(.observer) == "home")
        print("PASS: clean install, migration, introductions, tab restoration, invitations, minimal storage, reset")
    }

    private static func checkInstallation(_ defaults: UserDefaults) {
        var state = FamilyModeState(defaults: defaults)
        precondition(state.entry == .choice && state.canReturnToChoice && state.mode == nil)
        precondition(state.mounted.isEmpty && state.visible == nil)
        state.finishIntroduction()
        precondition(state.entry == .choice)
        state.select(.pilgrim, hasOwnJourney: false)
        precondition(state.entry == .smart && !state.hasWorkspace && state.canReturnToChoice)
        state.save(to: defaults)
        precondition(defaults.data(forKey: FamilyModeState.key) == nil)
        precondition(FamilyModeState(defaults: defaults).entry == .choice)
        state.back()
        precondition(state.entry == .choice)
        state.select(.pilgrim, hasOwnJourney: true)
        precondition(state.visible == .pilgrim && state.mounted == [.pilgrim])

        for key in [FamilyModeState.previousKey, oldFamilyFlag] {
            defaults.set(true, forKey: key)
            var existing = FamilyModeState(defaults: defaults)
            precondition(existing.visible == .pilgrim && existing.mounted == [.pilgrim])
            existing.select(.observer, hasOwnJourney: true)
            precondition(existing.entry == .connect && existing.visible == nil)
            existing.back()
            precondition(existing.visible == .pilgrim && existing.invitation == nil)
            defaults.removeObject(forKey: key)
        }
    }

    private static func checkIntroductionsAndRestoration(_ defaults: UserDefaults) {
        var state = FamilyModeState(defaults: defaults)
        state.select(.observer, hasOwnJourney: false)
        precondition(state.entry == .connect && state.invitation == nil)
        state.back()
        precondition(state.entry == .choice)
        state.select(.observer, hasOwnJourney: false)
        state.finishIntroduction()
        precondition(state.visible == .observer && state.mounted == [.observer])
        state.remember("hotels", in: .observer)
        state.save(to: defaults)
        precondition(defaults.bool(forKey: FamilyModeState.previousKey))
        state = FamilyModeState(defaults: defaults)
        precondition(state.visible == .observer && state.tab(.observer) == "hotels")
        state.select(.pilgrim, hasOwnJourney: false)
        // Completing the observer introduction must not skip first-time Smart.
        precondition(state.entry == .smart && state.mode == .observer)
        state.back()
        precondition(state.visible == .observer && state.tab(.observer) == "hotels")
        state.select(.pilgrim, hasOwnJourney: false)
        state.finishIntroduction()
        precondition(state.visible == .pilgrim && state.mounted == [.pilgrim, .observer])
        state.remember("care", in: .pilgrim)
        state.select(.observer, hasOwnJourney: false)
        precondition(state.visible == .observer && state.tab(.observer) == "hotels")
        state.remember("booking", in: .observer)
        state.remember("documents", in: .observer)
        state.remember(token, in: .pilgrim)
        precondition(state.tab(.observer) == "booking" && state.tab(.pilgrim) == "care")
        state.select(.pilgrim, hasOwnJourney: false)
        precondition(state.visible == .pilgrim && state.tab(.pilgrim) == "care")
        state.save(to: defaults)
        state = FamilyModeState(defaults: defaults)
        precondition(state.visible == .pilgrim && state.mounted == [.pilgrim])
        state.select(.observer, hasOwnJourney: false)
        precondition(state.visible == .observer && state.tab(.observer) == "booking")
        for name in ["home", "hotels", "booking", "care", "account"] {
            state.remember(name, in: .observer)
            state.save(to: defaults)
            let restored = FamilyModeState(defaults: defaults)
            precondition(restored.tab(.observer) == name && restored.tab(.pilgrim) == "care")
        }
    }

    private static func checkLinks() {
        precondition(FamilyInvitation.parse(" \n" + token + "\t")?.code == token)
        let roots = ["iumrah.app", "go.iumrah.app", "iumrah.uz", "go.iumrah.uz", "iumrah.us"].map {
            "https://" + $0 + "/family/invite"
        } + ["iumrah://family/invite", "iumrahapp://family/invite"]
        for base in roots {
            for suffix in ["/" + token, "?code=" + token] {
                let link = base + suffix
                precondition(FamilyInvitation.parse(link)?.code == token)
                precondition(FamilyInvitation.from(URL(string: link)!)?.code == token)
            }
        }
        let base = "https://iumrah.app/family/invite"
        let path = base + "/" + token
        let invalid = [
            "", " ", token + "a", token.uppercased(), String(token.dropLast()),
            token + String(repeating: "0", count: 513),
            base, base + "?code=", base + "?code=" + token + "&code=" + token,
            path + "/extra", path + "#fragment", path + "?other=1",
            "https://example.org/family/invite/" + token,
            "http://iumrah.app/family/invite/" + token,
            "https://iumrah.app:1234/family/invite/" + token,
            "https://iumrah.app/bookings/" + token, "iumrah://booking/invite/" + token
        ]
        for input in invalid {
            precondition(FamilyInvitation.parse(input) == nil, "Unexpectedly matched a non-invitation")
        }
    }

    private static func checkInvitationLifetime(_ defaults: UserDefaults, _ suite: String) throws {
        let invite = FamilyInvitation.parse(token)!
        precondition(FamilyInvitation.parse(token)?.id != invite.id)
        var state = FamilyModeState(defaults: defaults, incoming: invite)
        precondition(state.entry == .connect && !state.canReturnToChoice)
        precondition(state.invitation == invite && !state.hasWorkspace)
        state.save(to: defaults)
        precondition((defaults.persistentDomain(forName: suite) ?? [:]).isEmpty)
        state.back()
        precondition(state.entry == .choice && state.invitation == nil)
        state.enter(.pilgrim)
        state.remember("account", in: .pilgrim)
        state.open(invite)
        precondition(state.entry == .connect && state.visible == nil)
        state.save(to: defaults)

        // Verify the exact persistence boundary while the invite is still in memory.
        let domain = defaults.persistentDomain(forName: suite)!
        precondition(Set(domain.keys) == [FamilyModeState.key, FamilyModeState.previousKey])
        let data = defaults.data(forKey: FamilyModeState.key)!
        let checkpoint = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        precondition(Set(checkpoint.keys) == ["mode", "pilgrimReady", "observerReady", "pilgrimTab", "observerTab"])
        precondition(!String(decoding: data, as: UTF8.self).contains(token))
        precondition(FamilyModeState(defaults: defaults).invitation == nil)
        state = FamilyModeState(defaults: defaults, incoming: invite)
        precondition(state.entry == .connect && state.invitation == invite && state.mounted.isEmpty)
        state.back()
        precondition(state.visible == .pilgrim && state.tab(.pilgrim) == "account")
        state.open(invite)
        state.finishIntroduction()
        precondition(state.visible == .observer && state.invitation == nil)
        state.save(to: defaults)
        let restored = FamilyModeState(defaults: defaults)
        precondition(restored.visible == .observer && restored.invitation == nil)
    }

    private static func checkFallbacks(_ defaults: UserDefaults) {
        defaults.set(Data("invalid".utf8), forKey: FamilyModeState.key)
        precondition(FamilyModeState(defaults: defaults).entry == .choice)
        defaults.set(true, forKey: FamilyModeState.previousKey)
        precondition(FamilyModeState(defaults: defaults).visible == .pilgrim)
        defaults.removeObject(forKey: FamilyModeState.previousKey)
        let invalidState = #"{"mode":"observer","pilgrimReady":true,"observerReady":false,"pilgrimTab":"home","observerTab":"account"}"#
        defaults.set(Data(invalidState.utf8), forKey: FamilyModeState.key)
        precondition(FamilyModeState(defaults: defaults).entry == .choice)
        let invalidTabs = #"{"mode":"observer","pilgrimReady":true,"observerReady":true,"pilgrimTab":"removed","observerTab":"unknown"}"#
        defaults.set(Data(invalidTabs.utf8), forKey: FamilyModeState.key)
        let restored = FamilyModeState(defaults: defaults)
        precondition(restored.visible == .observer && restored.tab(.pilgrim) == "home" && restored.tab(.observer) == "home")
    }
}
