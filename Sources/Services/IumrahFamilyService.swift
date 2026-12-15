import Foundation

struct IumrahFamilyCommand: Encodable {
    let action: String
    var id: String? = nil
    var bookingID: String? = nil
    var targetID: String? = nil
    var code: String? = nil
    var adultConsent: Bool? = nil
    var duration: Int? = nil
    var sound: Bool? = nil
    var latitude: Double? = nil
    var longitude: Double? = nil
    var accuracy: Double? = nil
    var observed: Double? = nil
    var kind: String? = nil
    var signalID: String? = nil
    var peer: String? = nil
    var deviceToken: String? = nil
    var battery: Int? = nil
    var arrivalAlerts: Bool? = nil
    var meetingObserved: Double? = nil
    var locationPushConsent: Bool? = nil
}
struct IumrahFamilyResponse: Decodable { let ok: Bool; let links: [IumrahFamilyLink]?; let code: String? }
enum IumrahFamilyService {
    private static let path = "/api/package/family/circle"
    static func list(token: String) async throws -> [IumrahFamilyLink] {
        let response: IumrahFamilyResponse = try await APIClient.shared.get(path, headers: ["Authorization": "Bearer " + token], timeoutInterval: 12)
        guard response.ok, let links = response.links, links.count <= 24 else { throw APIError.invalidResponse }
        return links
    }
    static func send(_ command: IumrahFamilyCommand, token: String) async throws -> IumrahFamilyResponse {
        let response: IumrahFamilyResponse = try await APIClient.shared.post(path, body: command, headers: ["Authorization": "Bearer " + token], timeoutInterval: 12)
        guard response.ok else { throw APIError.invalidResponse }; return response
    }
}
