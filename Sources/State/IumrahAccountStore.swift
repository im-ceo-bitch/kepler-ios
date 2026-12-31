import Foundation
import Security
import Combine

@MainActor
final class IumrahAccountStore: ObservableObject {
    @Published private(set) var account: IumrahAccountProfile?
    @Published private(set) var isRestoring = false
    @Published private(set) var lastError: String?

    private let service = IumrahAccountService()
    private var token: String? {
        didSet {
            guard oldValue != token else { return }
            profileRequest?.task.cancel()
            profileRequest = nil
            identityRequest?.task.cancel()
            identityRequest = nil
            identityCache = nil
            isRestoring = false
            IumrahFamilyLocationSession.shared.validateScope(token)
            #if IUMRAH_LOCATION_PUSH_ENABLED && os(iOS) && !targetEnvironment(macCatalyst)
            IumrahFamilyLocationPushEnrollment.shared.validateScope(token)
            #endif
            if oldValue != nil && token == nil { IumrahTravelWalletVault.purgeAll() }
        }
    }

    init() {
        LegacyClientIdentityCleanup.purge()
        if let saved = IumrahAccountVault.load() {
            token = saved.token
            account = saved.account
        }
    }

    var isAuthenticated: Bool { token != nil && account != nil }
    var iumrahID: String? { account?.iumrahID }
    var bearerToken: String? { token }

    func authorizationHeaders(bookingToken: String? = nil) -> [String: String] {
        var headers: [String: String] = [:]
        if let token, !token.isEmpty { headers["Authorization"] = "Bearer \(token)" }
        if let bookingToken, !bookingToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            headers["x-booking-token"] = bookingToken
        }
        return headers
    }

    private var profileRequest: (id: UUID, task: Task<Void, Never>)?
    private var identityRequest: (id: UUID, task: Task<IumrahPublicIdentityLinkResponse, Error>)?
    private var identityCache: (value: IumrahPublicIdentityLinkResponse, date: Date)?

    func restore() async {
        guard let owner = token else { return }
        await refreshProfile()
        guard token == owner, lastError == nil, !Task.isCancelled else { return }
        _ = try? await service.registerCurrentSession(token: owner, locale: Locale.current.identifier)
    }

    /// A manual pull shares an in-flight startup read, and never registers the device.
    func refreshProfile() async {
        guard let owner = token else { return }
        if let request = profileRequest { await request.task.value; return }
        let id = UUID()
        let original = account
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.profileRequest?.id == id {
                    self.profileRequest = nil
                    self.isRestoring = false
                }
            }
            do {
                guard !Task.isCancelled, self.token == owner, self.profileRequest?.id == id else { return }
                let profile = try await self.service.session(token: owner)
                guard !Task.isCancelled, self.token == owner, self.profileRequest?.id == id,
                      self.account == original else { return }
                if let previous = original?.iumrahID, previous != profile.iumrahID,
                   !IumrahSeamlessBookingPolicy.sameIdentity(previous, profile.iumrahID) {
                    self.clearLocalSession()
                    return
                }
                if self.account != profile {
                    self.account = profile
                    IumrahAccountVault.save(.init(token: owner, account: profile))
                }
                self.lastError = nil
            } catch {
                guard !Task.isCancelled, self.token == owner, self.profileRequest?.id == id, self.account == original else { return }
                switch error {
                case APIError.status(401), APIError.status(403), APIError.server(401, _), APIError.server(403, _):
                    self.clearLocalSession()
                default:
                    self.lastError = error.localizedDescription
                }
            }
        }
        isRestoring = true
        profileRequest = (id, task)
        await task.value
    }

    @discardableResult
    func activate(bookingID: String, bookingToken: String, password: String, locale: String = Locale.current.identifier) async throws -> IumrahAccountProfile {
        let response = try await service.activate(
            bookingID: bookingID,
            bookingToken: bookingToken,
            password: password,
            locale: locale
        )
        setSession(response)
        return response.account
    }

    func startActivationEmail(bookingID: String, bookingToken: String, email: String, locale: String) async throws -> IumrahEmailChallengeStartResponse {
        try await service.startActivationEmail(
            bookingID: bookingID,
            bookingToken: bookingToken,
            email: email,
            locale: locale
        )
    }

    @discardableResult
    func confirmActivationEmail(
        bookingID: String,
        bookingToken: String,
        challengeID: String,
        code: String,
        locale: String
    ) async throws -> IumrahAccountProfile {
        let response = try await service.confirmActivationEmail(
            bookingID: bookingID,
            bookingToken: bookingToken,
            challengeID: challengeID,
            code: code,
            locale: locale
        )
        setSession(response)
        return response.account
    }

    func startActivationSMS(bookingID: String, bookingToken: String, phone: String, locale: String) async throws -> IumrahPhoneChallengeStartResponse {
        try await service.startActivationSMS(
            bookingID: bookingID,
            bookingToken: bookingToken,
            phone: phone,
            locale: locale
        )
    }

    @discardableResult
    func confirmActivationSMS(
        bookingID: String,
        bookingToken: String,
        challengeID: String,
        code: String,
        locale: String
    ) async throws -> IumrahAccountProfile {
        let response = try await service.confirmActivationSMS(
            bookingID: bookingID,
            bookingToken: bookingToken,
            challengeID: challengeID,
            code: code,
            locale: locale
        )
        setSession(response)
        return response.account
    }

    @discardableResult
    func login(identifier: String, password: String, locale: String = Locale.current.identifier) async throws -> IumrahAccountProfile {
        let response = try await service.login(identifier: identifier, password: password, locale: locale)
        setSession(response)
        _ = try? await service.registerCurrentSession(token: response.session.token, locale: locale)
        return response.account
    }

    func startEmailLogin(email: String, locale: String = Locale.current.identifier) async throws -> IumrahEmailChallengeStartResponse {
        try await service.startEmailLogin(email: email, locale: locale)
    }

    @discardableResult
    func confirmEmailLogin(challengeID: String, code: String, locale: String = Locale.current.identifier) async throws -> IumrahAccountProfile {
        let response = try await service.confirmEmailLogin(challengeID: challengeID, code: code, locale: locale)
        return await acceptVerifiedSession(response, locale: locale)
    }

    /// Used only for successful server-side OTP verification (registration and booking activation).
    /// Persists the SAME issued session instead of attempting a second password login.
    @discardableResult
    func acceptVerifiedSession(_ response: IumrahAccountAuthResponse, locale: String) async -> IumrahAccountProfile {
        setSession(response)
        _ = try? await service.registerCurrentSession(token: response.session.token, locale: locale)
        return response.account
    }

    func startPhoneLogin(phone: String, locale: String = Locale.current.identifier) async throws -> IumrahPhoneLoginStartResponse {
        try await service.startPhoneLogin(phone: phone, locale: locale)
    }

    @discardableResult
    func confirmPhoneLogin(challengeID: String, code: String, locale: String = Locale.current.identifier) async throws -> IumrahAccountProfile {
        let response = try await service.confirmPhoneLogin(challengeID: challengeID, code: code, locale: locale)
        setSession(response)
        _ = try? await service.registerCurrentSession(token: response.session.token, locale: locale)
        return response.account
    }


    func startPhoneRegistration(
        phone: String,
        firstName: String,
        lastName: String,
        locale: String = Locale.current.identifier
    ) async throws -> IumrahPhoneLoginStartResponse {
        try await service.startPhoneRegistration(
            phone: phone,
            firstName: firstName,
            lastName: lastName,
            locale: locale
        )
    }

    @discardableResult
    func confirmPhoneRegistration(
        challengeID: String,
        code: String,
        locale: String = Locale.current.identifier
    ) async throws -> IumrahAccountProfile {
        let response = try await service.confirmPhoneRegistration(
            challengeID: challengeID,
            code: code,
            locale: locale
        )
        setSession(response)
        _ = try? await service.registerCurrentSession(token: response.session.token, locale: locale)
        return response.account
    }

    @discardableResult
    func signInWithApple(_ credential: IumrahAppleCredential, locale: String) async throws -> IumrahAccountProfile {
        let response = try await service.signInWithApple(credential, locale: locale)
        setSession(response)
        _ = try? await service.registerCurrentSession(token: response.session.token, locale: locale)
        return response.account
    }

    @discardableResult
    func signInWithGoogle(_ credential: IumrahGoogleCredential, locale: String) async throws -> IumrahAccountProfile {
        let response = try await service.signInWithGoogle(credential, locale: locale)
        setSession(response)
        _ = try? await service.registerCurrentSession(token: response.session.token, locale: locale)
        return response.account
    }

    @discardableResult
    func updateProfile(firstName: String, lastName: String, phone: String, email: String, telegram: String, whatsapp: String) async throws -> IumrahAccountProfile {
        guard let token else { throw APIError.status(401) }
        let profile = try await service.updateProfile(
            .init(firstName: firstName, lastName: lastName, phone: phone, email: email, telegram: telegram, whatsapp: whatsapp),
            token: token
        )
        guard self.token == token else { throw CancellationError() }
        account = profile
        lastError = nil
        IumrahAccountVault.save(.init(token: token, account: profile))
        return profile
    }

    func deleteAccount() async throws {
        guard let token else { throw APIError.status(401) }
        try await service.deleteAccount(token: token)
        guard self.token == token else { return }
        await logout()
    }

    func logout() async {
        let previousToken = token
        IumrahGoogleSignInSupport.signOutProviderSession()
        token = nil
        account = nil
        lastError = nil
        IumrahAccountVault.clear()
        if let previousToken { await service.logout(token: previousToken) }
    }

    func walletPassData() async throws -> Data {
        guard let token else { throw APIError.status(401) }
        return try await service.walletPass(token: token)
    }

    func publicIdentityLink() async throws -> IumrahPublicIdentityLinkResponse {
        guard let token else { throw APIError.status(401) }
        if let cache = identityCache, (0..<60).contains(Date().timeIntervalSince(cache.date)),
           iumrahID == cache.value.iumrahID || IumrahSeamlessBookingPolicy.sameIdentity(iumrahID, cache.value.iumrahID) {
            return cache.value
        }
        if let request = identityRequest { return try await request.task.value }
        let id = UUID()
        let task = Task { @MainActor [weak self] () throws -> IumrahPublicIdentityLinkResponse in
            guard let self else { throw CancellationError() }
            defer { if self.identityRequest?.id == id { self.identityRequest = nil } }
            guard !Task.isCancelled, self.token == token, self.identityRequest?.id == id else { throw CancellationError() }
            let value = try await self.service.publicIdentityLink(token: token)
            guard !Task.isCancelled, self.token == token, self.identityRequest?.id == id,
                  value.ok, !value.url.isEmpty,
                  self.iumrahID == value.iumrahID || IumrahSeamlessBookingPolicy.sameIdentity(self.iumrahID, value.iumrahID)
                else { throw CancellationError() }
            self.identityCache = (value, Date())
            return value
        }
        identityRequest = (id, task)
        return try await task.value
    }

    func securityOverview(locale: String) async throws -> IumrahSecurityOverview {
        guard let token else { throw APIError.status(401) }
        _ = try await service.registerCurrentSession(token: token, locale: locale)
        return try await service.securityOverview(token: token)
    }

    func claimPrimaryDevice(password: String) async throws -> IumrahSecurityOverview {
        guard let token else { throw APIError.status(401) }
        return try await service.claimPrimaryDevice(password: password, token: token)
    }


    func authorizeSensitiveAction(password: String) async throws -> IumrahSensitiveAuthorizationResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.authorizeSensitiveAction(password: password, token: token)
    }


    func authorizeSensitiveActionWithApple(_ credential: IumrahAppleCredential) async throws -> IumrahSensitiveAuthorizationResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.authorizeSensitiveActionWithApple(credential, token: token)
    }

    func authorizeSensitiveActionWithGoogle(_ credential: IumrahGoogleCredential) async throws -> IumrahSensitiveAuthorizationResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.authorizeSensitiveActionWithGoogle(credential, token: token)
    }

    func startPrimaryRecovery(method: String, locale: String) async throws -> IumrahPrimaryRecoveryStartResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.startPrimaryRecovery(method: method, locale: locale, token: token)
    }

    func confirmPrimaryRecovery(method: String, challengeID: String, code: String) async throws -> IumrahSensitiveAuthorizationResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.confirmPrimaryRecovery(method: method, challengeID: challengeID, code: code, token: token)
    }

    func terminateSecuritySession(id: String) async throws -> Bool {
        guard let token else { throw APIError.status(401) }
        let response = try await service.terminateSession(id: id, token: token)
        if response.signedOut { clearLocalSession() }
        return response.signedOut
    }

    func linkApple(_ credential: IumrahAppleCredential) async throws -> IumrahAppleLinkResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.linkApple(credential, token: token)
    }

    func unlinkApple() async throws {
        guard let token else { throw APIError.status(401) }
        _ = try await service.unlinkApple(token: token)
    }

    func linkGoogle(_ credential: IumrahGoogleCredential) async throws -> IumrahGoogleLinkResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.linkGoogle(credential, token: token)
    }

    func unlinkGoogle() async throws {
        guard let token else { throw APIError.status(401) }
        _ = try await service.unlinkGoogle(token: token)
    }

    func startPhoneVerification(phone: String, locale: String, securityProof: String) async throws -> IumrahPhoneChallengeStartResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.startPhoneVerification(phone: phone, locale: locale, securityProof: securityProof, token: token)
    }

    func confirmPhoneVerification(challengeID: String, code: String, securityProof: String) async throws -> IumrahPhoneVerificationResponse {
        guard let token else { throw APIError.status(401) }
        let response = try await service.confirmPhoneVerification(challengeID: challengeID, code: code, securityProof: securityProof, token: token)
        if let profile = account {
            let updated = IumrahAccountProfile(
                iumrahID: profile.iumrahID,
                displayName: profile.displayName,
                firstName: profile.firstName,
                lastName: profile.lastName,
                phone: response.phone,
                email: profile.email,
                telegram: profile.telegram,
                whatsapp: profile.whatsapp
            )
            account = updated
            IumrahAccountVault.save(.init(token: token, account: updated))
        }
        return response
    }

    func startEmailVerification(email: String, locale: String, securityProof: String) async throws -> IumrahEmailChallengeStartResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.startEmailVerification(email: email, locale: locale, securityProof: securityProof, token: token)
    }

    func confirmEmailVerification(challengeID: String, code: String, securityProof: String) async throws -> IumrahEmailChallengeConfirmResponse {
        guard let token else { throw APIError.status(401) }
        let response = try await service.confirmEmailVerification(challengeID: challengeID, code: code, securityProof: securityProof, token: token)
        if let profile = account {
            let updated = IumrahAccountProfile(
                iumrahID: profile.iumrahID,
                displayName: profile.displayName,
                firstName: profile.firstName,
                lastName: profile.lastName,
                phone: profile.phone,
                email: response.email,
                telegram: profile.telegram,
                whatsapp: profile.whatsapp
            )
            account = updated
            IumrahAccountVault.save(.init(token: token, account: updated))
        }
        return response
    }

    func changePassword(currentPassword: String, newPassword: String) async throws -> IumrahPasswordChangeResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.changePassword(currentPassword: currentPassword, newPassword: newPassword, token: token)
    }

    func startPasswordRecovery(email: String, locale: String) async throws -> IumrahEmailChallengeStartResponse {
        try await service.startPasswordRecovery(email: email, locale: locale)
    }

    func confirmPasswordRecovery(challengeID: String, code: String, newPassword: String) async throws -> IumrahPasswordRecoveryResponse {
        try await service.confirmPasswordRecovery(challengeID: challengeID, code: code, newPassword: newPassword)
    }

    func linkBooking(bookingID: String, bookingToken: String) async throws -> IumrahAccountLinkBookingResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.linkBooking(bookingID: bookingID, bookingToken: bookingToken, token: token)
    }

    func accountTrips() async throws -> [ClientTripSnapshot] {
        guard let token else { throw APIError.status(401) }
        return try await service.trips(token: token)
    }

    func tripDetail(bookingID: String) async throws -> IumrahAccountTripDetailResponse {
        guard let token else { throw APIError.status(401) }
        return try await service.tripDetail(bookingID: bookingID, token: token)
    }

    private func setSession(_ response: IumrahAccountAuthResponse) {
        if let previous = account?.iumrahID, !IumrahSeamlessBookingPolicy.sameIdentity(previous, response.account.iumrahID) { IumrahTravelWalletVault.purgeAll() }
        token = response.session.token
        account = response.account
        lastError = nil
        IumrahAccountVault.save(.init(token: response.session.token, account: response.account))
    }

    private func clearLocalSession() {
        IumrahGoogleSignInSupport.signOutProviderSession()
        token = nil
        account = nil
        lastError = nil
        IumrahAccountVault.clear()
    }
}

private struct StoredIumrahAccountSession: Codable {
    let token: String
    let account: IumrahAccountProfile
}

private enum IumrahAccountVault {
    private static let service = "com.iumrah.app.iumrah-account"
    private static let account = "session"

    static func load() -> StoredIumrahAccountSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(StoredIumrahAccountSession.self, from: data)
    }

    static func save(_ value: StoredIumrahAccountSession) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let update: [String: Any] = [kSecValueData as String: data]
        if SecItemUpdate(base as CFDictionary, update as CFDictionary) == errSecSuccess { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        _ = SecItemAdd(add as CFDictionary, nil)
    }

    static func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
