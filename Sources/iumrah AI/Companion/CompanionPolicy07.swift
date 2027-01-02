#if IUMRAH_AI_PILOT
import Foundation

/// Keep private input editable in the originating field. Do not forward it
/// to a model or persist it as an unsent draft. See the gateway parity corpus.
enum CompanionPrivacy08 {
    static func normalized(_ input: String) -> String {
        let scalars = input.precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars.filter {
            !$0.properties.isBidiControl && ![0x00ad,0x200b,0x200c,0x200d,0x2060,0xfeff].contains($0.value)
        }
        return String(String.UnicodeScalarView(scalars))
            .replacingOccurrences(of: #"[\t\r\n\p{Zs}]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"[\u2010-\u2015\u2212]"#, with: "-", options: .regularExpression)
    }
    static func blocked(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        // The console prints codes in three groups. For compact letter-only
        // codes require a label, otherwise ordinary 12-letter words collide.
        // This complements the server gate and cannot identify every secret.
        if text.range(of: #"(?i)(?:^|[^a-z0-9])(?:[a-hj-np-z2-9]{4}(?:-[a-hj-np-z2-9]{4}){2}|(?=[a-hj-np-z2-9 ]{0,13}[2-9])[a-hj-np-z2-9]{4}(?: ?[a-hj-np-z2-9]{4}){2}|[a-z0-9_-]{43})(?![a-z0-9])"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"(?i)(?:код привязки|код подключения|pairing code|device code)[\s:=]{1,8}[a-hj-np-z2-9]{4}(?:[ -]?[a-hj-np-z2-9]{4}){2}(?![a-z0-9])"#, options: .regularExpression) != nil { return true }
        if text.contains("@"), text.range(of: #"[^\s@]{1,128}@[^\s@.]+\.[^\s@.]+"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"(?i)(?:\+\s*\p{Nd}(?:[ ().-]{0,3}\p{Nd}){7,14}|(?:^|[^\p{Nd}])\p{Nd}{10,12}(?!\p{Nd})|(?:телефон|phone|mobile|whatsapp|هاتف|telefon)[\s:=+()-]{0,8}\p{Nd}(?:[ ().-]{0,3}\p{Nd}){6,14})"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"(?i)(?:\bIUM-[0-9]{4}-[A-Z2-9]{7}\b|\b[A-Z]{1,2}[ -]?\p{Nd}{7,9}(?!\p{Nd})|\bbearer\s+[\w.-]{15,}|\bsk-[\w-]{18,}|(?:паспорт|passport|pasport|جواز|pasaport|paspor).{0,18}\p{Nd}{5,})"#, options: .regularExpression) != nil { return true }
        if text.range(of: #"(?i)(?:\b(?:cvv2?|cvc2?|otp)|код из смс|смс код|код подтверждения|verification code|one.time code|رمز التحقق|tasdiqlash kodi|тасдиқлаш коди|doğrulama kodu|kode verifikasi|kod pengesahan)\s*[:=\-]?\s*\p{Nd}(?:[ -]?\p{Nd}){2,7}(?!\p{Nd})"#, options: .regularExpression) != nil { return true }
        let noDates = text.replacingOccurrences(of: #"\b20[0-9]{2}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12][0-9]|3[01])\b"#, with: ".", options: .regularExpression)
        return noDates.range(of: #"\p{Nd}(?:[ .-]{0,3}\p{Nd}){12,18}"#, options: .regularExpression) != nil
    }
}

/// These intents open private, device-owned UI. They carry neither raw text
/// nor a booking identifier. A match never grants access to a trip.
enum CompanionIntent07: String, Identifiable, Hashable {
    case overview, today, tomorrow, documents, care, preferences, knowledge, privateInput, visa, rituals
    var id: String { rawValue }

    static func detect(_ input: String) -> Self? {
        guard !input.isEmpty, input.utf8.count <= 6000 else { return nil }
        let text = CompanionPrivacy08.normalized(input)
        if CompanionPrivacy08.blocked(text) { return .privateInput }
        let composed = text.unicodeScalars.filter {
            !((0x064B...0x065F).contains($0.value) || $0.value == 0x0307 || $0.value == 0x0640)
        }
        let words = String(String.UnicodeScalarView(composed)).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
        guard !words.isEmpty else { return nil }
        func has(_ candidates: [String]) -> Bool { candidates.contains { words.contains($0) } }
        if has(["у моей мамы", "у моего отца", "у моего мужа", "у моей сестры", "у моей жены", "my wife s", "my husband s", "my father s", "my mother s", "my parents", "my friend s", "their itinerary", "their schedule", "у моего друга", "моего друга", "у моего брата", "у моих родителей", "у подруги"]) { return nil }
        if has(["перебронируй", "измени", "отмени", "отменить", "перенести", "добавь", "хочу заказать", "сколько стоит", "cancel my", "reschedule", "add a transfer", "cost of", "change the", "подбери", "сравни", "найди", "забронируй", "найти отель", "поменяй", "перенеси", "find a", "find me", "book a", "book my", "compare ", "change my", "topib ber", "топиб бер", "ابحث", "احجز", "otel bul", "cari hotel"]) { return nil }
        if ["оператор", "сотрудник поддержки", "помощь оператора", "позвать оператора", "agent", "live agent", "customer service", "оператор керак", "operator kerak", "موظف الدعم"].contains(words) || words == "поддержка" || words == "support" || has(["свяжи", "в поддержку", "с поддержкой", "служба поддержки", "позови оператора", "оператором", "с оператором", "human agent", "contact support", "talk to support", "iumrah care", "yordam xizmati", "operator bilan", "ёрдам хизмати", "оператор билан", "الدعم", "خدمة العملاء", "destekle", "müşteri hizmet", "hubungi bantuan", "hubungi dukungan", "hubungi sokongan"]) { return .care }
        if ["документы", "билеты", "documents", "tickets", "hujjatlar", "ҳужжатлар", "وثائق", "belgeler", "dokumen"].contains(words) || has(["мои документы", "мои билеты", "где документы", "открой документы", "документы по", "где билет", "мой билет", "my documents", "my tickets", "my ticket", "open documents", "hujjatlarim", "chiptam", "ҳужжатларим", "чиптам", "وثائقي", "تذكرتي", "مستنداتي", "belgelerim", "biletim", "dokumen saya", "tiket saya"]) { return .documents }
        let tokens = Set(words.split(separator: " ").map(String.init))
        let next = !tokens.isDisjoint(with: ["завтра", "tomorrow", "ertaga", "эртага", "غدا", "غد", "yarın", "besok", "esok"])
        let today = !tokens.isDisjoint(with: ["сегодня", "today", "bugun", "бугун", "اليوم", "bugün"]) || (" " + words + " ").contains(" hari ini ")
        let calendar = has(["расписание", "какой план", "что запланировано", "schedule", "itinerary", "jadval", "жадвал", "جدول", "program", "jadual", "jadwal"])
        let own = has(["моя поездка", "моей поездк", "мою поездку", "мой трансфер", "мой рейс", "мои планы", "мне ехать", "у меня", "у нас", "my booking", "my reservation", "my trip", "my transfer", "my flight", "my itinerary", "رحلتي"])
        if own && (next || today) && (calendar || has(["трансфер", "рейс", "мне ехать", "планы", "my transfer", "my flight", "pick up", "pickup", "رحلتي"])) {
            return next ? .tomorrow : .today
        }
        if has(["статус моей брони", "какой у меня статус", "статус бро", "моя бронь", "моей брони", "моя поездка", "my booking", "my reservation", "booking status", "bronim", "брон ҳолати", "броним", "حالة الحجز", "حجزي", "rezervasyonum", "pemesanan saya", "tempahan saya"]) { return .overview }
        // A new search such as “book a hotel tomorrow” must still reach the planner.
        if let topic = Knowledge07Topic.reference(in: input) {
            if topic == .visa { return .visa }
            if topic == .rituals { return .rituals }
            return .knowledge
        }
        let personal = has(["у меня", "у нас", "по поездке", "по моей поездке", "моему туру", "что по плану", "дальше по", "мой трансфер", "мой рейс", "моё расписание", "мое расписание", "моей поездк", "my schedule", "my itinerary", "my trip", "my transfer", "my flight", "what s next", "my agenda", "do i have", "safarim", "jadvalim", "rejam", "сафарим", "жадвалим", "режам", "جدولي", "رحلتي", "لدي", "programım", "seyahatim", "jadwal saya", "agenda saya", "perjalanan saya", "jadual saya"])
        let direct = ["что завтра по поездке","что запланировано на завтра","что запланировано на сегодня","что завтра","что сегодня","что дальше","что у меня дальше","what s on today","what s on tomorrow","what happens tomorrow","what happens today","what s tomorrow","what s today","ما التالي","ertaga nima","эртага нима","ماذا غدا","yarın ne var","besok ada apa","esok ada apa"].contains(words)
        guard direct || (calendar && (next || today)) ||
            (personal && (next || today || calendar || has(["трансфер", "рейс", "дальше", "плану", "my transfer", "my flight", "what s next", "my trip"]))) else { return nil }
        return next ? .tomorrow : .today
    }
}

enum CompanionPolicy07 {
    static let zone = TimeZone(identifier: "Asia/Riyadh") ?? TimeZone(secondsFromGMT: 10800)!
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }
    static func day(_ now: Date, next: Bool = false) -> String {
        let c = calendar
        let date = c.date(byAdding: .day, value: next ? 1 : 0, to: now) ?? now
        let d = c.dateComponents([.year,.month,.day], from: date)
        return String(format: "%04d-%02d-%02d", d.year ?? 0, d.month ?? 0, d.day ?? 0)
    }
    static func clock(_ now: Date) -> String {
        let c = calendar.dateComponents([.hour,.minute], from: now)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    enum Reason: Hashable {
        case verification, payment, preparation, ready, event(TripFeed07Event), returnDay
        var scheduleBased: Bool {
            switch self {
            case .event, .returnDay: return true
            default: return false
            }
        }
        var stamp: String {
            switch self {
            case .verification: return "verification"
            case .payment: return "payment"
            case .preparation: return "preparation"
            case .ready: return "ready"
            case .returnDay: return "return"
            case let .event(e): return [e.id, e.dateLocal, e.timeLocal ?? "", e.executionState ?? "", e.location, e.title].joined(separator: "\n")
            }
        }
    }

    static func events(_ data: TripFeed07Snapshot, day: String) -> [TripFeed07Event] {
        data.events.filter { $0.dateLocal == day && $0.dateLocal >= data.startDate && $0.dateLocal <= data.endDate }
    }

    static func suggestion(_ data: TripFeed07Snapshot, now: Date) -> Reason? {
        guard data.isFresh, now < data.validUntil, day(now) <= data.endDate else { return nil }
        switch data.phase {
        case .verification: return .verification
        case .payment: return .payment
        case .preparation: return .preparation
        case .ready: return .ready
        case .travel:
            let today = day(now), tomorrow = day(now, next: true)
            guard data.itineraryFresh, data.startDate <= tomorrow else { return nil }
            for date in [today, tomorrow] {
                for e in events(data, day: date) {
                    guard let time = e.timeLocal, date > today || time >= clock(now),
                          e.executionState == "planned" || e.executionState == "confirmed" else { continue }
                    return .event(e)
                }
            }
            if today == data.endDate { return .returnDay }
            return nil
        case .discovery, .completed: return nil
        }
    }
}

/// Only fixed choices and bounded digests. No transcript, booking number,
/// name, trip dates, document attributes or audio are persisted by this feature.
struct CompanionPreferences07: Codable, Equatable {
    var enabled = false
    var origin = ""
    var direct = false
    var minimumStars = 0
    var snoozed = ""
    var until: Date?
    // Optional for compatibility with existing pilot credentials.
    private var hiddenReasons: [String]?
    private var pausedAt: Date?
    private var pausedScope: String?
    private var pausedSchedule: Bool?
    private var blockStatus: Bool?
    private var blockSchedule: Bool?
    var showStatus: Bool {
        get { blockStatus != true }
        set { blockStatus = newValue ? nil : true }
    }
    var showSchedule: Bool {
        get { blockSchedule != true }
        set { blockSchedule = newValue ? nil : true }
    }
    var hasDismissals: Bool { hiddenReasons?.isEmpty == false }
    // Preserve the original one-hour snooze when reading old credentials.
    mutating func mute(_ key: String, now: Date) {
        snoozed = key
        pausedAt = nil
        pausedScope = nil
        pausedSchedule = nil
        until = now.addingTimeInterval(3600)
    }
    mutating func postpone(_ key: String, scope: String, schedule: Bool, now: Date) {
        guard !key.isEmpty, !scope.isEmpty else { return }
        snoozed = key
        pausedScope = scope
        pausedSchedule = schedule
        pausedAt = now
        until = now.addingTimeInterval(1800)
    }
    func reviewDeadline(for namespace: String) -> Date? {
        guard enabled, !snoozed.isEmpty, namespace == pausedScope, let pausedSchedule,
              pausedSchedule ? showSchedule : showStatus else { return nil }
        return until
    }
    mutating func hide(_ key: String) {
        guard !key.isEmpty else { return }
        if snoozed == key { resume(key) }
        var next = (hiddenReasons ?? []).filter { $0 != key }
        next.append(key)
        hiddenReasons = Array(next.suffix(32))
    }
    func hidden(_ key: String, now: Date) -> Bool {
        if hiddenReasons?.contains(key) == true { return true }
        guard !key.isEmpty, key == snoozed, let until else { return false }
        if let pausedAt { return pausedAt <= now && now < until && until.timeIntervalSince(pausedAt) <= 1800 }
        return (0...3600).contains(until.timeIntervalSince(now)) && until > now
    }
    mutating func resume(_ key: String? = nil) {
        if key == nil || key == snoozed {
            snoozed = ""; until = nil; pausedAt = nil; pausedScope = nil; pausedSchedule = nil
        }
        if let key { hiddenReasons?.removeAll { $0 == key } }
        if key == nil || hiddenReasons?.isEmpty == true { hiddenReasons = nil }
    }
    func editor(_ fields: AIJourneyFields?) -> AIJourneyEditor {
        var value = AIJourneyEditor(fields)
        if fields == nil {
            if AIJourneyQuery.origins.contains(origin) { value.origin = origin }
            value.direct = direct
            if (3...5).contains(minimumStars) { value.minStars = minimumStars }
        }
        return value
    }
}
#endif
