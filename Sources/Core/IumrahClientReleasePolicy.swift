import Foundation

/// Client-only reconstruction. Keep the existing production API, and do not
/// send account tokens, positions or APNs tokens to unverified new endpoints.
/// Enable each capability only after its replacement server contract is tested.
enum IumrahClientReleasePolicy {
    static let airportBoardEnabled = false
    static let familyEnabled = false
    static let remoteFlightActivitiesEnabled = false
    static let remoteJourneyNotificationsEnabled = false

    static func allowsRequest(path: String) -> Bool {
        let normalized = path.split(separator: "/").joined(separator: "/")
        let endpoint = "/" + normalized
        func matches(_ root: String) -> Bool { endpoint == root || endpoint.hasPrefix(root + "/") }
        if matches("/api/package/airports/board") { return airportBoardEnabled }
        if matches("/api/package/family/circle") { return familyEnabled }
        if matches("/api/package/flights/live-activity") { return remoteFlightActivitiesEnabled }
        if matches("/api/package/journey/notifications") { return remoteJourneyNotificationsEnabled }
        return true
    }
}
