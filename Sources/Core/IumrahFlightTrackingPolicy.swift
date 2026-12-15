import Foundation

enum IumrahFlightTrackingPolicy {
    static func airborne(_ status: String?) -> Bool { ["Departed", "EnRoute", "Approaching"].contains(status ?? "") }
    static func current(_ result: IumrahFlightDetailResult?, now: Date) -> IumrahFlightTrackPoint? {
        guard let result, IumrahFlightIntelligencePolicy.isFresh(result, now: now), airborne(result.detail?.status), let p = result.detail?.position, let stamp = p.reportedAt else { return nil }
        let point = IumrahFlightTrackPoint(latitude: p.latitude, longitude: p.longitude, reportedAt: stamp)
        guard point.valid, let date = point.date, (-60...900).contains(now.timeIntervalSince(date)) else { return nil }
        return point
    }
    static func merge(_ old: [IumrahFlightTrackPoint], _ new: [IumrahFlightTrackPoint], now: Date) -> [IumrahFlightTrackPoint] {
        var byDate: [Date: IumrahFlightTrackPoint] = [:]
        for point in old + new {
            guard point.valid, let date = point.date, (-60...43200).contains(now.timeIntervalSince(date)) else { continue }
            if byDate[date] == nil { byDate[date] = point }
        }
        return Array(byDate.sorted { $0.key < $1.key }.suffix(120).map(\.value))
    }
    // No extrapolation: bearing is derived solely from consecutive observations.
    static func bearing(_ a: IumrahFlightTrackPoint, _ b: IumrahFlightTrackPoint) -> Double? {
        guard a.valid, b.valid, a.latitude != b.latitude || a.longitude != b.longitude else { return nil }
        let rad = Double.pi / 180, x = a.latitude * rad, y = b.latitude * rad, d = (b.longitude - a.longitude) * rad
        let angle = atan2(sin(d) * cos(y), cos(x) * sin(y) - sin(x) * cos(y) * cos(d)) / rad
        return (angle + 360).truncatingRemainder(dividingBy: 360)
    }
    static func progress(start: Date?, end: Date?, now: Date) -> Double? {
        guard let start, let end, end > start, now >= start, now <= end else { return nil }
        return now.timeIntervalSince(start) / end.timeIntervalSince(start)
    }
    static func canStart(departure: Date?, arrival: Date?, status: String?, now: Date) -> Bool {
        guard let departure, !IumrahFlightIntelligencePolicy.terminal(status) else { return false }
        let end = arrival ?? departure.addingTimeInterval(8 * 3600)
        return departure.timeIntervalSince(now) <= 2 * 3600 && end > now && departure >= now.addingTimeInterval(-8 * 3600)
    }
}
