import Foundation

@main
private enum FamilyHomePolicySmoke {
    typealias Event = FamilySharedDetails.Event
    static let now = try! Date("2030-01-05T10:00:00Z", strategy: .iso8601)
    static let ms = now.timeIntervalSince1970 * 1_000
    static let tashkent = TimeZone(identifier: "Asia/Tashkent")!
    static let sharedKey = String(repeating: "g", count: 32)
    static let travel: Set<FamilyRight> = [.route, .status, .flights, .nextEvents, .pastEvents]
    static let sharing = travel.union([.sharedTrip, .signals])

    static func family(_ id: String, _ rights: Set<FamilyRight>, state: String = "active",
                       status: String = "IN_TRIP", start: String = "2030-01-04",
                       end: String = "2030-01-10") -> FamilyAccessItem {
        // Deliberately include more than the consent allows.
        let flight = FamilySharedDetails.Flight(direction: "outbound", number: "HY333",
            origin: "TAS", destination: "JED", departureAt: "2030-01-05T05:30:00Z",
            arrivalAt: "2030-01-05T10:30:00Z", status: "landed", updatedAt: "2030-01-05T09:58:00Z")
        let details = FamilySharedDetails(route: ["TAS", "JED"], flights: [flight],
            hotels: [.init(city: "makkah", name: "Hotel")], totalCents: 1234,
            events: [
                .init(kind: "arrival", at: "2030-01-05T10:30:00Z", phase: "next", leg: "outbound"),
                .init(kind: "departure", at: "2030-01-05T05:30:00Z", phase: "past", leg: "outbound"),
                .init(kind: "departed", at: "2030-01-05T05:31:00Z", phase: "past", source: "carrier", leg: "outbound"),
                .init(kind: "landed", at: "2030-01-05T09:57:00.000Z", phase: "past", source: "carrier", leg: "outbound"),
                .init(kind: "scheduleChanged", at: "2030-01-05T01:01:00Z", phase: "past", source: "change", leg: "outbound"),
                .init(kind: "checkIn", at: "2030-01-05T16:00:00+03:00", phase: "next", leg: "makkah"),
                .init(kind: "transfer", at: "2030-01-05T15:00:00+03:00", phase: "next", source: "schedule"),
                .init(kind: "departure", at: "2030-01-10T07:30:00Z", phase: "next", zone: "Asia/Riyadh", leg: "inbound")
            ],
            location: .init(latitude: 21.5, longitude: 39.2, accuracyMeters: 22, measuredAt: ms, batteryPercent: 74),
            signal: .init(kind: "arrived", at: ms - 30_000))
        return .init(id: id, state: state, addressed: true, sender: id,
            expiresAt: ms + (state == "pending" ? 100_000 : -100_000), match: nil,
            verificationCode: "123456", bookingID: "private", tripStatus: status,
            startDate: start, endDate: end, maskedContact: "***", label: "hidden",
            details: details, policy: .init(rights: rights, duration: .trip),
            version: 2, suspended: false, groupKey: sharedKey)
    }

    static func snapshot(_ values: [FamilyAccessItem], at date: Date = now) -> FamilyHomeSnapshot {
        FamilyHomePolicy.snapshot(values, now: date, observerZone: tashkent)
    }

    static func groupsAndSources() {
        let mom = family("mom", sharing.union([.location, .notifications, .hotels, .transfers]))
        let dad = family("dad", sharing.subtracting([.signals]))
        let aunt = family("aunt", travel)
        let home = snapshot([dad, mom, aunt])
        precondition(home.people.count == 3 && home.trips.count == 2)
        precondition(home.trips[0].people.map(\.id) == ["dad", "mom"])
        precondition(home.trips[1].people.map(\.id) == ["aunt"])
        precondition(home.person(id: "dad")?.point == nil && home.person(id: "aunt")?.point == nil)
        precondition(home.person(id: "mom")?.point?.accuracyMeters == 22)
        precondition(home.people.allSatisfy { person in
            person.item.bookingID == nil && person.item.maskedContact == nil && person.item.label == nil &&
                person.point?.batteryPercent == nil && person.item.details?.totalCents == nil
        })
        precondition(home.next?.kind == .transfer && home.next?.source == .schedule)
        precondition(home.next?.at == now.addingTimeInterval(7200))
        precondition(home.upcoming.map(\.kind) == [.transfer, .checkIn, .departure, .departure])
        precondition(home.recent.count == 7 && home.recent.first?.kind == .arrived)
        precondition(home.recent.first?.source == .personal && home.recent.first?.place == nil)
        precondition(home.recent.filter { $0.source == .change }.count == 2)
        let arrivals = home.recent.filter { $0.kind == .landed }
        precondition(arrivals.count == 2 && arrivals.allSatisfy { $0.source == .carrier })
        let parents = arrivals.first { $0.notificationAllowed }!
        precondition(parents.alertOwners == ["mom"])
        precondition(arrivals.first { !$0.notificationAllowed }?.alertOwners == [])
        let optedIn = family("dad", sharing.union([.notifications]))
        let both = snapshot([mom, optedIn]).event(id: parents.id)!
        precondition(both.alertOwners == ["dad", "mom"] && both.personID == "dad")
        precondition(snapshot([optedIn, mom]).event(id: parents.id) == both)
        precondition(snapshot([mom, optedIn]).next?.alertOwners == ["mom"])
        precondition(parents.personID == "mom" && parents.place == "JED" && parents.flightNumber == "HY333")
        precondition(home.trip(id: parents.tripID)?.people.count == 2)
        precondition(home.event(id: parents.id) == parents)
        precondition(home.events.allSatisfy { $0.kind != .arrival })
        precondition(Set(home.events.map(\.id)).count == home.events.count)
        precondition(snapshot([mom, aunt, dad]).events == home.events)
        precondition(snapshot([dad, mom, aunt]) == home)

        // Once permission expires, an old notification must never route to another traveler.
        let after = snapshot([dad, family("mom", sharing, state: "revoked"), aunt])
        precondition(after.event(id: parents.id) == nil && after.trip(id: parents.tripID) == nil)
        precondition(after.person(id: "mom") == nil && !after.events.contains(where: \.notificationAllowed))
        let divided = snapshot([dad, family("mom", travel)])
        precondition(divided.trips.count == 2 && divided.recent.filter { $0.kind == .landed }.count == 2)
        var invalid = mom
        invalid.groupKey = "private-info"
        precondition(snapshot([dad, invalid]).trips.count == 2)
        var linked = family("friend", [.sharedTrip, .location])
        linked.policy?.locationPaused = true
        let partial = snapshot([linked, dad])
        precondition(partial.trips.first?.primary.id == "dad" && partial.person(id: "friend")?.point == nil)
        precondition(partial.person(id: "friend")?.item.details == nil)
    }

    static func privacyAndLifecycle() {
        let noGeo = family("sender", [.signals])
        let hidden = snapshot([noGeo])
        precondition(hidden.people.first?.phase == .shared && hidden.people.first?.day == nil)
        precondition(hidden.people.first?.item.startDate == nil && hidden.people.first?.item.tripStatus == nil)
        precondition(hidden.events.map(\.kind) == [.arrived] && hidden.people.first?.point == nil)
        let flightOnly = snapshot([family("sender", [.flights, .pastEvents, .nextEvents])])
        precondition(flightOnly.events.isEmpty && flightOnly.people.first?.item.details?.flights?.first?.origin == nil)
        let futureOnly = snapshot([family("sender", [.route, .flights, .nextEvents])])
        precondition(futureOnly.events.map(\.kind) == [.departure] && futureOnly.next?.leg == "inbound")
        let pending = family("pending", sharing, state: "pending")
        var paused = family("paused", sharing)
        paused.suspended = true
        var ending = family("end", sharing)
        ending.validUntil = ms
        let unconfirmed = snapshot([pending, paused, ending, family("issued", sharing, state: "issued"),
            family("declined", sharing, state: "declined"), family("expired", sharing, state: "expired"),
            family("cancelled", sharing, status: "CANCELLED"), family("old", sharing, end: "2030-01-04")])
        precondition(unconfirmed.pending.count == 1 && unconfirmed.pending[0].details == nil)
        precondition(unconfirmed.people.map(\.phase) == [.paused] && unconfirmed.people[0].item.details == nil)
        precondition(unconfirmed.trips.isEmpty && unconfirmed.events.isEmpty)
        precondition(snapshot([pending], at: now.addingTimeInterval(100)).pending.isEmpty)
        precondition(snapshot([noGeo, noGeo]).people.isEmpty)
        let archive = snapshot([family("done", Set(FamilyRight.allCases), state: "completed"),
                                family("denied", sharing, state: "completed")])
        precondition(archive.people.isEmpty && archive.events.isEmpty && archive.trips.isEmpty)
        precondition(archive.completed.count == 1 && archive.person(id: "done")?.phase == .completed)
        let finished = archive.completed[0].primary.item
        precondition(finished.details?.route == ["TAS", "JED"] && finished.details?.flights?.first?.number == "HY333")
        precondition(finished.details?.signal == nil && finished.details?.location == nil && finished.details?.events?.isEmpty != false)
        precondition(finished.details?.totalCents == nil && finished.details?.flights?.first?.departureAt == nil)
        precondition(finished.details?.flights?.first?.status == nil && finished.tripStatus == nil)
    }

    static func signalPriority() {
        var a = family("a", [.signals, .sharedTrip, .notifications])
        var b = family("b", [.signals, .sharedTrip])
        a.details?.signal = .init(kind: "help", at: ms)
        b.details?.signal = a.details?.signal
        let alert = snapshot([a,b])
        precondition(alert.help.count == 2 && alert.recent.isEmpty)
        precondition(alert.help.filter(\.notificationAllowed).map(\.personID) == ["a"])
        precondition(alert.help.allSatisfy { $0.source == .personal && $0.place == nil })
        precondition(snapshot([a], at: now.addingTimeInterval(86_400)).events.isEmpty)
        precondition(snapshot([a], at: now.addingTimeInterval(-11)).events.isEmpty)
        precondition(snapshot([a], at: now.addingTimeInterval(-10)).help.count == 1)
        b.details?.signal = .init(kind: "ok", at: ms)
        precondition(snapshot([b]).recent.map(\.kind) == [.ok])
        b.policy?.set(.signals, enabled: false)
        precondition(snapshot([b]).events.isEmpty)
    }

    static func stagesAndTimes() {
        let atMidnight = try! Date("2030-01-04T21:00:00Z", strategy: .iso8601)
        let today = family("a", travel, start: "2030-01-05")
        let later = family("b", travel, status: "READY_TO_TRAVEL", start: "2030-01-08")
        let stage = snapshot([today, later], at: atMidnight)
        precondition(stage.people.map(\.phase) == [.umrah, .preparation])
        precondition(stage.people.first?.day == 1 && stage.people.last?.countdown == 3)
        precondition(snapshot([today], at: atMidnight.addingTimeInterval(-1)).people.first?.countdown == 1)
        precondition(snapshot([family("x", travel, start: "2030-02-31")]).people.first?.day == nil)
        var traveler = today
        traveler.details?.events = []
        traveler.details?.flights = [.init(direction: "outbound", status: "enroute", updatedAt: "2030-01-05T09:59:00Z")]
        precondition(snapshot([traveler]).people.first?.phase == .outbound)
        traveler.details?.flights = [.init(direction: "inbound", status: "inair", updatedAt: "2030-01-05T09:59:00Z")]
        precondition(snapshot([traveler]).people.first?.phase == .returning)
        precondition(snapshot([traveler], at: now.addingTimeInterval(1_800)).people.first?.phase == .umrah)
        precondition(snapshot([traveler], at: now.addingTimeInterval(-80)).people.first?.phase == .umrah)

        let scheduled = snapshot([today])
        let takeoff = scheduled.recent.first { $0.kind == .departed }!
        let landing = scheduled.recent.first { $0.kind == .landed }!
        precondition(takeoff.zone == tashkent && takeoff.observerZone == nil)
        precondition(landing.zone.identifier == "Asia/Riyadh" && landing.observerZone == tashkent)
        var itinerary = today
        itinerary.details?.flights?[0].status = "scheduled"
        itinerary.details?.events = [
            Event(kind: "departure", at: "2030-07-01T13:00:00Z", phase: "next", zone: "Europe/London", leg: "outbound"),
            Event(kind: "arrival", at: "2030-07-01T17:00:00Z", phase: "next", zone: "Invalid/Place", leg: "outbound"),
            Event(kind: "arrival", at: "bad", phase: "next"),
            Event(kind: "landed", at: "2030-01-05T09:50:00Z", phase: "past", source: "schedule", leg: "outbound"),
            Event(kind: "help", at: "2030-01-05T09:50:00Z", phase: "past", source: "carrier", leg: "outbound"),
            Event(kind: "departed", at: "2030-01-05T11:00:00Z", phase: "past", source: "carrier", leg: "outbound")
        ]
        let result = snapshot([itinerary])
        precondition(result.events.count == 2)
        precondition(result.next?.zone.secondsFromGMT(for: result.next!.at) == 3_600)
        precondition(result.upcoming.last?.zone.identifier == "Asia/Riyadh")

        itinerary.details?.events = [.init(kind: "departure", at: "2030-01-05T10:00:01Z", phase: "next", leg: "outbound")]
        let elapsed = now.addingTimeInterval(2)
        precondition(snapshot([itinerary], at: elapsed).recent.first?.source == .schedule)
        itinerary.policy?.set(.pastEvents, enabled: false)
        precondition(snapshot([itinerary]).next?.kind == .departure)
        precondition(snapshot([itinerary], at: elapsed).events.isEmpty)
    }

    static func alerts() {
        let mom = family("mom", sharing.union([.notifications, .hotels]))
        let dad = family("dad", sharing.union([.notifications]))
        let group = snapshot([mom, dad])
        let optOut = FamilyAlertPlan.make(group) { _, _ in false }
        precondition(optOut.all.isEmpty)
        let itinerary = FamilyAlertPlan.make(group) { id, category in id == "dad" && category == .reminders }
        precondition(itinerary.updates.isEmpty && itinerary.reminders.map(\.kind) == [.departure])
        let fire = itinerary.scheduled(at: now).first!
        precondition(fire.event.at.timeIntervalSince(fire.fire) == 600)
        precondition(itinerary.scheduled(at: fire.fire).isEmpty)
        let messages = FamilyAlertPlan.make(group) { id, category in id == "mom" && category == .messages }
        precondition(messages.reminders.isEmpty && messages.updates.count == 1 && messages.updates[0].personID == "mom")
        let everything = FamilyAlertPlan.make(group) { _, _ in true }
        precondition(everything.reminders.count == 2 && everything.updates.count == 5)
        precondition(Set(everything.all.map(\.id)).count == everything.all.count)
        let moved = FamilyAlertPlan.make(snapshot([dad])) { _, _ in true }
        precondition(!moved.all.contains { $0.id == messages.updates[0].id })
        var earlyExpiry = dad
        earlyExpiry.validUntil = ms + 5000
        let expires = FamilyAlertPlan.make(snapshot([earlyExpiry])) { _, _ in true }
        precondition(expires.reminders.isEmpty)
        var revoked = mom
        revoked.policy?.set(.notifications, enabled: false)
        precondition(FamilyAlertPlan.make(snapshot([revoked])) { _, _ in true }.all.isEmpty)
    }

    static func main() {
        alerts()
        groupsAndSources()
        privacyAndLifecycle()
        signalPriority()
        stagesAndTimes()
        var pilgrim = family("geo", [.route, .flights, .location, .arrivals, .notifications, .checkIn])
        pilgrim.details?.places = [
            .init(kind: "airport", code: "JED", name: "Hidden", latitude: 21.68, longitude: 39.15),
            .init(kind: "hotel", code: "makkah", name: "Private", latitude: 21, longitude: 39),
            .init(kind: "city", code: "makkah", latitude: 280, longitude: 12)]
        pilgrim.details?.arrivals = [
            .init(kind: "airport", code: "JED", at: ms - 2_000),
            .init(kind: "airport", code: "MED", at: ms),
            .init(kind: "city", code: "makkah", at: ms),
            .init(kind: "airport", code: "JED", at: ms - 86_400_000),
            .init(kind: "hotel", code: "makkah", at: ms)]
        pilgrim.details?.phone = "+123456789"
        pilgrim.locationUntil = ms + 1_000
        let located = snapshot([pilgrim])
        let geo = located.people.first!.item.details!
        precondition(geo.arrivals?.count == 1 && geo.places?.count == 1 && geo.places?.first?.name == nil)
        precondition(geo.phone == nil && located.recent.count == 1 && located.help.isEmpty)
        precondition(located.recent.first?.source == .device && located.recent.first?.kind == .nearby)
        precondition(FamilyAlertPlan.make(located) { _, c in c == .messages }.all.isEmpty)
        precondition(FamilyAlertPlan.make(located) { _, c in c == .arrivals }.updates.count == 1)
        precondition(snapshot([pilgrim], at: now.addingTimeInterval(2)).recent.isEmpty)
        pilgrim.policy?.locationPaused = true
        let inactive = snapshot([pilgrim])
        precondition(inactive.recent.isEmpty && inactive.people.first?.point == nil)
        precondition(inactive.people.first?.item.details?.places?.count == 1)
        pilgrim.policy?.set(.call, enabled: true)
        pilgrim.details?.phone = "+998123;123"
        precondition(snapshot([pilgrim]).people.first?.item.details?.phone == nil)
        print("PASS map consent, device event source, no inference from plan, arrivals opt-in, phone validation")
        print("Family Home policy passed (grouping, rights, sources, expiry, stages, zones, signals and deep links)")
    }
}
