import Foundation

enum IumrahAirportBoardDirection: String, Codable, CaseIterable, Hashable {
    case departure, arrival
    var title: String { self == .departure ? "Вылеты" : "Прилёты" }
    var symbol: String { self == .departure ? "airplane.departure" : "airplane.arrival" }
}
struct IumrahAirportBoardTime: Codable, Hashable {
    var local: String? = nil
    var utc: String? = nil
    var instant: Date? { IumrahFlightIntelligencePolicy.date(utc) ?? IumrahFlightIntelligencePolicy.date(local) }
    var localMinute: String? {
        guard let local, local.count >= 16 else { return nil }
        let text = String(local.prefix(16)).replacingOccurrences(of: " ", with: "T")
        guard text.range(of: #"^\d{4}-\d{2}-\d{2}T([01]\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil else { return nil }
        return text
    }
    func display(zone: TimeZone?) -> String? {
        if let instant, let zone {
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "ru_RU"); formatter.timeZone = zone; formatter.dateFormat = "dd.MM · HH:mm"
            return formatter.string(from: instant)
        }
        if let localMinute { return String(localMinute.prefix(10)) + " · " + String(localMinute.suffix(5)) }
        if let instant {
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "ru_RU"); formatter.timeZone = TimeZone(secondsFromGMT: 0); formatter.dateFormat = "dd.MM · HH:mm 'UTC'"
            return formatter.string(from: instant)
        }
        return nil
    }
}
struct IumrahAirportBoardMovement: Codable, Hashable {
    var airport: String? = nil
    var city: String? = nil
    var scheduled = IumrahAirportBoardTime()
    var revised = IumrahAirportBoardTime()
    var actual = IumrahAirportBoardTime()
    var terminal: String? = nil
    var gate: String? = nil
    var checkInDesk: String? = nil
    var baggageBelt: String? = nil
}
struct IumrahAirportBoardRow: Codable, Hashable, Identifiable {
    let id: String
    let number: String
    let direction: IumrahAirportBoardDirection
    var airline: String? = nil
    var airlineCode: String? = nil
    var codeshareStatus: String? = nil
    var status: String? = nil
    var updatedAt: String? = nil
    let departure: IumrahAirportBoardMovement
    let arrival: IumrahAirportBoardMovement
    var aircraft: String? = nil
    var registration: String? = nil
    var airlineKey: String? { airline ?? airlineCode }
    var own: IumrahAirportBoardMovement { direction == .departure ? departure : arrival }
    var other: IumrahAirportBoardMovement { direction == .departure ? arrival : departure }
    var sortTime: Date? { own.actual.instant ?? own.revised.instant ?? own.scheduled.instant }
    var localSortKey: String { own.actual.localMinute ?? own.revised.localMinute ?? own.scheduled.localMinute ?? "9999" }
    func sourceFresh(now: Date) -> Bool {
        guard let updated = IumrahFlightIntelligencePolicy.date(updatedAt) else { return false }
        return (-60...1800).contains(now.timeIntervalSince(updated))
    }
}
struct IumrahAirportBoardData: Codable, Hashable {
    let rows: [IumrahAirportBoardRow]
    let partial: Bool
    let availableDirections: [IumrahAirportBoardDirection]
}
struct IumrahAirportBoardResult: Codable {
    let airport: String
    var board: IumrahAirportBoardData? = nil
    var reason: String? = nil
    var source: String? = nil
    var observedAt: String? = nil
    var windowStart: String? = nil
    var windowEnd: String? = nil
    var stale: Bool? = nil
    var allowOffline: Bool? = nil
    func usable(now: Date = .now) -> Bool {
        guard board != nil, let observed = IumrahFlightIntelligencePolicy.date(observedAt) else { return false }
        return (-60...86400).contains(now.timeIntervalSince(observed))
    }
    func fresh(now: Date = .now) -> Bool {
        guard usable(now: now), stale != true, reason == nil, let observed = IumrahFlightIntelligencePolicy.date(observedAt) else { return false }
        return (-60...600).contains(now.timeIntervalSince(observed))
    }
}
struct IumrahAirportFlightIdentity: Hashable {
    let number: String
    let origin: String
    let destination: String
    let departure: Date?
    let departureLocalMinute: String?
}
struct IumrahAirportRouteCandidate {
    let id: String
    let outbound: Bool
    let departure: Date?
    let arrival: Date?
    let status: String?
    let fresh: Bool
}
enum IumrahAirportBoardPolicy {
    /// Select the segment for the airport context, without changing booking status.
    /// Recent arrival outranks the return flight several days later; a completed
    /// itinerary opens the last arrival, never pretends to show archived FIDS.
    static func preferredSegment(_ candidates: [IumrahAirportRouteCandidate], arrivalStage: Bool, returningStage: Bool, completed: Bool, now: Date) -> String? {
        let scoped = returningStage && candidates.contains(where: { !$0.outbound }) ? candidates.filter { !$0.outbound } : candidates
        if completed { return scoped.max { ($0.arrival ?? $0.departure ?? .distantPast) < ($1.arrival ?? $1.departure ?? .distantPast) }?.id }
        let sorted = scoped.sorted { ($0.departure ?? .distantFuture) < ($1.departure ?? .distantFuture) }
        if let active = sorted.first(where: { c in c.fresh && ["CheckIn","Boarding","GateClosed","Departed","EnRoute","Approaching","Delayed","Canceled","Cancelled","Diverted"].contains(c.status ?? "") && c.departure.map { abs($0.timeIntervalSince(now)) <= 48*3600 } == true }) { return active.id }
        let recent = sorted.filter { c in
            guard let a = c.arrival, let d = c.departure, d <= now else { return false }
            return (-2*3600...12*3600).contains(now.timeIntervalSince(a)) && (!c.fresh || !["Canceled","Cancelled"].contains(c.status ?? ""))
        }
        if arrivalStage, let closest = recent.min(by: { abs(($0.arrival ?? .distantPast).timeIntervalSince(now)) < abs(($1.arrival ?? .distantPast).timeIntervalSince(now)) }) { return closest.id }
        if let arrived = recent.last(where: { c in c.fresh && c.status == "Arrived" && c.arrival.map { abs(now.timeIntervalSince($0)) <= 2*3600 } == true }) { return arrived.id }
        if let current = sorted.first(where: { c in guard let d=c.departure, let a=c.arrival else { return false }; return d<=now && a>=now && (!c.fresh || !["Arrived","Canceled","Cancelled"].contains(c.status ?? "")) }) { return current.id }
        if let next = sorted.first(where: { ($0.departure ?? .distantPast)>now }) { return next.id }
        return sorted.last?.id
    }
    static let priority = ["TAS","FEG","NMA","AZN","SKD","BHK","KSQ","TMJ","UGC","JED","MED","TIF"]
    static let cities = ["TAS":"Ташкент","FEG":"Фергана","NMA":"Наманган","AZN":"Андижан","SKD":"Самарканд","BHK":"Бухара","KSQ":"Карши","TMJ":"Термез","UGC":"Ургенч","JED":"Джидда","MED":"Медина","TIF":"Таиф","RUH":"Эр-Рияд","IST":"Стамбул","SAW":"Стамбул","DXB":"Дубай","DOH":"Доха","NCU":"Нукус","NAV":"Навои","ALA":"Алматы","NQZ":"Астана","SHJ":"Шарджа","AUH":"Абу-Даби"]
    static func code(_ value: String) -> String? {
        let code = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return code.range(of: #"^[A-Z]{3}$"#, options: .regularExpression) != nil ? code : nil
    }
    static func number(_ value: String) -> String { value.uppercased().filter { !$0.isWhitespace && $0 != "-" } }
    static func mine(_ row: IumrahAirportBoardRow, identities: [IumrahAirportFlightIdentity]) -> Bool {
        identities.contains { i in
            guard let origin = code(i.origin), let destination = code(i.destination), number(i.number) == number(row.number), origin == row.departure.airport, destination == row.arrival.airport else { return false }
            // Absolute time wins; never use a local fallback when both absolute times disagree.
            if let a = i.departure, let b = row.departure.scheduled.instant { return abs(a.timeIntervalSince(b)) < 60 }
            guard let a = i.departureLocalMinute, let b = row.departure.scheduled.localMinute else { return false }
            return a == b
        }
    }
    static func filtered(_ rows: [IumrahAirportBoardRow], direction: IumrahAirportBoardDirection, query: String, airline: String, terminal: String, status: String, onlyMine: Bool, identities: [IumrahAirportFlightIdentity]) -> [IumrahAirportBoardRow] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return rows.filter { r in
            guard r.direction == direction, airline.isEmpty || r.airlineKey == airline, terminal.isEmpty || r.own.terminal == terminal, status.isEmpty || r.status == status, !onlyMine || mine(r, identities: identities) else { return false }
            let fields = [r.number, r.airline ?? "", r.airlineCode ?? "", r.other.airport ?? "", r.other.city ?? "", cities[r.other.airport ?? ""] ?? ""]
            return q.isEmpty || fields.contains { $0.localizedCaseInsensitiveContains(q) } || (!number(q).isEmpty && number(r.number).contains(number(q)))
        }.sorted { a,b in
            if let at = a.sortTime, let bt = b.sortTime { if at != bt { return at < bt } }
            else if (a.sortTime != nil) != (b.sortTime != nil) { return a.sortTime != nil }
            if a.localSortKey != b.localSortKey { return a.localSortKey < b.localSortKey }
            return a.id < b.id
        }
    }
    static func suggestedDirection(status: String?, fresh: Bool, arrivalStage: Bool, departure: Date?, arrival: Date?, now: Date) -> IumrahAirportBoardDirection {
        if fresh && ["Departed","EnRoute","Approaching","Arrived"].contains(status ?? "") { return .arrival }
        if fresh && ["CheckIn","Boarding","GateClosed","Delayed","Canceled","Cancelled"].contains(status ?? "") { return .departure }
        if arrivalStage { return .arrival }
        if let departure, let arrival, departure <= now, now <= arrival.addingTimeInterval(2*3600) { return .arrival }
        return .departure
    }
    static func reason(_ value: String?) -> String {
        switch value {
        case "provider_unconfigured": return "Источник аэропортового табло ещё не подключён."
        case "airport_not_enabled": return "Табло этого аэропорта пока не подключено."
        case "no_coverage": return "Источник не предоставил табло этого аэропорта."
        case "quota_exhausted", "provider_quota": return "Лимит обновлений источника временно исчерпан."
        case "refresh_in_progress": return "Табло обновляется. Повторите немного позже."
        case "http_404": return "Серверная версия аэропортового табло пока недоступна."
        case "invalid_response": return "Источник вернул неполные или неподдерживаемые данные."
        default: return "Не удалось обновить табло. Проверьте подключение к интернету или повторите позже."
        }
    }
}
