import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Shares the ephemeral, no-redirect transport with the observer workspace.
/// A QR value, device secret and position never become URL query parameters.
enum TogetherService {
    struct Credentials: Equatable {
        let token: String?
        let guest: String?
    }

    static func request(_ command: TogetherCommand, credentials: Credentials) throws -> URLRequest {
        let path = "/api/package/family/invitations"
        var headers = ["Cache-Control": "no-store"]
        guard IumrahClientReleasePolicy.allowsRequest(path: path) else { throw FamilyAccessError.unavailable }
        if let token = credentials.token {
            guard credentials.guest == nil, !token.isEmpty,
                  token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw FamilyAccessError.invalid }
            headers["Authorization"] = "Bearer " + token
        } else if let key = credentials.guest {
            guard IumrahFamilyPolicy.invite(key) else { throw FamilyAccessError.invalid }
            headers["X-Family-Session"] = key
        } else if command.op != "preview" {
            // Logout can revoke the installation even after its session has expired.
            guard command.op == "push", command.enabled == false,
                  command.token == nil, command.environment == nil, command.locale == nil,
                  let key = command.installation, IumrahFamilyPolicy.invite(key),
                  (command.revision ?? 0) > 0 else { throw FamilyAccessError(code: "SESSION_INVALID") }
        }
        var req = try APITransport.request(path, method: "POST", headers: headers, timeout: 12, contentType: "application/json")
        req.httpBody = try JSONEncoder().encode(command)
        req.httpShouldHandleCookies = false
        req.cachePolicy = .reloadIgnoringLocalCacheData
        return req
    }

    static func send(_ command: TogetherCommand, credentials: Credentials) async throws -> TogetherResponse {
        let req = try request(command, credentials: credentials)
        let (data, response) = try await FamilyAccessService.client.data(for: req)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.url == req.url, data.count <= 1_048_576
        else { throw FamilyAccessError.unavailable }
        return try decode(data, status: http.statusCode)
    }

    static func decode(_ data: Data, status: Int) throws -> TogetherResponse {
        struct Failure: Decodable { let error: String }
        let decoder = JSONDecoder()
        if let failure = try? decoder.decode(Failure.self, from: data) {
            throw FamilyAccessError(code: failure.error)
        }
        guard (200..<300).contains(status),
              let response = try? decoder.decode(TogetherResponse.self, from: data), response.ok
        else { throw FamilyAccessError.unavailable }
        return response
    }
}
