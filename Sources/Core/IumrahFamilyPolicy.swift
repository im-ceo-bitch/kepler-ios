import Foundation

struct IumrahFamilyPosition: Codable, Equatable {
    let latitude: Double
    let longitude: Double
    var accuracy: Double? = nil
    let observed: Double // unix milliseconds, never inferred from device clock at display
    var date: Date { Date(timeIntervalSince1970: observed / 1000) }
    func usable(now: Date = .now) -> Bool {
        latitude.isFinite && longitude.isFinite && abs(latitude) <= 90 && abs(longitude) <= 180 && observed.isFinite && date <= now.addingTimeInterval(10) && now.timeIntervalSince(date) < 86400 && (accuracy.map { $0.isFinite && (0...10000).contains($0) } ?? true)
    }
    func recent(now: Date = .now) -> Bool { usable(now: now) && now.timeIntervalSince(date) <= 120 }
}
struct IumrahFamilyTrip: Decodable, Equatable {
    struct Route: Decodable, Equatable { let origin: String; let destination: String }
    let status: String
    let startDate: String?
    let endDate: String?
    let updatedAt: String?
    let route: Route?
    struct Flight: Decodable, Equatable { let number: String; let origin: String; let destination: String; let departure: Double; let status: String?; let observed: Double? }
    let flights: [Flight]?
}
struct IumrahFamilyBattery: Decodable, Equatable {
    let percent: Int
    let observed: Double
    func usable(now: Date = .now) -> Bool { (0...100).contains(percent) && observed.isFinite && observed <= now.timeIntervalSince1970 * 1000 + 10000 && observed > now.timeIntervalSince1970 * 1000 - 900000 }
}
struct IumrahFamilySignal: Decodable, Equatable { let kind: String; let id: String; let at: Double }
struct IumrahFamilyLink: Decodable, Equatable, Identifiable {
    let id: String
    let role: String
    let otherID: String
    let accepted: Bool
    let expires: Double
    let shareUntil: Double
    let sound: Bool
    let myShareUntil: Double
    let mySound: Bool
    let trip: IumrahFamilyTrip
    let bookingID: String?
    let position: IumrahFamilyPosition?
    let meeting: IumrahFamilyPosition?
    let signal: IumrahFamilySignal?
    let peer: String?
    var battery: IumrahFamilyBattery? = nil
    var arrival: IumrahFamilySignal? = nil
    var locationPushAvailable: Bool? = nil
    var myLocationPushAvailable: Bool? = nil
    var isOwner: Bool { role == "owner" }
    func sharing(now: Date = .now) -> Bool { accepted && IumrahFamilyPolicy.active(trip.status) && shareUntil.isFinite && expires.isFinite && min(shareUntil, expires) > now.timeIntervalSince1970 * 1000 }
    func mySharing(now: Date = .now) -> Bool { accepted && IumrahFamilyPolicy.active(trip.status) && myShareUntil.isFinite && expires.isFinite && min(myShareUntil, expires) > now.timeIntervalSince1970 * 1000 }
    func visiblePosition(now: Date = .now) -> IumrahFamilyPosition? { guard sharing(now: now), let position, position.usable(now: now) else { return nil }; return position }
    func visibleBattery(now: Date = .now) -> IumrahFamilyBattery? {
        guard let position = visiblePosition(now: now), let battery, battery.usable(now: now), battery.observed == position.observed else { return nil }; return battery
    }
    func visibleArrival(now: Date = .now) -> IumrahFamilySignal? {
        guard sharing(now: now), let meeting = visibleMeeting(now: now), let arrival, arrival.kind == "meeting_arrival", arrival.at.isFinite, arrival.at >= meeting.observed, arrival.at <= now.timeIntervalSince1970 * 1000 + 10000, arrival.at > now.timeIntervalSince1970 * 1000 - 86400000 else { return nil }; return arrival
    }
    func visibleMeeting(now: Date = .now) -> IumrahFamilyPosition? { guard accepted, IumrahFamilyPolicy.active(trip.status), expires > now.timeIntervalSince1970 * 1000, let meeting, meeting.usable(now: now) else { return nil }; return meeting }
}
enum IumrahFamilyPolicy {
    static func active(_ status: String) -> Bool { ["PAID", "BOOKING_CONFIRMED", "DOCUMENTS_READY", "READY_TO_TRAVEL", "IN_TRIP"].contains(status) }
    static func target(_ value: String) -> Bool { value.utf8.count == 8 && value.utf8.allSatisfy { (48...57).contains($0) } && Int(value).map { $0 > 0 } == true }
    static func invite(_ value: String) -> Bool { value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } }
    static func mayDisplay(_ responseToken: String?, current: String?, active: Bool) -> Bool { active && current != nil && current == responseToken }
    static func packageTotal(_ value: Double) -> Double? { value.isFinite && value >= 0 ? value : nil }
}
