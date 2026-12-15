import Foundation

/// Presentation contexts only. Discovery is not a booking status.
enum IumrahJourneyPhase: String, CaseIterable, Hashable {
    case discovery, verification, payment, preparation, ready, travel, completed

    static var bookingPhases: [Self] { allCases.filter { $0 != .discovery } }
    var title: String {
        switch self {
        case .discovery: return "До бронирования"
        case .verification: return "Проверка наличия"
        case .payment: return "Ожидание оплаты"
        case .preparation: return "Оплачено и подтверждено"
        case .ready: return "Документы готовы"
        case .travel: return "В поездке"
        case .completed: return "Завершено"
        }
    }
    var symbol: String {
        switch self {
        case .discovery: return "globe"
        case .verification: return "magnifyingglass"
        case .payment: return "creditcard"
        case .preparation: return "clock.badge.checkmark"
        case .ready: return "doc.badge.checkmark"
        case .travel: return "airplane"
        case .completed: return "checkmark.circle"
        }
    }
    /// An explicit server state is required; a date never advances the phase.
    var isActive: Bool { self != .discovery && self != .completed }
    var allowsMarketing: Bool { self == .discovery }
}

enum IumrahJourneyBookingStatus: Hashable {
    case phase(IumrahJourneyPhase)
    case inactive // cancelled, refunded, expired, deleted; not completed
    case unknown(String)

    init(_ raw: String) {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch key {
        case "NEW", "AVAILABILITY_CHECK": self = .phase(.verification)
        case "PAYMENT_PENDING": self = .phase(.payment)
        case "PAID", "BOOKING_CONFIRMED": self = .phase(.preparation)
        case "DOCUMENTS_READY", "READY_TO_TRAVEL": self = .phase(.ready)
        case "IN_TRIP": self = .phase(.travel)
        case "COMPLETED": self = .phase(.completed)
        case "CANCELLED", "CANCELED", "DELETED", "REFUNDED", "EXPIRED": self = .inactive
        default: self = .unknown(key)
        }
    }

    /// Operational status is the authoritative lifecycle when available. A terminal
    /// raw booking status must not be hidden by an older operational snapshot.
    init(remote: String, operational: String?) {
        let raw = Self(remote)
        if raw == .inactive { self = raw; return }
        if let operational, !operational.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.init(operational)
        } else { self = raw }
    }
    var phase: IumrahJourneyPhase? {
        if case .phase(let value) = self { return value }
        return nil
    }
    var isActive: Bool { phase?.isActive == true }
}

/// No credentials, private documents, prices or real booking payloads enter preview.
struct IumrahJourneyCandidate: Hashable {
    let id: String
    let status: IumrahJourneyBookingStatus
    let startDate: String
    let updatedAt: String
}

enum IumrahJourneySyncState: Equatable {
    case notRequested, loading, current, partial, failed
    var isCurrent: Bool { self == .current }
}

enum IumrahJourneyUnavailableReason: Equatable {
    case restoring, syncFailed, inactiveBooking, unknownStatus
}

/// Presentation scope is separate from server authorization; an account list
/// may exclude an old account-only cache entry without deleting local data.
enum IumrahJourneyScope {
    static func permits(hasAccount: Bool, hasGuestProof: Bool, hasOwner: Bool,
                        ownerMatches: Bool, accountListKnown: Bool, listed: Bool) -> Bool {
        guard hasAccount else { return hasGuestProof }
        if listed { return true }
        if accountListKnown && !hasGuestProof { return false }
        if ownerMatches { return true }
        return hasGuestProof && !hasOwner
    }
}

enum IumrahJourneyPresentation: Equatable {
    case actual(IumrahJourneyPhase)
    case preview(IumrahJourneyPhase)
    case unavailable // loading, failed empty restore or unrecognized server state
    var phase: IumrahJourneyPhase? {
        switch self { case .actual(let p), .preview(let p): return p; case .unavailable: return nil }
    }
    var isPreview: Bool { if case .preview = self { return true }; return false }
}

struct IumrahJourneySnapshot: Equatable {
    let actualBookingID: String?
    let actualPhase: IumrahJourneyPhase?
    let actualStatus: IumrahJourneyBookingStatus?
    let unavailableReason: IumrahJourneyUnavailableReason?
    let previewPhase: IumrahJourneyPhase?
    let syncState: IumrahJourneySyncState
    let lastVerifiedAt: Date?
    var presentation: IumrahJourneyPresentation {
        if let previewPhase { return .preview(previewPhase) }
        if let actualPhase { return .actual(actualPhase) }
        return .unavailable
    }
    /// Only a real selection can be used by an operational destination.
    var operationalBookingID: String? { previewPhase == nil && actualPhase != nil ? actualBookingID : nil }
    var allowsMarketing: Bool { presentation.phase == .discovery }
}

/// Pure, deterministic state machine. Selection is scoped by its owner (BookingStore)
/// and intentionally not persisted across launches or account transitions.
struct IumrahJourneyStateMachine: Equatable {
    private(set) var selectedBookingID: String?
    private(set) var previewPhase: IumrahJourneyPhase?

    mutating func selectBooking(_ id: String, candidates: [IumrahJourneyCandidate]) -> Bool {
        guard candidates.contains(where: { $0.id == id }) else { return false }
        selectedBookingID = id
        previewPhase = nil
        return true
    }
    mutating func showPreview(_ phase: IumrahJourneyPhase) { previewPhase = phase }
    mutating func returnToActual() { previewPhase = nil }
    mutating func useAutomaticSelection() { selectedBookingID = nil; previewPhase = nil }
    mutating func resetScope() { self = Self() }
    mutating func reconcile(_ candidates: [IumrahJourneyCandidate]) {
        if let selectedBookingID, !candidates.contains(where: { $0.id == selectedBookingID }) {
            self.selectedBookingID = nil
            previewPhase = nil
        }
    }

    func snapshot(candidates: [IumrahJourneyCandidate], sync: IumrahJourneySyncState,
                  verifiedAt: [String: Date] = [:], emptyIsKnown: Bool) -> IumrahJourneySnapshot {
        let selected = candidates.first { $0.id == selectedBookingID }
        let actual = selected ?? Self.automaticCandidate(candidates)
        let phase: IumrahJourneyPhase?
        if let actual { phase = actual.status.phase }
        else if emptyIsKnown { phase = .discovery }
        else { phase = nil }
        let reason: IumrahJourneyUnavailableReason?
        if phase != nil { reason = nil }
        else if actual?.status == .inactive { reason = .inactiveBooking }
        else if actual != nil { reason = .unknownStatus }
        else { reason = (sync == .failed || sync == .partial) ? .syncFailed : .restoring }
        return .init(actualBookingID: actual?.id, actualPhase: phase, actualStatus: actual?.status,
                     unavailableReason: reason, previewPhase: previewPhase,
                     syncState: sync, lastVerifiedAt: actual.flatMap { verifiedAt[$0.id] })
    }

    static func automaticCandidate(_ values: [IumrahJourneyCandidate]) -> IumrahJourneyCandidate? {
        // Travel > ready > preparation > payment > verification; then unknown
        // (never masquerade as discovery), then most recently updated completed trip.
        // Cancelled / expired / refunded never become a completed journey.
        func rank(_ s: IumrahJourneyBookingStatus) -> Int {
            switch s {
            case .phase(.travel): return 0
            case .phase(.ready): return 1
            case .phase(.preparation): return 2
            case .phase(.payment): return 3
            case .phase(.verification): return 4
            case .unknown: return 5
            case .phase(.completed): return 6
            default: return 7
            }
        }
        return values.filter { rank($0.status) < 7 }.sorted { a, b in
            let ar = rank(a.status), br = rank(b.status)
            if ar != br { return ar < br }
            if ar == 6 {
                if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt }
            } else {
                let ad = dateKey(a.startDate), bd = dateKey(b.startDate)
                if ad != bd { return ad < bd }
                if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt }
            }
            return a.id < b.id
        }.first
    }
    private static func dateKey(_ raw: String) -> String {
        let date = String(raw.prefix(10))
        let fields = date.split(separator: "-", omittingEmptySubsequences: false)
        guard fields.count == 3, fields[0].count == 4, fields[1].count == 2, fields[2].count == 2,
              let y = Int(fields[0]), let m = Int(fields[1]), let d = Int(fields[2]),
              y > 0, (1...12).contains(m), (1...31).contains(d) else { return "9999-99-99" }
        return date
    }
}
