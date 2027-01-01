import Foundation

struct FamilyAccessError: Error, Equatable {
    let code: String
    static let unavailable = Self(code: "FAMILY_UNAVAILABLE")
    static let offline = Self(code: "OFFLINE")
    static let invalid = Self(code: "INVALID_REQUEST")

    static func sanitized(_ error: Error) -> Self {
        if let failure = error as? Self { return failure }
        return error is URLError ? .offline : .unavailable
    }
}

struct FamilyIssued {
    let code: String
    let item: FamilyAccessItem
}

struct FamilyAccessItem: Identifiable, Codable, Equatable {
    let id: String
    let state: String
    let addressed: Bool
    let sender: String
    let expiresAt: Double
    let match: String?
    let verificationCode: String?
    let bookingID: String?
    let tripStatus: String?
    let startDate: String?
    let endDate: String?
    let maskedContact: String?

    var label: String?
    var validUntil: Double?
    var details: FamilySharedDetails?
    var policy: FamilyGrant?
    var version: Int?
    var suspended: Bool?
    var canSendLocation: Bool?
    var personalOnly: Bool?
    var groupKey: String?
    var canSendSignal: Bool?
    var locationUntil: Double?
    var requests: [FamilyLocatorRequest]?

    enum CodingKeys: String, CodingKey {
        case id, state, addressed, sender, expiresAt, match, verificationCode, bookingID
        case tripStatus, startDate, endDate, maskedContact, label, validUntil, details
        case policy = "access", version = "revision", suspended = "paused"
        case canSendLocation, personalOnly, groupKey, canSendSignal, locationUntil, requests
    }

    var access: FamilyGrant { policy ?? .standard }
    var revision: Int { version ?? 0 }
    var paused: Bool { suspended == true }

    enum Audience { case preview, sender, recipient }

    /// An invitation deadline stops applying after confirmation. The server
    /// controls the lifetime of an active trip and its projected fields.
    var deadline: Date? {
        let cutoff = validUntil.map { Date(timeIntervalSince1970: $0 / 1000) }
        if state == "active" { return cutoff }
        guard state == "pending" || state == "issued" else { return nil }
        return min(cutoff ?? .distantFuture, Date(timeIntervalSince1970: expiresAt / 1000))
    }

    static func validVerificationCode(_ value: String) -> Bool {
        value.utf8.count == 6 && value.utf8.allSatisfy { (48...57).contains($0) }
    }

    /// Keep only fields allowed on this surface, even if an unexpected extra
    /// field is sent. A preview never includes private trip or comparison data.
    func projected(for audience: Audience, state replacement: String? = nil, now: Date = .now) throws -> Self {
        let projectedState = replacement ?? state
        guard !id.isEmpty, id.utf8.count <= 256, sender.utf8.count <= 256,
              expiresAt.isFinite, expiresAt > 0,
              ["issued", "pending", "active", "revoked", "declined", "expired", "completed"].contains(projectedState)
        else { throw FamilyAccessError.unavailable }
        guard access.isValid, revision >= 0, (version == nil) == (policy == nil),
              (policy == nil || suspended != nil), validUntil.map({ $0.isFinite && $0 > 0 }) ?? true
        else { throw FamilyAccessError.unavailable }
        let active = projectedState == "active" && audience != .preview && !paused
        let completed = projectedState == "completed" && audience != .preview && !paused && access.allows(.summary)
        if projectedState == "completed" && !completed { throw FamilyAccessError.unavailable }
        var visiblePolicy = policy
        if completed && audience == .recipient {
            visiblePolicy?.rights.formIntersection([.summary, .sharedTrip, .route, .flights, .hotels, .transfers, .guide, .extras])
            visiblePolicy?.locationPaused = false
        }
        let group = groupKey.flatMap { value in
            (value.utf8.count >= 16 && value.utf8.count <= 128 &&
             value.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) ||
                 (97...122).contains($0) || $0 == 45 || $0 == 95 }) ? value : nil
        }
        let pending = projectedState == "pending" && audience != .preview
        if pending && !Self.validVerificationCode(verificationCode ?? "") {
            throw FamilyAccessError.unavailable
        }
        if audience == .preview && addressed && !["required", "mismatch", "verified"].contains(match ?? "") {
            throw FamilyAccessError.unavailable
        }
        if active && access.allows(.status) && audience == .recipient {
            guard let tripStatus, !tripStatus.isEmpty, tripStatus.utf8.count <= 64,
                  tripStatus.utf8.allSatisfy({ (65...90).contains($0) || (48...57).contains($0) || $0 == 95 })
            else { throw FamilyAccessError.unavailable }
        }
        var visibleDetails = audience != .recipient ? nil : completed ? details?.finished(by: access, now: now)
            : active ? details?.filtered(by: access, now: now) : nil
        var sessionEnd: Double?
        if active, access.allows(.location), let locationUntil {
            let nowMS = now.timeIntervalSince1970 * 1000
            if locationUntil.isFinite, locationUntil > nowMS, locationUntil <= nowMS + 86_460_000,
               locationUntil <= (validUntil ?? .infinity) {
                sessionEnd = locationUntil
            } else {
                visibleDetails?.location = nil
                visibleDetails?.arrivals = nil
                if visibleDetails == FamilySharedDetails() { visibleDetails = nil }
            }
        }
        let pendingRequests = active && audience == .sender
            ? requests?.prefix(4).filter { $0.visible(to: access, now: now) } : nil
        return Self(
            id: id, state: projectedState, addressed: addressed, sender: sender, expiresAt: expiresAt,
            match: audience == .preview && addressed ? match : nil,
            verificationCode: pending ? verificationCode : nil,
            bookingID: audience == .sender ? bookingID : nil,
            tripStatus: active && access.allows(.status) ? tripStatus : nil,
            startDate: (active || completed) && access.allows(.route) ? startDate : nil,
            endDate: (active || completed) && access.allows(.route) ? endDate : nil,
            maskedContact: audience == .sender && addressed ? maskedContact : nil,
            label: audience == .sender ? label : nil, validUntil: completed ? nil : validUntil,
            details: visibleDetails,
            policy: visiblePolicy, version: version, suspended: suspended,
            canSendLocation: active && audience == .sender && access.allows(.location) ? canSendLocation : nil,
            personalOnly: audience == .sender ? personalOnly : nil,
            groupKey: audience == .recipient && (active || completed) && access.allows(.sharedTrip) ? group : nil,
            canSendSignal: active && audience == .sender && access.allows(.signals) ? canSendSignal : nil,
            locationUntil: sessionEnd, requests: pendingRequests?.isEmpty == false ? pendingRequests : nil
        )
    }
}

struct FamilyPersonalTrip: Codable, Equatable, Sendable {
    let bookingID: String
    let startDate: String
    let endDate: String
}
