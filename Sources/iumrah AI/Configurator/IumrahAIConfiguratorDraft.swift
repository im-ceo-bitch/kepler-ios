#if IUMRAH_AI_PILOT
import Foundation

/// A closed, read-only projection. Neither an offer nor a booking credential.
/// The host produces it on demand, never when the AI screen loads.
struct IumrahAIConfiguratorSelection: Equatable {
    let version: UInt64
    let origin: String
    let route: AIJourneyRoute
    let adults: Int
    let children: Int
    let infants: Int
    let details: Details

    enum Details: Equatable {
        case preferences(month: String, days: Int, stars: [Int])
        case package(out: Leg, back: Leg, rooms: Int, makkah: Stay, madinah: Stay?, vehicle: TransferVehicleKind, train: Bool)
    }

    struct Leg: Equatable {
        let day: String
        let from: String
        let to: String
        let stops: Int
        let flight: String?

        init(day: String, from: String, to: String, stops: Int, number: String) {
            self.day = day
            self.from = from
            self.to = to
            self.stops = stops
            // Omit supplier annotations, connection lists and free text.
            flight = number.range(of: #"\A(?=[A-Z0-9]*[A-Z])[A-Z0-9]{2} ?[0-9]{1,4}\z"#, options: .regularExpression) == nil ? nil : number
        }
    }

    struct Stay: Equatable {
        let nights: Int
        let stars: Int
    }

    func message(_ copy: IumrahAICopy) -> String? {
        guard origin.utf8.count == 3, origin.utf8.allSatisfy({ (65...90).contains($0) }),
              !["JED", "MED"].contains(origin), (1...9).contains(adults), (0...8).contains(children),
              (0...adults).contains(infants), adults + children + infants <= 9 else { return nil }
        let intro = IumrahNavigationCopy.text(copy.language,
            "Помогите спланировать умру. Что стоит уточнить перед выбором?",
            "Help me plan Umrah. What should I check before choosing?",
            "Umrani rejalashtirishda yordam bering. Tanlashdan avval nimani aniqlash kerak?",
            "Умрани режалаштиришда ёрдам беринг. Танлашдан аввал нимани аниқлаш керак?",
            "ساعدني في التخطيط للعمرة. ما الذي ينبغي التحقق منه قبل الاختيار؟",
            "Umre planıma yardımcı olun. Seçimden önce neyi kontrol etmeliyim?",
            "Bantu saya merencanakan umrah. Apa yang perlu diperiksa sebelum memilih?",
            "Bantu saya merancang umrah. Apa yang perlu saya semak sebelum memilih?")
        var lines = [intro, copy.journeyRoute(route)]
        var party = [copy.adults + " " + String(adults)]
        if children > 0 { party.append(copy.children + " " + String(children)) }
        if infants > 0 { party.append(copy.infants + " " + String(infants)) }
        switch details {
        case let .preferences(month, days, stars):
            guard AIJourneyDays.date(month + "-01") != nil, [3, 7, 10, 14, 20, 25].contains(days),
                  [[1, 2], [3], [4], [5]].contains(stars) else { return nil }
            let duration = IumrahNavigationCopy.text(copy.language, "Дней", "Days", "Kunlar", "Кунлар",
                                                      "الأيام", "Gün", "Hari", "Hari")
            lines.append([copy.outward + " " + origin, month, duration + " " + String(days)].joined(separator: " · "))
            lines.append(copy.tripCategory + " " + stars.map(String.init).joined(separator: "–") + " ★")
        case let .package(out, back, rooms, makkah, madinah, vehicle, train):
            guard AIJourneyDays.nights(out.day, back.day) != nil,
                  out.from == origin, out.to == route.destination, back.to == origin,
                  ["MED", "JED"].contains(back.from),
                  (0...5).contains(out.stops), (0...5).contains(back.stops),
                  (1...adults).contains(rooms),
                  (route == .makkah) == (madinah == nil), !train || route != .makkah else { return nil }
            func flight(_ leg: Leg) -> String {
                let arrow = copy.language == .arabic ? " ← " : " → "
                var values = [leg.day, leg.from + arrow + leg.to]
                if let code = leg.flight { values.append(code) }
                values.append(copy.stops + " " + String(leg.stops))
                return values.joined(separator: " · ")
            }
            lines.append(flight(out))
            lines.append(flight(back))
            party.append(copy.rooms + " " + String(rooms))
            var stays = [(copy.makkahName, makkah)]
            if let madinah { stays.append((copy.madinahName, madinah)) }
            if route == .madinahFirst { stays.reverse() }
            for (city, stay) in stays {
                guard (1...30).contains(stay.nights), (0...5).contains(stay.stars) else { return nil }
                var row = city + " · " + copy.nights + " " + String(stay.nights)
                if stay.stars > 0 { row += " · " + String(stay.stars) + " ★" }
                lines.append(row)
            }
            lines.append(vehicle.modelName + (train ? " · Haramain" : ""))
        }
        lines.append(party.joined(separator: " · "))
        let text = lines.joined(separator: "\n")
        guard !CompanionPrivacy08.blocked(CompanionPrivacy08.normalized(text)) else { return nil }
        return text
    }
}

/// This handoff is deliberately not Codable. Only the reviewed message can
/// enter the ordinary editable composer. The nonce never leaves this device.
struct IumrahAIConfiguratorDraft: Identifiable {
    let schemaVersion = 1
    let id = UUID()
    let version: UInt64
    let scope: String
    let text: String
    private let issued: Date
    static let lifetime: TimeInterval = 600

    init?(selection: IumrahAIConfiguratorSelection, copy: IumrahAICopy, scope: String, now: Date = Date()) {
        guard !scope.isEmpty, let message = selection.message(copy) else { return nil }
        self.scope = scope
        version = selection.version
        text = message
        issued = now
    }

    func isCurrent(scope: String, now: Date = Date()) -> Bool {
        let elapsed = now.timeIntervalSince(issued)
        return self.scope == scope && elapsed >= 0 && elapsed < Self.lifetime
    }
}
#endif
