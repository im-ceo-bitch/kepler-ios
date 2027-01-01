import Foundation

extension FamilyObserverCopy {
    func name(_ person: FamilyHomePerson) -> String {
        person.item.sender.isEmpty ? sharedTrip : person.item.sender
    }

    func title(_ event: FamilyHomeEvent) -> String {
        switch event.kind {
        case .departure: return originFlight
        case .arrival: return endFlight
        case .checkIn: return checkInTime
        case .checkOut: return checkOutTime
        case .transfer: return FamilyRight.transfers.title(language)
        case .departed: return tookOff
        case .landed: return flightLanded
        case .scheduleChanged: return plansChanged
        case .arrived: return arrivedMessage
        case .ok: return okMessage
        case .help: return helpMessage
        case .nearby:
            switch event.leg {
            case "hotel": return nearHotel
            case "airport": return nearAirport
            default: return nearCity
            }
        }
    }

    func source(_ event: FamilyHomeEvent) -> String {
        switch event.source {
        case .schedule: return scheduleOnly
        case .change: return newPlan
        case .carrier: return flightData
        case .personal: return personalMessage
        case .device: return phoneReading
        }
    }

    func phase(_ person: FamilyHomePerson) -> String {
        switch person.phase {
        case .shared: return sharedTrip
        case .preparation: return gettingReady
        case .outbound: return airborne
        case .returning: return returningHome
        case .umrah: return duringTrip
        case .paused: return FamilySharingCopy(language: language).paused
        case .completed: return FamilySharingCopy(language: language).finished
        }
    }

    func progress(_ person: FamilyHomePerson) -> String? {
        if let days = person.countdown { return daysLeft + " · " + String(days) }
        if let day = person.day { return dayNumber + " " + String(day) }
        return nil
    }

    func homeSummary(_ snapshot: FamilyHomeSnapshot) -> String? {
        if let event = snapshot.help.first, let person = snapshot.person(id: event.personID) {
            return name(person) + " · «" + helpMessage + "»"
        }
        if snapshot.people.count == 1, let person = snapshot.people.first {
            return [phase(person), progress(person)].compactMap { $0 }.joined(separator: " · ")
        }
        if !snapshot.people.isEmpty {
            return peopleTitle + " · " + String(snapshot.people.count) + "     " + activeTrips + " · " + String(snapshot.trips.count)
        }
        if !snapshot.pending.isEmpty { return waiting }
        if !snapshot.completed.isEmpty { return pastTrips + " · " + String(snapshot.completed.count) }
        return nil
    }

    func eventContext(_ event: FamilyHomeEvent) -> String {
        var place = event.place
        if place == "makkah" { place = L10n.text("city_makkah", language) }
        if place == "madinah" { place = L10n.text("city_madinah", language) }
        return [event.leg == "inbound" ? returningHome : nil, event.flightNumber, place]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func eventTime(_ event: FamilyHomeEvent, zone: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated).hour().minute().timeZone(.specificName(.short))
        style.timeZone = zone
        style.locale = Locale(identifier: language.localeIdentifier)
        return event.at.formatted(style)
    }
}

extension FamilyHomeEvent {
    var symbol: String {
        switch kind {
        case .departure, .departed: return "airplane.departure"
        case .arrival, .landed: return "airplane.arrival"
        case .checkIn, .checkOut: return "bed.double"
        case .transfer: return "car"
        case .scheduleChanged: return "calendar.badge.clock"
        case .arrived: return "mappin.and.ellipse"
        case .ok: return "checkmark.bubble"
        case .help: return "exclamationmark.bubble.fill"
        case .nearby: return "location.circle.fill"
        }
    }
}
