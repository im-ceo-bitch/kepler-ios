import Foundation

/// The catalogue records only explicit server publications. A missing family
/// association is not evidence that a document belongs to a particular pilgrim.
enum IumrahWalletKind: String, Codable, CaseIterable {
    case visa, ticket, boardingPass, hotel, transfer, insurance, passport, receipt, contract, other
    var title: String {
        switch self {
        case .visa: return "Визы"
        case .ticket: return "Авиабилеты"
        case .boardingPass: return "Посадочные талоны"
        case .hotel: return "Ваучеры и проживание"
        case .transfer: return "Трансфер"
        case .insurance: return "Страхование"
        case .passport: return "Паспорта"
        case .receipt: return "Оплата"
        case .contract: return "Договоры и условия"
        case .other: return "Другие документы"
        }
    }
    init(server: String) {
        switch server.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) {
        case "visa": self = .visa
        case "ticket", "flight_ticket", "e_ticket": self = .ticket
        case "boarding_pass": self = .boardingPass
        case "voucher", "hotel_voucher": self = .hotel
        case "transfer", "transfer_voucher": self = .transfer
        case "insurance": self = .insurance
        case "passport": self = .passport
        case "receipt", "invoice", "payment_receipt": self = .receipt
        case "contract", "agreement", "terms": self = .contract
        default: self = .other
        }
    }
}
struct IumrahWalletMember: Codable, Hashable, Identifiable {
    let position: Int
    let name: String
    let passportAttached: Bool
    var id: Int { position }
}
struct IumrahWalletDocument: Codable, Hashable, Identifiable {
    let id: String
    let kind: IumrahWalletKind
    let title: String
    let path: String
    let contentType: String
    let revision: String
    let slots: [String]
    let positions: [Int]
    let reference: String?
    var versionData: Data {
        // Stable, unambiguous framing, including path and document identity.
        (try? JSONEncoder().encode([id, kind.rawValue, path, contentType, revision] + slots.sorted())) ?? Data()
    }
}
struct IumrahWalletCatalogue: Codable, Equatable {
    let documents: [IumrahWalletDocument]
    let members: [IumrahWalletMember]
    let syncedAt: Date
}
enum IumrahWalletPolicy {
    static let maxDocumentBytes = 24 * 1024 * 1024
    static let maxVaultBytes = 160 * 1024 * 1024
    static func isPublished(_ status: String?) -> Bool {
        guard let status else { return true } // legacy checkout exposes published originals
        return ["published", "ready", "issued", "active"].contains(status.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))
    }
    static func positions(slots: [String], requirements: [String: Int]) -> [Int] {
        Array(Set(slots.compactMap { requirements[$0] }.filter { $0 > 0 })).sorted()
    }
    static func unique(_ values: [IumrahWalletDocument]) -> [IumrahWalletDocument] {
        let groups = Dictionary(grouping: values, by: \.id)
        // Conflicting duplicates are not safe to expose or silently merge.
        return groups.values.compactMap { group in
            guard let first = group.first, group.allSatisfy({ $0 == first }) else { return nil }
            return first
        }.sorted { $0.id < $1.id }
    }
    static func visible(_ doc: IumrahWalletDocument, member: Int?) -> Bool {
        guard let member else { return true }
        return doc.positions.contains(member)
    }
    static func order(_ documents: [IumrahWalletDocument], event: String?, upcomingFlight: Bool) -> [IumrahWalletDocument] {
        let priority: [IumrahWalletKind]
        switch event?.lowercased().replacingOccurrences(of: "-", with: "_") {
        case "departure", "outbound_departure", "outbound_flight", "returning", "return_departure", "return_flight", "inbound_flight": priority = [.boardingPass, .ticket, .visa, .passport, .transfer, .hotel]
        case "arrival", "airport_arrival": priority = [.visa, .passport, .transfer, .hotel, .ticket]
        case "checkin", "check_in", "hotel_checkin", "hotel_check_in", "makkah", "makkah_stay", "madinah", "madinah_stay": priority = [.hotel, .passport, .visa, .transfer]
        case "transfer", "intercity_transfer": priority = [.transfer, .hotel, .passport]
        default: priority = upcomingFlight ? [.ticket, .boardingPass, .visa, .passport] : [.visa, .ticket, .boardingPass, .hotel, .transfer]
        }
        return documents.sorted { a, b in
            let x = priority.firstIndex(of: a.kind) ?? priority.count + (IumrahWalletKind.allCases.firstIndex(of: a.kind) ?? 0)
            let y = priority.firstIndex(of: b.kind) ?? priority.count + (IumrahWalletKind.allCases.firstIndex(of: b.kind) ?? 0)
            return x == y ? a.id < b.id : x < y
        }
    }
    static func fileExtension(_ data: Data) -> String? {
        guard !data.isEmpty, data.count <= maxDocumentBytes else { return nil }
        let bytes = Array(data.prefix(12))
        if bytes.starts(with: [37,80,68,70,45]) { return "pdf" }
        if bytes.starts(with: [137,80,78,71,13,10,26,10]) { return "png" }
        if bytes.starts(with: [255,216,255]) { return "jpg" }
        if bytes.count >= 12, Array(bytes[4..<8]) == Array("ftyp".utf8), ["heic", "heix", "mif1", "msf1"].contains(String(bytes: bytes[8..<12], encoding: .ascii) ?? "") { return "heic" }
        return nil
    }
}
