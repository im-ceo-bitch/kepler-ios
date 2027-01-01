import Foundation

@main
private enum FamilyLocatorMapSmoke {
    static let now = Date(timeIntervalSince1970: 1_940_000_000)
    static let ms = now.timeIntervalSince1970 * 1_000

    static func fix(_ age: Double = 0, longitude: Double = 39, radius: Double = 12) -> FamilySharedPoint {
        .init(latitude: 21, longitude: longitude, accuracyMeters: radius, measuredAt: ms - age * 1000, batteryPercent: 42)
    }

    static func grant(_ rights: Set<FamilyRight>, id: String = "mom", age: Double = 45) -> FamilyAccessItem {
        let details = FamilySharedDetails(
            location: fix(age), signal: .init(kind: "help", at: ms),
            places: [.init(kind: "city", code: "makkah", latitude: 21, longitude: 39),
                     .init(kind: "airport", code: "JED", latitude: 21.5, longitude: 39.5),
                     .init(kind: "hotel", code: "makkah", name: "Hotel", latitude: 21.1, longitude: 39.1),
                     .init(kind: "hotel", code: "madinah", name: "Invalid", latitude: 99, longitude: 39.1)],
            arrivals: [.init(kind: "hotel", code: "makkah", at: ms)], phone: "+998901234567")
        return FamilyAccessItem(id: id, state: "active", addressed: true, sender: id, expiresAt: ms + 10_000,
            match: nil, verificationCode: nil, bookingID: nil, tripStatus: nil,
            startDate: nil, endDate: nil, maskedContact: nil, validUntil: ms + 4_000_000,
            details: details, policy: .init(rights: rights.union([.sharedTrip]), duration: .trip),
            version: 3, suspended: false, groupKey: String(repeating: "a", count: 32),
            locationUntil: rights.contains(.location) ? ms + 1_000_000 : nil)
    }

    static func row(_ item: FamilyAccessItem, at date: Date = now) -> FamilyLocatorMapRow? {
        guard let person = FamilyHomePolicy.snapshot([item], now: date).people.first else { return nil }
        return FamilyLocatorMapRow(person, now: date)
    }

    static func permissions() {
        let choices: [FamilyRight] = [.route, .flights, .hotels, .signals, .message, .call, .history, .battery, .arrivals]
        for bits in 0..<(1 << choices.count) {
            var rights: Set<FamilyRight> = [.location]
            for (index, choice) in choices.enumerated() where bits & (1 << index) != 0 { rights.insert(choice) }
            let item = grant(rights)
            let view = row(item)!
            precondition(view.status == .recent && view.point?.latitude == 21)
            precondition((view.signal?.kind == "help") == rights.contains(.signals))
            precondition((view.contact(.call, now: now)?.scheme == "tel") == rights.contains(.call))
            precondition((view.contact(.message, now: now)?.scheme == "sms") == rights.contains(.message))
            precondition(view.contact(.history, now: now) == nil)
            precondition((view.point?.batteryPercent == 42) == rights.contains(.battery))
            precondition((view.historyLease(now: now) != nil) == rights.contains(.history))
            precondition(view.places.contains { $0.kind == "city" } == rights.contains(.route))
            precondition(view.places.contains { $0.kind == "airport" } == rights.isSuperset(of: [.route, .flights]))
            precondition(view.places.contains { $0.kind == "hotel" } == rights.contains(.hotels))
            precondition(!view.places.contains { $0.code == "madinah" })
            let events = FamilyHomePolicy.snapshot([item], now: now).events
            precondition(events.contains { $0.source == .device } == rights.isSuperset(of: [.arrivals, .hotels]))
        }
        let mother = grant([.location, .history, .checkIn, .refreshLocation])
        let father = grant([.hotels, .call], id: "dad")
        let group = FamilyHomePolicy.snapshot([mother, father], now: now)
        precondition(group.trips.count == 1)
        let first = FamilyLocatorMapRow(group.person(id: "mom")!, now: now)!
        let second = FamilyLocatorMapRow(group.person(id: "dad")!, now: now)!
        precondition(FamilyLocatorMapRow.current([first, second], requested: nil, layer: .position)?.id == "mom")
        precondition(FamilyLocatorMapRow.current([first, second], requested: nil, layer: .plan)?.id == "dad")
        precondition(FamilyLocatorMapRow.current([first], requested: "dad", layer: .position) == nil)
        precondition(first.places.isEmpty && first.permits(.checkIn, now: now) && first.permits(.refreshLocation, now: now))
        precondition(second.point == nil && second.status == .closed && !second.permits(.history, now: now))
        precondition(first.contact(.call, now: now) == nil && second.contact(.call, now: now) != nil)
        precondition(second.contact(.call, now: now.addingTimeInterval(4000)) == nil)
        var malformed = father
        malformed.details?.phone = "+99890123;extension"
        precondition(row(malformed)?.contact(.call, now: now) == nil)
    }

    static func lifecycle() {
        var item = grant([.location, .history, .battery, .route, .signals, .message], age: 300)
        let original = row(item)!
        precondition(original.status == .stale && original.historyLease(now: now) != nil)
        precondition(original.historyLease(now: now.addingTimeInterval(1000)) == nil)
        precondition(row(item, at: now.addingTimeInterval(1000))?.status == .unavailable)
        precondition(row(item, at: now.addingTimeInterval(4000)) == nil)
        item.policy?.locationPaused = true
        let pause = row(item)!
        precondition(pause.status == .paused && pause.point == nil && pause.historyLease(now: now) == nil)
        precondition(pause.signal?.kind == "help" && !pause.places.isEmpty)
        item.suspended = true
        let hidden = row(item)!
        precondition(hidden.status == .paused && hidden.point == nil && hidden.signal == nil && hidden.places.isEmpty)
        precondition(hidden.contact(.message, now: now) == nil)
        item.suspended = false
        item.policy?.locationPaused = false
        item.version = 4
        precondition(row(item)?.historyLease(now: now) != original.historyLease(now: now))
        item.locationUntil = nil
        item.details?.location = nil
        precondition(row(item)?.historyLease(now: now) == nil)
        item.details?.location = fix(86400)
        precondition(row(item)?.point == nil)
        item.details?.location = fix(0, longitude: 181)
        precondition(row(item)?.point == nil)
        item.details?.location = fix(0, radius: -1)
        precondition(row(item)?.point == nil)
    }

    static func history() {
        let member = row(grant([.location, .history]))!
        let raw = [fix(), fix(3000), fix(86400), fix(5000), fix(3000), fix(-11), fix(86399)]
        precondition(member.samples(raw, hours: 1, now: now).count == 2)
        precondition(member.samples(raw, hours: 8, now: now).count == 3)
        let samples = member.samples(raw, hours: 24, now: now)
        precondition(samples.count == 4 && samples.first?.measuredAt == ms - 86_399_000)
        precondition(samples.allSatisfy { $0.batteryPercent == nil })
        precondition(member.samples(raw, hours: 25, now: now).isEmpty)
        precondition(row(grant([.location]))!.samples(raw, hours: 24, now: now).isEmpty)
        let dense = (0..<1440).map { fix(Double(1439 - $0) * 60) }
        let dots = FamilyLocatorMapTrail.dots(dense)
        precondition(dots.count == 80 && dots.first == dense.first && dots.last == dense.last)
        precondition(dots.allSatisfy { dense.contains($0) })
        precondition(FamilyLocatorMapTrail.dots(samples) == samples)
    }

    static func mapAndPanel() {
        precondition(FamilyLocatorMapBounds.fit([]) == nil)
        let origin = FamilyLocatorMapBounds.fit([.init(fix())])!
        precondition(origin.latitude == 21 && origin.longitude == 39)
        let uncertain = FamilyLocatorMapBounds.fit([.init(fix(0, radius: 4000))])!
        precondition(uncertain.latitudeDelta > origin.latitudeDelta)
        let dateLine = FamilyLocatorMapBounds.fit([.init(fix(0, longitude: 179.9)), .init(fix(0, longitude: -179.9))])!
        precondition(dateLine.longitudeDelta < 1 && abs(dateLine.longitude) > 179)
        precondition(FamilyLocatorMapBounds.fit([.init(fix(0, longitude: 181))]) == nil)
        for height in [221.0, 429, 539, 640, 815, 1024] {
            for large in [true, false] {
                let values = FamilyLocatorMapDetent.allCases.map { $0.height(in: height, largeText: large) }
                precondition(values[0] < values[1] && values[1] < values[2] && values[2] < height)
                precondition(FamilyLocatorMapDetent.middle.target(in: height, largeText: large,
                                                                  translation: 0, predicted: 0) == .middle)
                precondition(FamilyLocatorMapDetent.compact.target(in: height, largeText: large,
                                                                   translation: -1000, predicted: -1040) == .expanded)
            }
        }
    }

    static func main() {
        permissions()
        lifecycle()
        history()
        mapAndPanel()
        print("PASS Locator map · 512 grants, two relatives, contact channels, pause, expiry, history gaps, fitting and panel detents")
    }
}
