import Foundation

struct IumrahFlightOperationalDetail: Decodable {
    struct Position: Decodable {
        let latitude: Double
        let longitude: Double
        let reportedAt: String?
        let altitudeFeet: Double?
        let speedKmh: Double?
    }
    let departureScheduledUTC: String?
    let arrivalScheduledUTC: String?
    let departureEstimatedUTC: String?
    let status: String?
    let updatedAt: String?
    let departureTerminal: String?
    let departureGate: String?
    let arrivalTerminal: String?
    let arrivalGate: String?
    let baggageBelt: String?
    let checkInDesk: String?
    let departureScheduled: String?
    let arrivalScheduled: String?
    let departureRevised: String?
    let arrivalRevised: String?
    let departureActual: String?
    let arrivalActual: String?
    let departureActualUTC: String?
    let arrivalActualUTC: String?
    let arrivalEstimatedUTC: String?
    let aircraft: String?
    let registration: String?
    let position: Position?
    var track: [IumrahFlightTrackPoint]? = nil
}

/// The transport reports why enrichment is unavailable without exposing credentials.
struct IumrahFlightDetailResult {
    let detail: IumrahFlightOperationalDetail?
    let reason: String?
    var source: String? = nil
    var observedAt: String? = nil
    var stale: Bool = false
    var history: [IumrahFlightChange] = []
}

struct IumrahFlightChange: Decodable, Hashable {
    let field: String
    let previous: String
    let current: String
    let observedAt: String
    var title: String { IumrahFlightIntelligencePolicy.fieldTitle(field) }
}

enum IumrahFlightIntelligencePolicy {
    static func date(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let text = raw.replacingOccurrences(of: " ", with: "T")
        guard text.range(of: #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,9})?)?(Z|[+-]\d{2}:\d{2})$"#, options: .regularExpression) != nil else { return nil }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: text) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: text) { return d }
        let other = DateFormatter(); other.locale = Locale(identifier: "en_US_POSIX"); other.timeZone = TimeZone(secondsFromGMT: 0); other.isLenient = false
        for format in ["yyyy-MM-dd'T'HH:mmXXXXX", "yyyy-MM-dd'T'HH:mm'Z'"] { other.dateFormat = format; if let d = other.date(from: text) { return d } }
        return nil
    }
    static func status(_ raw: String?) -> String {
        switch raw {
        case "Expected": return "По расписанию"
        case "CheckIn": return "Регистрация"
        case "Boarding": return "Посадка"
        case "GateClosed": return "Посадка завершена"
        case "Departed": return "Вылетел"
        case "EnRoute": return "В полёте"
        case "Approaching": return "На подлёте"
        case "Arrived": return "Прибыл"
        case "Delayed": return "Задержан"
        case "Canceled", "Cancelled": return "Отменён"
        case "CanceledUncertain": return "Возможна отмена"
        case "Diverted": return "Маршрут изменён"
        default: return "Статус не подтверждён"
        }
    }
    static func disrupted(_ raw: String?) -> Bool { ["Delayed", "Canceled", "Cancelled", "CanceledUncertain", "Diverted"].contains(raw ?? "") }
    static func hasScheduleImpact(_ detail: IumrahFlightOperationalDetail) -> Bool {
        if disrupted(detail.status) { return true }
        for (scheduled, revised) in [(detail.departureScheduledUTC ?? detail.departureScheduled, detail.departureEstimatedUTC ?? detail.departureRevised), (detail.arrivalScheduledUTC ?? detail.arrivalScheduled, detail.arrivalEstimatedUTC ?? detail.arrivalRevised)] {
            if let a = date(scheduled), let b = date(revised), abs(b.timeIntervalSince(a)) >= 15 * 60 { return true }
        }
        return false
    }
    static func recentOperationalChange(_ result: IumrahFlightDetailResult, now: Date = .now) -> Bool {
        guard isFresh(result, now: now) else { return false }
        return result.history.contains { event in
            guard ["departureGate", "departureTerminal", "arrivalTerminal", "baggageBelt", "checkInDesk"].contains(event.field), let observed = date(event.observedAt) else { return false }
            return (0...3600).contains(now.timeIntervalSince(observed))
        }
    }
    static func terminal(_ raw: String?) -> Bool { ["Arrived", "Canceled", "Cancelled"].contains(raw ?? "") }
    static func fieldTitle(_ field: String) -> String {
        switch field {
        case "status": return "Статус рейса"
        case "departureScheduled": return "Плановое отправление"
        case "arrivalScheduled": return "Плановое прибытие"
        case "departureRevised": return "Ожидаемое отправление"
        case "arrivalRevised": return "Ожидаемое прибытие"
        case "departureActual": return "Фактический вылет (ВПП)"
        case "arrivalActual": return "Фактическое прибытие (ВПП)"
        case "departureTerminal": return "Терминал вылета"
        case "arrivalTerminal": return "Терминал прибытия"
        case "departureGate": return "Выход на посадку"
        case "arrivalGate": return "Выход прибытия"
        case "baggageBelt": return "Багажная лента"
        case "checkInDesk": return "Стойки регистрации"
        case "aircraft": return "Тип самолёта"
        case "registration": return "Бортовой номер"
        default: return "Авиационные данные"
        }
    }
    static func isFresh(_ result: IumrahFlightDetailResult, now: Date = .now) -> Bool {
        guard result.detail != nil, !result.stale, result.reason == nil, let observed = date(result.observedAt) else { return false }
        let age = now.timeIntervalSince(observed)
        guard (-60...1800).contains(age) else { return false }
        // A fresh HTTP response does not guarantee that the provider's source was updated.
        guard let update = date(result.detail?.updatedAt) else { return false }
        return (-60...1800).contains(now.timeIntervalSince(update))
    }
    static func reason(_ raw: String?) -> String {
        switch raw {
        case "provider_unconfigured": return "Источник оперативных данных не подключён"
        case "quota_exhausted", "provider_quota": return "Лимит обновлений источника исчерпан"
        case "no_match": return "Источник не подтвердил этот рейс"
        case "outside_monitoring_window": return "Рейс вне периода оперативного мониторинга"
        case "refresh_in_progress": return "Источник обновляет сведения"
        case "invalid_request": return "Недостаточно данных для идентификации рейса"
        default: return "Оперативные сведения не подтверждены"
        }
    }
    static func canPoll(departure: Date, arrival: Date?, now: Date) -> Bool {
        let end = arrival ?? departure.addingTimeInterval(12 * 3600)
        return departure.timeIntervalSince(now) <= 72 * 3600 && end.timeIntervalSince(now) >= -12 * 3600
    }
    static func countdown(_ departure: Date?, now: Date) -> String? {
        guard let departure, departure > now else { return nil }
        let minutes = Int(departure.timeIntervalSince(now) / 60)
        return "\(minutes / 1440) дн. · \((minutes / 60) % 24) ч · \(minutes % 60) мин"
    }
}

struct IumrahFlightTrackPoint: Codable, Hashable {
    let latitude: Double
    let longitude: Double
    let reportedAt: String
    var date: Date? { IumrahFlightIntelligencePolicy.date(reportedAt) }
    var valid: Bool { latitude.isFinite && longitude.isFinite && abs(latitude) <= 90 && abs(longitude) <= 180 && date != nil }
}

