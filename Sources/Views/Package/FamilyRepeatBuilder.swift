import Foundation

enum FamilyRepeatStage: Equatable {
    case flights, hotel(String), quote
}

enum FamilyRepeatFailure: Error {
    case invalid, noFlights([FamilyRepeatDates]), network, hotel(String), pricing
}

/// Each attempt owns an empty JourneyStore. No shared bookings, credentials,
/// previous quote proofs or current pilgrim draft are available to the builder.
@MainActor
enum FamilyRepeatBuilder {
    typealias Progress = (FamilyRepeatStage) -> Void

    static func build(_ draft: FamilyRepeatDraft, from template: FamilyPackageTemplate,
                      excluding: [String:Set<String>], progress: Progress) async throws -> JourneyStore {
        guard template.valid, draft.valid(), let tier = PackageTier(rawValue: draft.tier),
              let first = SaudiArrivalAirport(rawValue: draft.arrival),
              let last = SaudiArrivalAirport(rawValue: draft.returnAirport),
              let vehicle = TransferVehicleKind(rawValue: draft.vehicle),
              vehicle.passengerCapacity >= draft.party else { throw FamilyRepeatFailure.invalid }
        var preferences = SmartConfiguratorPreferences()
        preferences.origin = draft.origin
        preferences.scope = draft.both ? .makkahAndMadinah : .makkahOnly
        preferences.firstCity = first
        preferences.tier = tier
        preferences.adults = draft.adults
        preferences.childAges = draft.ages
        var trip = preferences.draft(out: draft.departure, back: draft.back)
        trip.rooms = draft.rooms
        trip.selectedReturnAirport = last
        progress(.flights)
        let journey = try await flights(trip, draft: draft, template: template)
        try Task.checkCancellation()
        guard let out = journey.selectedOutbound, let back = journey.selectedInbound,
              matches(out, back, draft: draft) else { throw FamilyRepeatFailure.noFlights([]) }
        let iso = ISO8601DateFormatter()
        journey.localJourneyFlights = [out, back].map { flight in
            LocalJourneyFlight(id: flight.id, origin: flight.origin, destination: flight.destination,
                airline: flight.airline, flightNumber: flight.flightNumber, airlineCode: flight.airlineCode ?? "",
                durationMinutes: flight.durationMinutes, stops: flight.stops,
                departureAt: iso.string(from: flight.departureAt), arrivalAt: iso.string(from: flight.arrivalAt),
                displayedPrice: nil)
        }
        journey.tripSummaryChildAges = draft.ages
        let windows = TripStayPlanner.windows(for: journey.trip)
        var stays = [("makkah", windows.makkah)]
        if let other = windows.madinah { stays.append(("madinah", other)) }
        guard stays.count == (draft.both ? 2 : 1) else { throw FamilyRepeatFailure.invalid }
        let selector = SmartConfiguratorStore()
        for (city, window) in stays.sorted(by: { $0.1.checkIn < $1.1.checkIn }) {
            try Task.checkCancellation()
            progress(.hotel(city))
            let requested = draft.preferHotels ? template.hotels.first { $0.city == city }?.name : nil
            do {
                let options = try await selector.selectRooms(city: city, window: window, p: preferences,
                    count: draft.rooms, excluding: excluding[city] ?? [], preferredName: requested, forceRefresh: true)
                try Task.checkCancellation()
                for (id, var room) in options {
                    if draft.meals {
                        room.meals = HotelMealChoices(breakfast: true, lunch: city == "makkah", dinner: true)
                    }
                    journey.localJourneyRooms[id] = room
                }
            } catch {
                try Task.checkCancellation()
                if error.localizedDescription == "SMART_HOTEL_NETWORK_UNAVAILABLE" || NuiteeHotelService.isRateLimited(error) { throw FamilyRepeatFailure.network }
                throw FamilyRepeatFailure.hotel(city)
            }
        }
        guard journey.localRoomsComplete else { throw FamilyRepeatFailure.pricing }
        journey.chooseTransferVehicle(vehicle)
        journey.setHaramainTrainSelected(draft.train)
        if draft.train { journey.setHaramainFareClass(draft.business ? .business : .economy) }
        journey.confirmTransferSelection()
        try Task.checkCancellation()
        progress(.quote)
        // The same engine as checkout re-resolves flights and supplier room
        // offers. Never show a discovery fare as a total or reuse an old amount.
        await journey.buildConfiguratorQuote(forceRefresh: true)
        try Task.checkCancellation()
        guard SmartConfiguratorStore.validReview(journey),
              let resolvedOut = journey.selectedOutbound, let resolvedBack = journey.selectedInbound,
              matches(resolvedOut, resolvedBack, draft: draft),
              resolvedOut.arrivalAt == out.arrivalAt,
              journey.trip.originCode == draft.origin,
              journey.trip.rooms == draft.rooms, journey.trip.adults == draft.adults,
              journey.tripSummaryChildAges == draft.ages else { throw FamilyRepeatFailure.pricing }
        return journey
    }

    private static func matches(_ out: FlightOffer, _ back: FlightOffer, draft: FamilyRepeatDraft) -> Bool {
        func local(_ value: Date, at code: String, fallback: TimeZone) -> String {
            IumrahDiscoveryPolicy.dayKey(value, timeZone: FlightReferenceCatalog.timeZone(for: code) ?? fallback)
        }
        guard let saudi = TimeZone(identifier: "Asia/Riyadh") ?? TimeZone(secondsFromGMT: 10800) else { return false }
        let arrivalDay = local(out.arrivalAt, at: draft.arrival, fallback: saudi)
        guard let arrival = IumrahDiscoveryPolicy.date(arrivalDay, timeZone: .current),
              (draft.minimumStay...30).contains(FamilyRepeatDraft.distance(arrival, draft.back)) else { return false }
        return out.isVerifiedForBooking && back.isVerifiedForBooking &&
            out.origin == draft.origin && out.destination == draft.arrival &&
            back.origin == draft.returnAirport && back.destination == draft.origin &&
            out.departureAt > Date.now && out.departureAt < out.arrivalAt &&
            back.departureAt > out.arrivalAt && back.departureAt < back.arrivalAt &&
            local(out.departureAt, at: out.origin, fallback: .current) == IumrahDiscoveryPolicy.dayKey(draft.departure, timeZone: .current) &&
            local(back.departureAt, at: back.origin, fallback: saudi) == IumrahDiscoveryPolicy.dayKey(draft.back, timeZone: .current)
    }

    private static func flights(_ trip: TripDraft, draft: FamilyRepeatDraft,
                                template: FamilyPackageTemplate) async throws -> JourneyStore {
        let service = CuratedFlightRecommendationService.shared
        let from = max(FamilyRepeatDraft.add(-21, to: draft.departure), FamilyRepeatDraft.calendar.startOfDay(for: .now))
        let rows = try await service.load(trip: trip, from: from, days: draft.days + 43, force: true)
        try Task.checkCancellation()
        let pairs = FamilyRepeatPolicy.pairs(rows, draft: draft, template: template)
        let nearby = FamilyRepeatPolicy.alternatives(pairs, draft: draft)
        for candidate in pairs where draft.matches(candidate.dates) {
            try Task.checkCancellation()
            let selection: CuratedPublishedFlightSelection
            if let back = candidate.backID {
                selection = .init(outboundID: candidate.outID, returnID: back)
            } else {
                selection = .init(completeID: candidate.outID)
            }
            do {
                let pair = try await service.resolvePublishedSelection(trip: trip, selection: selection)
                guard pair.outbound.stops == 0, pair.inbound.stops == 0,
                      matches(pair.outbound, pair.inbound, draft: draft) else { continue }
                let journey = JourneyStore()
                journey.usesLocalJourney = true
                journey.trip = trip
                journey.packageFlightPath = .publishedDirect
                journey.selectedPublishedCompleteID = selection.completeID
                journey.selectedPublishedOutboundID = selection.outboundID
                journey.selectedPublishedReturnID = selection.returnID
                journey.chooseOutboundFlight(pair.outbound)
                journey.chooseInboundFlight(pair.inbound)
                return journey
            } catch let error as APIError {
                switch error {
                case .server(let status, _) where [400, 404, 409, 422].contains(status): continue
                case .status(let status) where [400, 404, 409, 422].contains(status): continue
                default: throw error
                }
            }
        }
        // The current Data provider does not support party pricing with
        // children. Never substitute adult rates for children or infants.
        if draft.ages.isEmpty {
            try Task.checkCancellation()
            if let data = try await dataFlights(trip, draft: draft, template: template) { return data }
        }
        throw FamilyRepeatFailure.noFlights(nearby)
    }

    private static func dataFlights(_ trip: TripDraft, draft: FamilyRepeatDraft,
                                    template: FamilyPackageTemplate) async throws -> JourneyStore? {
        func offers(_ from: String, _ to: String, _ date: Date, _ direction: String) async throws -> [FlightDiscoveryOffer] {
            let day = IumrahDiscoveryPolicy.dayKey(date, timeZone: .current)
            let result = try await AviasalesFlightDiscoveryService().offers(
                origin: from, destination: to, departure: day, forceRefresh: true)
            try Task.checkCancellation()
            guard result.currency.uppercased() == "USD" else { throw FamilyRepeatFailure.pricing }
            let preference = template.flights.first { $0.direction == direction }
            func rank(_ offer: FlightDiscoveryOffer) -> Int {
                offer.transfers * 10 + FamilyRepeatPolicy.preference(preference,
                    number: offer.airlineCode + offer.flightNumber, airline: offer.airlineName)
            }
            return result.offers.filter {
                !$0.isRoundTrip && $0.origin == from && $0.destination == to &&
                $0.departureAt.hasPrefix(day) && $0.price.isFinite && $0.price > 0 &&
                $0.durationMinutes > 0 && (0...3).contains($0.transfers)
            }.sorted { rank($0) < rank($1) }
        }
        let flights = try await offers(draft.origin, draft.arrival, draft.departure, "outbound")
        guard !flights.isEmpty else { return nil }
        let returns = try await offers(draft.returnAirport, draft.origin, draft.back, "inbound")
        guard !returns.isEmpty else { return nil }
        let journey = JourneyStore()
        journey.usesLocalJourney = true
        journey.trip = trip
        for out in flights {
            journey.stageAviasalesOffer(out, kind: .outbound)
            for back in returns {
                try Task.checkCancellation()
                journey.stageAviasalesOffer(back, kind: .inbound)
                guard let pair = journey.makeAviasalesFlightPair(), let inbound = pair.inbound,
                      matches(pair.outbound, inbound, draft: draft) else { continue }
                for (offer, kind) in [(out, StagedUmrahFlightKind.outbound), (back, StagedUmrahFlightKind.inbound)] {
                    journey.stageUmrahFlight(.init(id: offer.id, kind: kind, origin: offer.origin,
                        destination: offer.destination, airline: offer.airlineName,
                        flightNumber: offer.airlineCode + " " + offer.flightNumber, departureAt: offer.departureAt,
                        returnAt: nil, returnAirline: nil, returnFlightNumber: nil, source: "Aviasales"))
                }
                journey.chooseOutboundFlight(pair.outbound)
                journey.chooseInboundFlight(inbound)
                return journey
            }
        }
        return nil
    }
}
