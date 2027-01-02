import Foundation

@main
private enum FamilyLocationPermitSmoke {
    static let now = Date(timeIntervalSince1970: 1_930_000_000)
    static let start = ContinuousClock.now
    static let ms = now.timeIntervalSince1970 * 1_000

    static func item(_ id: String, _ rights: Set<FamilyRight> = [.location], state: String = "active",
                     duration: Double = 172_800) -> FamilyAccessItem {
        FamilyAccessItem(id: id, state: state, addressed: false, sender: "Pilgrim", expiresAt: ms - 1,
                         match: nil, verificationCode: nil, bookingID: "test", tripStatus: nil, startDate: nil,
                         endDate: nil, maskedContact: nil, validUntil: ms + duration * 1_000,
                         policy: FamilyGrant(rights: rights, duration: .trip), version: 7,
                         suspended: false, canSendLocation: true)
    }

    static func open(_ row: FamilyAccessItem, _ length: FamilyLocationLength = .day) -> FamilyLocationPermit? {
        FamilyLocationPermit(row, length: length, inBackground: true, now: now, clock: start)
    }

    static func reading(_ offset: Double, accuracy: Double = 12) -> FamilySharedPoint {
        FamilySharedPoint(latitude: 21.4, longitude: 39.8, accuracyMeters: accuracy,
                           measuredAt: ms + offset * 1_000, batteryPercent: 99)
    }

    static func main() throws {
        for state in ["issued", "pending", "expired", "declined", "revoked", "completed"] {
            precondition(open(item("a", state: state)) == nil)
        }
        precondition(open(item("a", [.route])) == nil)
        precondition(open(item("a", duration: 0)) == nil)
        var stale = item("a")
        stale.validUntil = nil
        precondition(open(stale) == nil)
        stale = item("a")
        stale.locationUntil = ms + 10_000
        precondition(open(stale) == nil)
        for length in FamilyLocationLength.allCases {
            let duration = Double(length.rawValue * 3_600)
            var permit = open(item("a"), length)!
            precondition(permit.until.timeIntervalSince(now) == duration)
            precondition(!permit.confirm(until: now.addingTimeInterval(duration + 1), now: now, clock: start))
            precondition(!permit.confirm(until: now.addingTimeInterval(duration + 0.001), now: now, clock: start))
            precondition(open(item("a", duration: 120), length)!.until.timeIntervalSince(now) == 120)
        }

        var a = item("a", [.location, .history, .battery, .arrivals])
        var b = item("b")
        var full = open(a)!
        var basic = open(b, .hour)!
        let end = now.addingTimeInterval(1_200)
        var sampled = 0
        func battery() -> Int? { sampled += 1; return 37 }
        precondition(full.prepare(reading(1), lowPower: false, now: now, clock: start, battery: battery) == nil)
        precondition(full.confirm(until: end, now: now, clock: start))
        precondition(basic.confirm(until: end, now: now, clock: start))
        precondition(!full.confirm(until: end, now: now, clock: start))
        precondition(!basic.matches(b, now: now, clock: start))
        a.locationUntil = end.timeIntervalSince1970 * 1_000
        b.locationUntil = a.locationUntil
        precondition(full.matches(a, now: now, clock: start))
        precondition(basic.matches(b, now: now, clock: start))
        precondition(!full.matches(b, now: now, clock: start))
        precondition(!full.matches(a, now: now, clock: start + .seconds(1_200)))
        precondition(!full.matches(a, now: end, clock: start))

        for change in 0...7 {
            var changed = a
            switch change {
            case 0: changed.version = 8
            case 1: changed.policy?.locationPaused = true
            case 2: changed.suspended = true
            case 3: changed.canSendLocation = false
            case 4: changed.policy?.rights.remove(.battery)
            case 5: changed.locationUntil = ms + 2_000
            case 6: changed.locationUntil = a.locationUntil! - 1
            default: changed.locationUntil = nil
            }
            precondition(!full.matches(changed, now: now, clock: start))
            precondition(basic.matches(b, now: now, clock: start))
        }

        for value in [-1.0, 0, 11, 3_600, .nan] {
            precondition(full.prepare(reading(value), lowPower: false, now: now, clock: start, battery: battery) == nil)
        }
        precondition(full.prepare(reading(1), lowPower: false, now: now + 61, clock: start + .seconds(61), battery: battery) == nil)
        let redacted = basic.prepare(reading(1), lowPower: true, now: now + 1, clock: start + .seconds(1), battery: battery)
        precondition(redacted != nil && redacted?.batteryPercent == nil && sampled == 0)
        let detailed = full.prepare(reading(1), lowPower: false, now: now + 1, clock: start + .seconds(1), battery: battery)
        precondition(detailed?.batteryPercent == 37 && sampled == 1)
        precondition(full.prepare(reading(30), lowPower: false, now: now + 30, clock: start + .seconds(30), battery: battery) == nil)
        precondition(full.prepare(reading(1), lowPower: false, now: now + 31, clock: start + .seconds(31), battery: battery) == nil)
        precondition(full.prepare(reading(31), lowPower: false, now: now + 31, clock: start + .seconds(31), battery: battery) != nil)
        precondition(basic.prepare(reading(90), lowPower: true, now: now + 90, clock: start + .seconds(90), battery: battery) == nil)
        precondition(basic.prepare(reading(91), lowPower: true, now: now + 91, clock: start + .seconds(91), battery: battery) != nil)
        precondition(sampled == 2)

        var adaptive = open(item("adaptive", [.location, .battery]))!
        precondition(adaptive.confirm(until: end, now: now, clock: start))
        for value in [-1.0, 1_001, 100_000, .nan, .infinity] {
            precondition(adaptive.prepare(reading(1, accuracy: value), lowPower: false,
                                          now: now + 1, clock: start + .seconds(1), battery: battery) == nil)
        }
        precondition(adaptive.prepare(reading(4), lowPower: false, now: now, clock: start, battery: battery) == nil)
        precondition(adaptive.prepare(reading(1, accuracy: 25_001), lowPower: true, reducedAccuracy: true,
                                      now: now + 1, clock: start + .seconds(1), battery: battery) == nil)
        precondition(sampled == 2)
        let coarse = adaptive.prepare(reading(1, accuracy: 5_000), lowPower: true, reducedAccuracy: true,
                                      now: now + 1, clock: start + .seconds(1), battery: { -1 })
        precondition(coarse?.accuracyMeters == 5_000 && coarse?.batteryPercent == nil)
        precondition(!adaptive.canAttempt(lowPower: false, at: start + .seconds(30)))
        precondition(adaptive.canAttempt(lowPower: false, at: start + .seconds(31)))
        precondition(!adaptive.canAttempt(lowPower: true, at: start + .seconds(90)))
        precondition(adaptive.canAttempt(lowPower: true, at: start + .seconds(91)))
        let ordinary = adaptive.prepare(reading(91), lowPower: false, now: now + 91,
                                        clock: start + .seconds(91), battery: { 101 })
        precondition(ordinary != nil && ordinary?.batteryPercent == nil)
        // Switching on Low Power Mode must also postpone an already scheduled normal send.
        precondition(adaptive.prepare(reading(121), lowPower: true, now: now + 121,
                                      clock: start + .seconds(121), battery: battery) == nil)
        precondition(adaptive.prepare(reading(181), lowPower: true, now: now + 181,
                                      clock: start + .seconds(181), battery: battery) != nil)
        precondition(sampled == 3)

        full.interrupt(at: start + .seconds(40))
        full.interrupt(at: start + .seconds(250))
        precondition(!full.timedOut(at: start + .seconds(339)))
        precondition(full.timedOut(at: start + .seconds(340)))
        precondition(full.prepare(reading(340), lowPower: false, now: now + 340, clock: start + .seconds(340), battery: battery) == nil)
        basic.interrupt(at: start + .seconds(40))
        basic.delivered(at: now + 120)
        precondition(!basic.timedOut(at: start + .seconds(340)))
        precondition(basic.lastDelivery == now + 120)

        let check = FamilyLocatorRequest(kind: "checkIn", at: ms)
        let fix = FamilyLocatorRequest(kind: "refresh", at: ms)
        let both = FamilyGrant(rights: [.checkIn, .location, .refreshLocation], duration: .day)
        precondition(!fix.visible(to: b.access, now: now))
        precondition(!check.visible(to: b.access, now: now))
        precondition(fix.visible(to: both, now: now) && check.visible(to: both, now: now))
        precondition(!fix.visible(to: both, now: now + 1_800))
        precondition(!check.visible(to: both, now: now + 1_800))
        print("PASS location consent, expiry, revision, remote stop, independent recipients, battery, throttling, outages, requests")
    }
}
