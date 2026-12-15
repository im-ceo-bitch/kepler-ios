import Foundation

enum IumrahNotificationCategory: String, CaseIterable, Codable, Identifiable {
    case booking, documents, flights, airport, journey, prayer, weather, support, offers, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .booking: return "Бронирование и оплата"
        case .documents: return "Документы"
        case .flights: return "Рейсы"
        case .airport: return "Аэропорт и багаж"
        case .journey: return "Маршрут и проживание"
        case .prayer: return "Молитвы"
        case .weather: return "Погода"
        case .support: return "Поддержка"
        case .offers: return "Предложения"
        case .other: return "Другие"
        }
    }
    var symbol: String {
        switch self {
        case .booking: return "creditcard"
        case .documents: return "doc.text"
        case .flights: return "airplane"
        case .airport: return "suitcase"
        case .journey: return "calendar"
        case .prayer: return "moon"
        case .weather: return "cloud.sun"
        case .support: return "message"
        case .offers: return "gift"
        case .other: return "bell"
        }
    }
}

enum IumrahNotificationPolicy {
    static let soundFilename = "iumrah-notification.wav"
    static func date(_ raw: String) -> Date? {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: raw) { return d }
        f.formatOptions = [.withInternetDateTime]; return f.date(from: raw)
    }
    static func category(explicit: String?, destination: String, scope: String) -> IumrahNotificationCategory {
        if let explicit, let category = IumrahNotificationCategory(rawValue: explicit) { return category }
        switch destination {
        case "booking", "bookings": return .booking
        case "documents": return .documents
        case "flights": return .flights
        case "airport": return .airport
        case "route": return .journey
        case "care", "chat": return .support
        case "prayer": return .prayer
        case "weather": return .weather
        default: return scope == "marketing" ? .offers : .other
        }
    }
    static func visible(expires: String, booking: String?, allowed: Set<String>, now: Date, legacyCreatedAt: String? = nil) -> Bool {
        // A legacy no-expiration record is bounded to thirty days. Malformed
        // nonempty expiration values and all invalid new events fail closed.
        let deadline = expires.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? legacyCreatedAt.flatMap(date)?.addingTimeInterval(30*86400) : date(expires)
        guard let deadline, deadline > now else { return false }
        return booking.map { allowed.contains($0) } ?? true
    }
    static func quiet(hour: Int, start: Int, end: Int) -> Bool {
        guard (0..<24).contains(hour), (0..<24).contains(start), (0..<24).contains(end), start != end else { return false }
        return start < end ? (start..<end).contains(hour) : hour >= start || hour < end
    }
    static func status(_ raw: String) -> (category: IumrahNotificationCategory, title: String)? {
        switch raw.uppercased().trimmingCharacters(in: .whitespacesAndNewlines) {
        case "PAYMENT_PENDING": return (.booking,"Наличие подтверждено")
        case "PAID", "BOOKING_CONFIRMED": return (.booking,"Оплата подтверждена")
        case "DOCUMENTS_READY", "READY_TO_TRAVEL": return (.documents,"Документы готовы")
        case "IN_TRIP": return (.journey,"Путешествие началось")
        case "COMPLETED": return (.journey,"Путешествие завершено")
        case "CANCELED", "CANCELLED": return (.booking,"Бронирование отменено")
        default: return nil
        }
    }
    static func flightField(_ field: String) -> (IumrahNotificationCategory, String)? {
        switch field {
        case "status": return (.flights,"Изменён статус рейса")
        case "departureRevised", "departureScheduled": return (.flights,"Изменено время отправления")
        case "arrivalRevised", "arrivalScheduled": return (.flights,"Изменено время прибытия")
        case "departureGate": return (.airport,"Изменён выход на посадку")
        case "departureTerminal", "arrivalTerminal": return (.airport,"Изменён терминал")
        case "checkInDesk": return (.airport,"Изменены стойки регистрации")
        case "baggageBelt": return (.airport,"Изменена багажная лента")
        default: return nil
        }
    }
    static func itineraryTitle(_ kind: String) -> String? {
        switch kind.lowercased() {
        case "hotel_checkin", "hotel_check_in", "hotelcheckin": return "Предстоящее заселение"
        case "hotel_checkout", "hotel_check_out", "hotelcheckout": return "Предстоящее выселение"
        case "intercity_transfer", "intercitytransfer": return "Предстоящий переезд"
        default: return nil
        }
    }
    static func saudiDate(day: String, time: String) -> Date? {
        guard day.range(of: #"^\d{4}-\d{2}-\d{2}$"#,options:.regularExpression) != nil,
              time.range(of: #"^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$"#,options:.regularExpression) != nil else { return nil }
        return date(day + "T" + String(time.prefix(5)) + ":00+03:00")
    }
    static func urgent(field: String, current: String, untilDeparture: TimeInterval) -> Bool {
        if field == "status" && ["Canceled", "Cancelled", "Diverted"].contains(current) { return true }
        return (-1800...7200).contains(untilDeparture) && (["departureGate", "departureTerminal", "departureRevised", "departureScheduled"].contains(field) || (field == "status" && current == "Delayed"))
    }
}
