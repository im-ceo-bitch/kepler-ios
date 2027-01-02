import Foundation

/// Run with Swift 5 or 6, without devices or a network connection.
/// swiftc Sources/Core/{FamilyGrant,IumrahFamilyPolicy,TogetherModels}.swift Sources/AppShell/Together{NearbyPolicy,PresentationPolicy}.swift Tests/TogetherPresentationSmoke.swift -o /tmp/together-presentation && /tmp/together-presentation
@main
enum TogetherPresentationSmoke {
    static func main() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let ms = now.timeIntervalSince1970 * 1_000
        let host = TogetherMember(id: "host", name: "Sam", sound: false)
        let other = TogetherMember(id: "other", name: "Sam", sound: false)
        let me = TogetherMember(id: "mine", name: "", sound: true, soundFrom: host.id,
                                soundAt: ms, nearbyFrom: other.id, nearbyAt: ms)
        var room = TogetherRoom(id: "room", bookingID: nil, me: me.id, owner: host.id,
                                until: ms + 300_000, members: [me, host, other])
        guard let sound = TogetherIncomingRequest(.sound, in: room, now: now),
              let nearby = TogetherIncomingRequest(.nearby, in: room, now: now) else {
            fatalError("Expected two requests")
        }
        precondition(sound.sender == host.id && nearby.sender == other.id)
        precondition(!sound.allowsPlayback(in: room, now: now))
        precondition(!nearby.allowsPlayback(in: room, now: now))
        precondition(TogetherIncomingRequest(.sound, in: room, now: now.addingTimeInterval(120)) == nil)
        var newer = room
        newer.members[0].soundAt = ms + 10
        precondition(TogetherIncomingRequest(.sound, in: newer, now: now) != sound)
        precondition(!sound.allowsPlayback(in: newer, now: now))
        newer.members[0].nearbyFrom = host.id
        precondition(TogetherIncomingRequest(.nearby, in: newer, now: now) != nearby)
        room.members[0].soundAt = nil
        room.members[0].soundFrom = nil
        precondition(sound.allowsPlayback(in: room, now: now))
        precondition(!sound.allowsPlayback(in: nil, now: now))
        precondition(!sound.allowsPlayback(in: room, now: now.addingTimeInterval(120)))
        var revoked = room
        revoked.members[0] = TogetherMember(id: me.id, name: "", sound: false)
        precondition(!sound.allowsPlayback(in: revoked, now: now))
        revoked = room
        revoked.members.remove(at: 1)
        precondition(!sound.allowsPlayback(in: revoked, now: now))
        let switched = TogetherRoom(id: room.id, bookingID: nil, me: other.id, owner: host.id,
                                    until: room.until, members: room.members)
        precondition(!sound.allowsPlayback(in: switched, now: now))

        let audience = Set([host.id, other.id])
        precondition(room.sharingRecipients(audience, by: me.id, now: now) == [host.id, other.id])
        precondition(room.sharingRecipients([other.id], by: me.id, now: now) == [other.id])
        precondition(room.sharingRecipients([], by: me.id, now: now) == nil)
        precondition(room.sharingRecipients([me.id], by: me.id, now: now) == nil)
        precondition(room.sharingRecipients(audience, by: me.id, now: now.addingTimeInterval(300)) == nil)
        precondition(switched.sharingRecipients([host.id], by: me.id, now: now) == nil)
        room.members.removeLast()
        precondition(room.sharingRecipients(audience, by: me.id, now: now) == nil)
        room.members[0].until = ms + 30_000
        precondition(room.sharingRecipients([host.id], by: me.id, now: now) == nil)

        let clock = ContinuousClock.now
        for stamp in [Double.nan, .infinity, .greatestFiniteMagnitude, ms, ms + 131_000] {
            precondition(TogetherInvitationLifetime(expiresAt: stamp, now: now, clock: clock) == nil)
        }
        let lifetime = TogetherInvitationLifetime(expiresAt: ms + 120_000, now: now, clock: clock)!
        precondition(lifetime.remaining(now: now, clock: clock) == 120)
        precondition(lifetime.remaining(now: now.addingTimeInterval(100), clock: clock) == 20)
        precondition(lifetime.remaining(now: now.addingTimeInterval(-20), clock: clock + .seconds(100)) == 20)
        precondition(lifetime.remaining(now: now, clock: clock + .seconds(120)) == 0)
        precondition(lifetime.remaining(now: now.addingTimeInterval(120), clock: clock) == 0)
        print("PASS Together request identity, audio acknowledgement, exact sharing audience and invitation clocks")
    }
}
