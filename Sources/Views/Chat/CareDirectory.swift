import Foundation

/// IDs are distinct from the horizontal toolbar's integer scroll targets.
enum CareTarget: String, Hashable {
    case phone, chat, telegram, consultant, guide, driver, agency, emergency, help

    static func anchors(hasChat: Bool, hasTrip: Bool, hasPhone: Bool, hasTelegram: Bool) -> [Self] {
        var items: [Self] = []
        if hasPhone { items.append(.phone) }
        if hasChat { items.append(.chat) }
        items.append(.emergency)
        if hasTrip { items += [.guide, .driver, .agency] }
        if hasTelegram { items.append(.telegram) }
        items += [.consultant, .help]
        return items
    }

    var symbol: String {
        switch self {
        case .phone: return "phone"
        case .chat: return "message"
        case .telegram: return "paperplane"
        case .consultant: return "person.crop.circle"
        case .guide: return "person.text.rectangle"
        case .driver: return "car"
        case .agency: return "building.2"
        case .emergency: return "sos"
        case .help: return "questionmark.circle"
        }
    }
}

/// Saudi Arabia only. Keep the numbers on device. Never route these short
/// codes through the formatter for regular personal telephone numbers.
/// https://my.gov.sa/en/emergency-contact
/// https://apd.gov.sa/web/content/84583#page=29
enum SaudiCareService: String, CaseIterable, Identifiable {
    case unified = "911"
    case ambulance = "997"
    case police = "999"
    case civilDefense = "998"
    case traffic = "993"

    var id: String { rawValue }
    var callURL: URL? { URL(string: "tel:" + rawValue) }
    var symbol: String {
        switch self {
        case .unified: return "sos"
        case .ambulance: return "cross.case"
        case .police: return "shield"
        case .civilDefense: return "flame"
        case .traffic: return "car.2"
        }
    }
}

/// These values are ephemeral. Credentials and traveler profile fields never
/// participate in the contact presentation.
struct CareTeamContact {
    let name: String?
    let phone: URL?
    let telegram: URL?
    let whatsApp: URL?

    var canContact: Bool { phone != nil || telegram != nil || whatsApp != nil }

    @MainActor
    init(phase: IumrahJourneyPhase?, name: String?, phone: String?, alternate: String? = nil,
         telegram: String?, whatsApp: String?) {
        guard phase == .preparation || phase == .ready || phase == .travel else {
            self.name = nil
            self.phone = nil
            self.telegram = nil
            self.whatsApp = nil
            return
        }
        self.phone = IumrahCareContacts.telephone(phone ?? "") ?? IumrahCareContacts.telephone(alternate ?? "")
        self.telegram = IumrahCareContacts.telegramLink(telegram ?? "")
        self.whatsApp = IumrahCareContacts.whatsAppLink(whatsApp ?? "")
        // The backend may return the public lead guide when no one is assigned.
        // A redacted entry is not proof of a personal assignment.
        let clean = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.name = (self.phone != nil || self.telegram != nil || self.whatsApp != nil) && !clean.isEmpty ? clean : nil
    }
}
