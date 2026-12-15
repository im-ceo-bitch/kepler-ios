import Foundation

@main struct IumrahClientReleasePolicySmoke {
    static func main() {
        let blocked = ["/api/package/airports/board", "/api/package/airports/board/", "/api/package/family/circle", "/api/package/family/circle/", "/api/package/flights/live-activity", "/api/package/flights/live-activity/stop", "/api/package/journey/notifications", "/api/package/journey/notifications/stop", "/api//package/family/circle", "/api/package/family/circle/position"]
        let allowed = ["/api/package/health", "/api/bookings", "/api/package/flights/detail", "/api/package/flights/search", "/api/package/hotels/search", "/api/package/client/account/register/email/confirm", "/api/package/client/account/apple/sign-in", "/api/package/client/account", "/api/package/journey", "/api/package/airports", "/api/package/airports/board-other", "/api/package/flights/live-activity-other"]
        for path in blocked { precondition(!IumrahClientReleasePolicy.allowsRequest(path: path), path) }
        for path in allowed { precondition(IumrahClientReleasePolicy.allowsRequest(path: path), path) }
        precondition(!IumrahClientReleasePolicy.airportBoardEnabled && !IumrahClientReleasePolicy.familyEnabled && !IumrahClientReleasePolicy.remoteFlightActivitiesEnabled && !IumrahClientReleasePolicy.remoteJourneyNotificationsEnabled)
        print("Client release gate: \(blocked.count + allowed.count + 4)/\(blocked.count + allowed.count + 4)")
    }
}
