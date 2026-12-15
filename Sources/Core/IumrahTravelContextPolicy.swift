import Foundation

/// Travel context is presentation only. It never changes the booking lifecycle.
enum IumrahTravelCity: String, Codable, CaseIterable {
    case makkah, madinah
    var title: String { self == .makkah ? "Мекка" : "Медина" }
    init?(location: String) {
        switch location.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "makkah", "mecca", "makka", "мекка", "макка", "مكة", "مكة المكرمة": self = .makkah
        case "madinah", "medina", "madina", "медина", "мадина", "المدينة", "المدينة المنورة": self = .madinah
        default: return nil
        }
    }
}
struct IumrahTravelEvent: Identifiable, Equatable {
    let id: String
    let day: String
    let time: String?
    let kind: String?
    let state: String?
    let location: String
    let order: Int
    var moment: IumrahTripMoment? { kind.flatMap(IumrahTripMoment.init(serverKind:)) }
    var date: Date? { time.flatMap { IumrahTravelContextPolicy.date(day, $0) } }
    var terminal: Bool { ["completed", "cancelled", "canceled", "delayed", "rescheduled"].contains(state ?? "") }
}
struct IumrahTravelFlightFact: Equatable {
    let outbound: Bool
    let scheduledDeparture: Date
    let scheduledArrival: Date?
    let expectedArrival: Date?
    let status: String?
    let fresh: Bool
    let destination: String
}
struct IumrahTravelContext: Equatable {
    let stage: IumrahTripMoment?
    let city: IumrahTravelCity?
    let evidence: String
    let requiresConfirmation: Bool
}
struct IumrahTravelPersonalEvent: Codable, Identifiable, Equatable {
    var id = UUID()
    let day: String
    let title: String
    let time: String?
}
enum IumrahTravelContextPolicy {
    static let zone = TimeZone(identifier: "Asia/Riyadh") ?? TimeZone(secondsFromGMT: 10800)!
    static func date(_ day: String, _ time: String) -> Date? {
        guard day.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil,
              time.range(of: #"^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$"#, options: .regularExpression) != nil else { return nil }
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = zone; f.dateFormat = "yyyy-MM-dd HH:mm"; f.isLenient = false
        let text = day + " " + String(time.prefix(5))
        guard let value = f.date(from: text), f.string(from: value) == text else { return nil }; return value
    }
    static func day(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.timeZone = zone; f.dateFormat = "yyyy-MM-dd"; return f.string(from: date)
    }
    static func days(start: String, end: String, events: [IumrahTravelEvent]) -> [String] {
        var result = Set(events.map(\.day).filter { date($0, "00:00") != nil })
        if let a = date(start,"00:00"), let b = date(end,"00:00"), a <= b, b.timeIntervalSince(a) <= 90 * 86400 {
            var d = a; while d <= b { result.insert(day(d)); d = d.addingTimeInterval(86400) }
        }
        return Array(result.sorted().prefix(120))
    }
    static func ordered(_ events: [IumrahTravelEvent]) -> [IumrahTravelEvent] {
        events.sorted { ($0.day, $0.time ?? "99:99", $0.order, $0.id) < ($1.day, $1.time ?? "99:99", $1.order, $1.id) }
    }
    static func next(_ events: [IumrahTravelEvent], now: Date) -> IumrahTravelEvent? {
        let sorted = ordered(events)
        return sorted.first { $0.state == "in_progress" } ?? sorted.first { !$0.terminal && ($0.date.map { $0 >= now } ?? false) }
    }
    static func resolve(events: [IumrahTravelEvent], flights: [IumrahTravelFlightFact], manualStage: IumrahTripMoment?, manualCity: IumrahTravelCity?, current: Bool, now: Date) -> IumrahTravelContext {
        // Only fresh, nearby operational facts can override the itinerary. Never infer arrival from time alone.
        let relevant = flights.filter { $0.fresh && abs($0.scheduledDeparture.timeIntervalSince(now)) <= 48*3600 }
        let blocking = relevant.filter { ["CheckIn","Boarding","GateClosed","Departed","EnRoute","Approaching","Delayed","Canceled","Cancelled","CanceledUncertain","Diverted"].contains($0.status ?? "") }.sorted { abs($0.scheduledDeparture.timeIntervalSince(now)) < abs($1.scheduledDeparture.timeIntervalSince(now)) }
        if let f = blocking.first { return .init(stage: f.outbound ? .departure : .returning, city: nil, evidence: "Оперативные сведения рейса", requiresConfirmation: false) }
        let active = current ? ordered(events).filter { $0.state == "in_progress" && $0.moment != nil } : []
        if active.count == 1, let e = active.first, let stage = e.moment {
            let inferred: IumrahTravelCity? = stage == .makkah || stage == .umrah ? .makkah : stage == .madinah ? .madinah : stage == .checkIn ? IumrahTravelCity(location: e.location) : nil
            return .init(stage: stage, city: (manualStage == stage || manualStage == nil ? manualCity : nil) ?? inferred, evidence: "Активное событие программы", requiresConfirmation: false)
        }
        if let stage = manualStage, !([.departure, .returning].contains(stage) && relevant.contains(where: { $0.outbound && $0.status == "Arrived" && ($0.expectedArrival ?? $0.scheduledArrival).map { (0...4*3600).contains(now.timeIntervalSince($0)) } == true })) { return .init(stage: stage, city: manualCity ?? (stage == .makkah || stage == .umrah ? .makkah : stage == .madinah ? .madinah : nil), evidence: "Подтверждено вами", requiresConfirmation: false) }
        if let f = relevant.first(where: { $0.outbound && $0.status == "Arrived" && ($0.expectedArrival ?? $0.scheduledArrival).map { (0...4*3600).contains(now.timeIntervalSince($0)) } == true }) {
            return .init(stage: .arrival, city: nil, evidence: "Прибытие рейса · \(f.destination)", requiresConfirmation: true)
        }
        return .init(stage: nil, city: manualCity, evidence: current ? "Текущий этап требует уточнения" : "Последняя сохранённая программа", requiresConfirmation: true)
    }
    static func conflicts(events: [IumrahTravelEvent], flights: [IumrahTravelFlightFact]) -> Set<String> {
        var result = Set<String>()
        // A connection is not the final arrival at which ground services begin.
        let finalArrival = flights.filter { $0.outbound }.compactMap(\.scheduledArrival).max()
        for f in flights where f.fresh && f.outbound && f.scheduledArrival == finalArrival && ["JED","MED","TIF"].contains(f.destination.uppercased()) {
            guard let planned = f.scheduledArrival else { continue }
            let cancelled = ["Canceled","Cancelled","CanceledUncertain","Diverted"].contains(f.status ?? "")
            let revised = f.expectedArrival
            guard cancelled || revised.map({ $0 > planned }) == true else { continue }
            for e in events where !e.terminal {
                guard let d = e.date, d >= planned.addingTimeInterval(-3600), d <= planned.addingTimeInterval(24*3600),
                      let k = e.kind?.lowercased(), ["transfer","airport_transfer","airport_pickup","pickup","hotel_checkin","hotel_check_in","checkin","check_in","intercity_transfer","hoteltransfer","hotel_transfer","hotelcheckin","intercitytransfer","airporttransfer"].contains(k), cancelled || revised.map({ d < $0 }) == true else { continue }
                result.insert(e.id)
            }
        }
        return result
    }
}
extension IumrahTripMoment {
    var travelTitle: String {
        switch self { case .departure: return "Ваше путешествие начинается."; case .arrival: return "Добро пожаловать."; case .checkIn: return "Ваше проживание."; case .umrah: return "Ближе к поклонению."; case .makkah: return "Ваш день в Мекке."; case .transfer: return "Следующий этап путешествия."; case .madinah: return "Ваш день в Медине."; case .returning: return "На пути домой." }
    }
    var travelLabel: String {
        switch self { case .departure: return "Отправление"; case .arrival: return "Прибытие"; case .checkIn: return "Заселение"; case .umrah: return "Совершение умры"; case .makkah: return "Пребывание в Мекке"; case .transfer: return "Переезд"; case .madinah: return "Пребывание в Медине"; case .returning: return "Возвращение" }
    }
    var travelQuickActions: [IumrahPageAction] {
        switch self {
        case .departure, .returning: return [.flights,.airport,.documents,.team]
        case .arrival: return [.team,.airport,.documents,.esim]
        case .checkIn: return [.hotels,.documents,.team,.schedule]
        case .umrah: return [.guide,.prayer,.schedule,.team]
        case .makkah, .madinah: return [.prayer,.weather,.schedule,.guide]
        case .transfer: return [.team,.hotels,.documents,.schedule]
        }
    }
    var travelSymbol: String {
        switch self { case .departure: return "airplane.departure"; case .arrival: return "airplane.arrival"; case .checkIn: return "bed.double"; case .umrah: return "book"; case .makkah: return "sun.max"; case .transfer: return "car"; case .madinah: return "moon.stars"; case .returning: return "airplane" }
    }
}

struct IumrahTravelSelection: Equatable {
    let stage: IumrahTripMoment?
    let city: IumrahTravelCity?
    let updatedAt: Date
    func valid(at now: Date) -> Bool { (0...12*3600).contains(now.timeIntervalSince(updatedAt)) }
}
