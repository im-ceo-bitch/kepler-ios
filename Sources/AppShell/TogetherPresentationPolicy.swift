import Foundation

/// A button consents to the particular request the user saw. Re-read it before
/// acting, even when another request arrived from the same person.
struct TogetherIncomingRequest: Equatable {
    enum Kind { case sound, nearby }
    let kind: Kind
    let roomID, recipient, sender: String
    let at: Double

    init?(_ kind: Kind, in room: TogetherRoom?, now: Date = .now) {
        guard let room = room?.visible(at: now),
              let me = room.members.first(where: { $0.id == room.me }),
              let sender = kind == .sound ? me.soundFrom : me.nearbyFrom, sender != me.id,
              let at = kind == .sound ? me.soundAt : me.nearbyAt,
              TogetherRadioReading.currentRequest(at, now: now) else { return nil }
        self.kind = kind
        self.roomID = room.id
        self.recipient = me.id
        self.sender = sender
        self.at = at
    }

    /// Only after successful server acknowledgement. Another pending request
    /// may be exposed by the acknowledgement but never grants playback.
    func allowsPlayback(in room: TogetherRoom?, now: Date = .now) -> Bool {
        guard kind == .sound, TogetherRadioReading.currentRequest(at, now: now),
              let room = room?.visible(at: now), room.id == roomID, room.me == recipient,
              room.members.contains(where: { $0.id == sender }),
              let me = room.members.first(where: { $0.id == recipient }), me.sound else { return false }
        return me.soundAt.map { $0 < at } ?? true
    }
}

extension TogetherRoom {
    /// Sending to only a subset after somebody leaves would silently change
    /// the audience. Wait for a fresh selection instead.
    func sharingRecipients(_ selection: Set<String>, by sender: String, now: Date = .now) -> [String]? {
        guard sender == me, !selection.isEmpty, !selection.contains(me),
              let current = visible(at: now),
              current.members.first(where: { $0.id == sender })?.until == nil else { return nil }
        let recipients = current.members.map(\.id).filter(selection.contains)
        return recipients.count == selection.count ? recipients : nil
    }
}

/// Keep both sides of a two-minute invitation bounded through suspension,
/// system clock changes and malformed timestamps.
struct TogetherInvitationLifetime {
    private let expiry: Date
    private let deadline: ContinuousClock.Instant

    init?(expiresAt: Double, now: Date = .now, clock: ContinuousClock.Instant = .now) {
        guard expiresAt.isFinite else { return nil }
        let expiry = Date(timeIntervalSince1970: expiresAt / 1_000)
        let duration = expiry.timeIntervalSince(now)
        guard duration > 0, duration <= 130 else { return nil }
        self.expiry = expiry
        self.deadline = clock.advanced(by: .seconds(min(120, duration)))
    }

    func remaining(now: Date = .now, clock: ContinuousClock.Instant = .now) -> TimeInterval {
        let time = (deadline - clock).components
        let seconds = Double(time.seconds) + Double(time.attoseconds) / 1e18
        return max(0, min(seconds, expiry.timeIntervalSince(now)))
    }
}
