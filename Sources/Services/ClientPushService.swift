import Foundation

struct ClientPushService {
    private let api = APIClient.shared

    func register(
        deviceToken: String,
        bookingID: String,
        headers: [String: String],
        locale: String,
        environment: String = "production"
    ) async throws -> Bool? {
        let response: ClientPushRegistrationResponse = try await api.post(
            "/api/catalog/hotels/client/push/devices",
            body: ClientPushRegistrationRequest(
                deviceToken: deviceToken,
                bookingID: bookingID,
                environment: environment,
                appBundleID: AppIdentity.runtimeBundleID,
                locale: locale,
                soundMode: IumrahNotificationSound.mode
            ),
            headers: headers
        )
        guard response.ok else { throw APIError.invalidResponse }
        return response.ready
    }
}

private struct ClientPushRegistrationRequest: Encodable {
    let deviceToken: String
    let bookingID: String
    let environment: String
    let appBundleID: String
    let locale: String
    let soundMode: String
}

private struct ClientPushRegistrationResponse: Decodable {
    let ok: Bool
    let ready: Bool?
    let bookingID: String?
}
