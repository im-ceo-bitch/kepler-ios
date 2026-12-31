#!/usr/bin/env python3
"""Run the account refresh/QR methods under Swift with deterministic offline replies."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = root / 'Sources'
store = (source / 'State/IumrahAccountStore.swift').read_text()
models = (source / 'Models/IumrahAccountModels.swift').read_text()


def declaration(code, marker):
    begin = code.index(marker)
    end = code.index('{', begin) + 1
    depth = 1
    while depth:
        depth += (code[end] == '{') - (code[end] == '}')
        end += 1
    return code[begin:end] + '\n'


# Navigation is asserted separately because SwiftUI is not linked in this test.
account_view = (source / 'AppShell/IumrahAccountView.swift').read_text()
preferences = (source / 'AppShell/IumrahAccountPreferences.swift').read_text()
identity = (source / 'AppShell/IumrahIdentityRevealComponents.swift').read_text()
assert 'onRefresh: refresh' in account_view
assert account_view.count('account.refreshProfile()') == 1
assert 'account.refreshProfile()' in declaration(account_view, 'func refresh()')
assert 'publicIdentityLink(' not in account_view + preferences
assert '.onAppear' not in account_view and '.task' not in account_view
assert '.fullScreenCover(isPresented: $showIdentity)' in account_view
assert 'account.publicIdentityLink()' in declaration(identity, 'func prepareCode()')
print('PASS static Account route: no automatic profile/QR fetch, pull and ID presentation own their reads', flush=True)

types = 'IumrahAccountProfile IumrahAccountSession IumrahAccountAuthResponse IumrahPublicIdentityLinkResponse'
swift = 'import Foundation\n'
swift += ''.join(declaration(models, 'struct ' + name + ':') for name in types.split())
swift += declaration(store, 'struct StoredIumrahAccountSession:')
swift += r'''
enum APIError: Error { case status(Int), server(Int, String), invalidResponse }
enum LegacyClientIdentityCleanup { static func purge() {} }
enum IumrahTravelWalletVault { static func purgeAll() {} }
enum IumrahGoogleSignInSupport { static func signOutProviderSession() {} }
struct IumrahFamilyLocationSession {
    static let shared = Self()
    func validateScope(_ token: String?) {}
}
@MainActor enum IumrahAccountVault {
    static var saved: StoredIumrahAccountSession?
    static func save(_ value: StoredIumrahAccountSession) { saved = value }
    static func load() -> StoredIumrahAccountSession? { saved }
    static func clear() { saved = nil }
}
func profile(_ id: String, _ name: String = "Test") -> IumrahAccountProfile {
    .init(iumrahID: id, displayName: name, firstName: name, lastName: "", phone: "", email: "", telegram: "", whatsapp: "")
}
func card(_ id: String, _ name: String) -> IumrahPublicIdentityLinkResponse {
    .init(ok: true, iumrahID: id, url: "https://example.invalid/" + name)
}
// Responses can finish after cancellation even when the caller has changed identity.
@MainActor final class Gate {
    var blocked = false
    var waiters: [CheckedContinuation<Void,Never>] = []
    func wait() async {
        if blocked { await withCheckedContinuation { waiters.append($0) } }
    }
    func release() {
        blocked = false
        for request in waiters { request.resume() }
        waiters.removeAll()
    }
    func untilWaiting() async {
        while waiters.isEmpty { await Task.yield() }
    }
}
@MainActor final class IumrahAccountService {
    let profileGate = Gate(), idGate = Gate()
    var profiles = 0, links = 0, registrations = 0
    var nextProfile: Result<IumrahAccountProfile, APIError> = .success(profile("42"))
    var nextID: Result<IumrahPublicIdentityLinkResponse, APIError> = .success(card("42", "a"))
    func session(token: String) async throws -> IumrahAccountProfile {
        profiles += 1
        let result = nextProfile
        await profileGate.wait()
        return try result.get()
    }
    func publicIdentityLink(token: String) async throws -> IumrahPublicIdentityLinkResponse {
        links += 1
        let result = nextID
        await idGate.wait()
        return try result.get()
    }
    func registerCurrentSession(token: String, locale: String) async throws -> Bool {
        registrations += 1
        return true
    }
}
'''
# Compile the real token observer, request ownership, read methods and session mutations.
start = store.index('@MainActor\nfinal class IumrahAccountStore')
end = store.index('    @discardableResult', store.index('func refreshProfile()'))
swift += store[start:end].replace(': ObservableObject', '').replace('@Published ', '')
for method in ('func publicIdentityLink()', 'private func setSession(', 'private func clearLocalSession()'):
    swift += declaration(store, method)

swift += r'''
    var api: IumrahAccountService { service }
    func signIn(_ id: String, _ value: String) {
        setSession(.init(ok:true, account:profile(id), session:.init(token:value, expiresAt:"")))
    }
    func edit(_ name: String) { account = profile(account!.iumrahID, name) }
    func ageCache(_ seconds: Double) { identityCache?.date = Date().addingTimeInterval(-seconds) }
    func signOut() { clearLocalSession() }
}

@main struct ProfileTests {
    @MainActor static func main() async throws {
        let store = IumrahAccountStore()
        let api = store.api
        await store.refreshProfile()
        let guest = try? await store.publicIdentityLink()
        precondition(guest == nil && api.profiles == 0 && api.links == 0)
        print("PASS guest makes neither profile nor public ID requests")

        store.signIn("42", "a")
        api.profileGate.blocked = true
        api.nextProfile = .success(profile("42", "Remote"))
        let startup = Task { await store.restore() }
        await api.profileGate.untilWaiting()
        var entered = 0
        let pulls = (0..<20).map { _ in Task { @MainActor in
            entered += 1
            await store.refreshProfile()
        }}
        while entered < pulls.count { await Task.yield() }
        api.profileGate.release()
        await startup.value
        for pull in pulls { await pull.value }
        precondition(api.profiles == 1 && api.registrations == 1 && api.links == 0 && !store.isRestoring)
        precondition(store.account?.displayName == "Remote" && IumrahAccountVault.saved?.account == store.account)
        print("PASS 20 simultaneous pulls join startup, one profile GET, one registration, QR remains lazy")

        api.nextProfile = .failure(.status(503))
        await store.refreshProfile()
        precondition(store.account?.displayName == "Remote" && store.lastError != nil)
        api.nextProfile = .success(profile("42", "Recovered"))
        await store.refreshProfile()
        precondition(store.lastError == nil && api.profiles == 3 && api.registrations == 1 && !store.isRestoring)
        print("PASS offline error retains the profile, retry clears it and does not register again")

        api.profileGate.blocked = true
        let pending = Task { await store.refreshProfile() }
        await api.profileGate.untilWaiting()
        store.edit("Edited")
        api.profileGate.release()
        await pending.value
        precondition(store.account?.displayName == "Edited")
        print("PASS profile response cannot roll back a newer local edit")

        api.profileGate.blocked = true
        api.nextProfile = .failure(.status(503))
        let staleError = Task { await store.refreshProfile() }
        await api.profileGate.untilWaiting()
        store.edit("Newer")
        api.profileGate.release()
        await staleError.value
        precondition(store.account?.displayName == "Newer" && store.lastError == nil)
        print("PASS failed read from before an edit cannot place a stale error on the edited profile")

        api.profileGate.blocked = true
        api.nextProfile = .failure(.server(403, "old"))
        let oldFailure = Task { await store.refreshProfile() }
        await api.profileGate.untilWaiting()
        store.signIn("43", "b")
        api.profileGate.release()
        await oldFailure.value
        precondition(store.iumrahID == "43" && store.lastError == nil && !store.isRestoring)
        print("PASS a stale authorization failure cannot sign out the next user")

        api.idGate.blocked = true
        api.nextID = .success(card("00000043", "b"))
        entered = 0
        let opens = (0..<20).map { _ in Task { @MainActor in
            entered += 1
            return try await store.publicIdentityLink()
        }}
        while entered < opens.count { await Task.yield() }
        await api.idGate.untilWaiting()
        api.idGate.release()
        for open in opens {
            let result = try await open.value
            precondition(result.url == card("43", "b").url)
        }
        for _ in 0..<20 { _ = try await store.publicIdentityLink() }
        precondition(api.links == 1)
        print("PASS 20 concurrent and 20 repeated ID reads share one signed URL")

        api.nextID = .success(card("43", "renewed"))
        store.ageCache(61)
        let renewed = try await store.publicIdentityLink()
        precondition(api.links == 2 && renewed.url == card("43", "renewed").url)
        store.ageCache(-90)
        _ = try await store.publicIdentityLink()
        precondition(api.links == 3)
        print("PASS expired or future-dated ID cache entries are not reused")

        api.idGate.blocked = true
        store.ageCache(80)
        let oldQR = Task { try? await store.publicIdentityLink() }
        await api.idGate.untilWaiting()
        store.signIn("44", "c")
        api.idGate.release()
        let stale = await oldQR.value
        precondition(stale == nil)
        api.nextID = .success(card("43", "wrong"))
        let wrongOwner = try? await store.publicIdentityLink()
        precondition(wrongOwner == nil)
        api.nextID = .success(card("44", "new"))
        let current = try await store.publicIdentityLink()
        precondition(current.iumrahID == "44" && api.links == 6)
        print("PASS late and wrong-owner ID responses cannot contaminate the new cache")

        store.signIn("44", "rotated")
        _ = try await store.publicIdentityLink()
        precondition(api.links == 7)
        store.signOut()
        let signedOut = try? await store.publicIdentityLink()
        precondition(signedOut == nil && api.links == 7 && IumrahAccountVault.saved == nil)
        print("PASS rotation invalidates the ID cache and logout closes access")

        store.signIn("42", "same-token")
        api.nextID = .success(card("42", "correct-a"))
        _ = try await store.publicIdentityLink()
        store.signIn("43", "same-token")
        api.nextID = .success(card("43", "correct-b"))
        let ownerChanged = try await store.publicIdentityLink()
        precondition(api.links == 9 && ownerChanged.iumrahID == "43")
        print("PASS identity change prevents reuse even if the token is unchanged")

        store.signIn("42", "d")
        api.nextProfile = .failure(.status(401))
        await store.refreshProfile()
        precondition(!store.isAuthenticated && !store.isRestoring && IumrahAccountVault.saved == nil)
        store.signIn("42", "e")
        api.nextProfile = .success(profile("43"))
        await store.refreshProfile()
        precondition(!store.isAuthenticated && !store.isRestoring && IumrahAccountVault.saved == nil)
        print("PASS current rejection and conflicting profile identity clear the session")
    }
}
'''
with tempfile.TemporaryDirectory() as temp:
    program = Path(temp) / 'ProfileTests.swift'
    executable = Path(temp) / 'profile'
    program.write_text(swift)
    subprocess.run(['swiftc', '-parse-as-library', source / 'Core/IumrahSeamlessBookingPolicy.swift',
                    program, '-o', executable], check=True)
    subprocess.run([executable], check=True, timeout=15)
