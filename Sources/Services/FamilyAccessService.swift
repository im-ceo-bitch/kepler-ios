import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct FamilyAccessRequest: Encodable {
    enum Action: String, Encodable {
        case preview, accept, decline, issue, confirm, revoke, leave, list, upgrade, update, position, signal, care, template
        case startLocation, stopLocation, ask, acknowledge, history
    }
    let action: Action
    var id: String?
    var code: String?
    var bookingID: String?
    var contact: String?
    var replacing: String?
    var requestKey: String?
    var adult: Bool?
    var access: FamilyGrant?
    var label: String?
    var revision: Int?
    var paused: Bool?
    var latitude, longitude, accuracyMeters, measuredAt: Double?
    var batteryPercent: Int?
    var kind: String?
    var care: FamilyCarePayload?
    var purpose: String?
    var until, at: Double?
}

struct FamilyAccessResponse: Decodable {
    let ok: Bool
    var item: FamilyAccessItem?
    var code: String?
    var sent: [FamilyAccessItem]?
    var received: [FamilyAccessItem]?
    var personalTrips: [FamilyPersonalTrip]?
    var template: FamilyPackageTemplate?
    var canRepeat: Bool?
    var locationUntil: Double?
    var history: [FamilySharedPoint]?
}

protocol FamilyAccessTransport: Sendable {
    func send(_ command: FamilyAccessRequest, token: String?, session: String?) async throws -> FamilyAccessResponse
}

/// Same first-party origin and routing header as APIClient. Invitation secrets
/// never go in a URL, a persisted request, a diagnostic message or a redirect.
struct FamilyAccessService: FamilyAccessTransport {
    private static let path = "/api/package/family/invitations"

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private static let client: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForResource = 20
        return URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
    }()

    static func request(_ command: FamilyAccessRequest, token: String?, session: String?) throws -> URLRequest {
        guard IumrahClientReleasePolicy.allowsRequest(path: path) else { throw FamilyAccessError.unavailable }
        var headers = ["Cache-Control": "no-store"]
        if let token {
            guard !token.isEmpty, token.utf8.allSatisfy({ (33...126).contains($0) }) else {
                throw FamilyAccessError(code: "ACCOUNT_REQUIRED")
            }
            headers["Authorization"] = "Bearer " + token
        }
        if let session {
            guard IumrahFamilyPolicy.invite(session) else { throw FamilyAccessError.invalid }
            headers["X-Family-Session"] = session
        }
        guard (command.action == .upgrade) == (token != nil && session != nil) else { throw FamilyAccessError.invalid }
        switch command.action {
        case .issue, .confirm, .revoke, .update, .position, .signal, .startLocation, .stopLocation, .acknowledge:
            guard token != nil else { throw FamilyAccessError(code: "ACCOUNT_REQUIRED") }
        case .accept, .list, .leave, .care, .template, .ask, .history:
            guard token != nil || session != nil else { throw FamilyAccessError(code: "SESSION_INVALID") }
        case .upgrade, .preview, .decline: break
        }
        var request = try APITransport.request(path, method: "POST", headers: headers,
                                               timeout: 12, contentType: "application/json")
        request.httpBody = try JSONEncoder().encode(command)
        request.httpShouldHandleCookies = false
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }

    func send(_ command: FamilyAccessRequest, token: String?, session: String?) async throws -> FamilyAccessResponse {
        do {
            try Task.checkCancellation()
            let request = try Self.request(command, token: token, session: session)
            let (data, response) = try await Self.client.data(for: request)
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse, http.url == request.url else {
                throw FamilyAccessError.unavailable
            }
            return try Self.decode(data, status: http.statusCode)
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw FamilyAccessError.sanitized(error)
        }
    }

    static func decode(_ data: Data, status: Int) throws -> FamilyAccessResponse {
        struct Failure: Decodable { let error: String }
        guard data.count <= 2 * 1024 * 1024 else { throw FamilyAccessError.unavailable }
        let decoder = JSONDecoder()
        if let failure = try? decoder.decode(Failure.self, from: data) {
            switch failure.error {
            case "INVALID_REQUEST", "INVALID_CONTACT", "ACCOUNT_REQUIRED", "VERIFIED_CONTACT_REQUIRED",
                 "OWNER_REQUIRED", "WRONG_RECIPIENT", "AGE_REQUIRED", "INVITE_UNAVAILABLE", "INVITE_EXPIRED",
                 "INVITE_USED", "TRIP_UNAVAILABLE", "WRONG_CODE", "RATE_LIMITED", "SESSION_INVALID",
                 "SESSION_CONFLICT", "ACCESS_DENIED", "ACCESS_CHANGED", "INVALID_ACCESS", "TEMPLATE_EMPTY", "FAMILY_UNAVAILABLE", "OFFLINE":
                throw FamilyAccessError(code: failure.error)
            default: throw FamilyAccessError.unavailable
            }
        }
        if status == 429 { throw FamilyAccessError(code: "RATE_LIMITED") }
        guard (200..<300).contains(status),
              let response = try? decoder.decode(FamilyAccessResponse.self, from: data), response.ok else {
            throw FamilyAccessError.unavailable
        }
        return response
    }
}
