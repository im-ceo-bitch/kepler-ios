#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
import ActivityKit
import Foundation

struct IumrahFlightActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let status: String
        let observed: Double
        let departure: Double?
        let arrival: Double?
        let gate: String?
        let terminal: String?
        let baggage: String?
    }
    let number: String
    let origin: String
    let destination: String
    let flightKey: String
    let bookingID: String
    let control: String
}
#endif
