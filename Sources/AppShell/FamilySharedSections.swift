import SwiftUI
import MapKit

/// The native Trip Summary layout with read-only values from one invitation.
/// Expansion is local UI state. No journey store or supplier request runs here.
struct FamilySharedSections: View {
    let summary: FamilyTripSummary
    @EnvironmentObject private var settings: AppSettingsStore
    private var language: AppSettingsStore.Language { settings.language }
    private var copy: FamilyObserverCopy { .init(language: language) }

    var body: some View {
        ForEach(summary.urgent) { event in
            FamilyHomeEventRow(event: event, person: summary.member, navigates: false)
                .iumrahCard()
        }
        overview
        if !summary.flights.isEmpty { flights }
        if !summary.hotels.isEmpty { hotels }
        serviceList(.transfers, codes: summary.transfers)
        if let included = summary.guide {
            FamilyTripSummaryCard(title: FamilyRight.guide.title(language), symbol: "person", key: "guide") {
                Label(included ? copy.included : copy.notIncluded,
                      systemImage: included ? "checkmark" : "minus")
                    .font(IumrahType.body)
            }
        }
        serviceList(.extras, codes: summary.extras)
        events(.nextEvents, values: summary.upcoming)
        events(.pastEvents, values: summary.recent)
        if summary.totalCents != nil || !summary.amounts.isEmpty { price }
    }

    @ViewBuilder private var overview: some View {
        let dates = copy.travelDates(summary.item)
        if let status = summary.item.tripStatus, copy.tripStatus(status) != copy.phase(summary.member) {
            Label(copy.tripStatus(status), systemImage: "checkmark.circle")
                .font(IumrahType.body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        if summary.route != nil || dates != nil {
            FamilyTripSummaryCard(title: FamilyRight.route.title(language), symbol: "map",
                                  key: "route", preview: dates, open: true) {
                if let dates {
                    Text(dates).font(IumrahType.body).fixedSize(horizontal: false, vertical: true)
                }
                if let route = summary.route {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                        Text(verbatim: route.origin + " → " + route.destination)
                            .font(IumrahType.sectionTitle)
                            .environment(\.layoutDirection, .leftToRight)
                        Text(copy.summaryReturnAirport + " · " + route.returnOrigin)
                            .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var flights: some View {
        let numbers = summary.flights.compactMap(\.number).joined(separator: " · ")
        return FamilyTripSummaryCard(title: FamilyRight.flights.title(language), symbol: "airplane",
                                     key: "flights", preview: numbers) {
            ForEach(summary.flights.indices, id: \.self) { index in
                if index > 0 { Divider() }
                flight(summary.flights[index])
            }
        }
    }

    private func flight(_ leg: FamilySharedDetails.Flight) -> some View {
        let label = [leg.airline, leg.number].compactMap { $0 }.joined(separator: " · ")
        let direction = leg.direction == "inbound" ? "booking_return_flight" : "booking_outbound_flight"
        return VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            Text(L10n.text(direction, language)).font(IumrahType.body.weight(.semibold))
            if !label.isEmpty { Text(verbatim: label).font(IumrahType.body) }
            if let from = leg.origin, let to = leg.destination {
                Text(verbatim: from + " → " + to).font(IumrahType.cardTitle)
                    .environment(\.layoutDirection, .leftToRight)
            }
            if let departure = FamilyTripSummary.date(leg.departureAt) {
                Text(copy.originFlight + " · " + copy.summaryFlightTime(departure, airport: leg.origin))
            }
            if let arrival = FamilyTripSummary.date(leg.arrivalAt) {
                Text(copy.endFlight + " · " + copy.summaryFlightTime(arrival, airport: leg.destination))
            }
            if let state = copy.summaryFlightState(leg.status), let update = FamilyTripSummary.date(leg.updatedAt) {
                Text(copy.flightData + " · " + state).font(IumrahType.body.weight(.medium))
                Text(copy.updated + " " + copy.summaryTime(update)).foregroundStyle(Color.iumrahMuted)
            }
        }
        .font(IumrahType.secondary.monospacedDigit())
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func city(_ hotel: FamilySharedDetails.Hotel) -> String {
        L10n.text(hotel.city == "makkah" ? "city_makkah" : "city_madinah", language)
    }

    private var hotels: some View {
        let cities = summary.hotels.map { city($0) }.joined(separator: " · ")
        return FamilyTripSummaryCard(title: FamilyRight.hotels.title(language), symbol: "bed.double",
                                     key: "hotels", preview: cities) {
            ForEach(summary.hotels.indices, id: \.self) { index in
                if index > 0 { Divider() }
                let hotel = summary.hotels[index]
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                    Text(verbatim: hotel.name)
                        .font(IumrahType.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Text(city(hotel))
                        if let nights = hotel.nights {
                            Text("·").accessibilityHidden(true)
                            Text(String(nights) + " " + L10n.text("hotel_detail_nights_short", language))
                        }
                    }.font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func serviceList(_ right: FamilyRight, codes: [String]) -> some View {
        let names = codes.compactMap { copy.summaryService($0) }
        if !names.isEmpty {
            FamilyTripSummaryCard(title: right.title(language), symbol: right == .transfers ? "car" : "plus.circle",
                                  key: right.rawValue) {
                ForEach(names.indices, id: \.self) { index in
                    Label(names[index], systemImage: "checkmark")
                        .font(IumrahType.body).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder private func events(_ right: FamilyRight, values: [FamilyHomeEvent]) -> some View {
        if let first = values.first {
            let preview = copy.title(first) + " · " + copy.source(first) + " · " + copy.eventTime(first, zone: first.zone)
            FamilyTripSummaryCard(title: right.title(language),
                                  symbol: right == .nextEvents ? "calendar" : "clock.arrow.circlepath",
                                  key: right.rawValue, preview: preview) {
                ForEach(values) { event in
                    if event.id != first.id { Divider() }
                    FamilyHomeEventRow(event: event, person: nil, navigates: false)
                }
            }
        }
    }

    private var price: some View {
        let title = summary.totalCents == nil ? FamilyRight.breakdown.title(language) : FamilyRight.total.title(language)
        return FamilyTripSummaryCard(title: title, symbol: "banknote", key: "price",
                                     preview: summary.totalCents.map { copy.summaryUSD($0) }) {
            if let total = summary.totalCents {
                Text(copy.summaryUSD(total)).font(IumrahType.sectionTitle.monospacedDigit())
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(summary.amounts.indices, id: \.self) { index in
                let line = summary.amounts[index]
                if let category = FamilyRight(rawValue: line.code) {
                    amount(category.title(language), value: copy.summaryUSD(line.amountCents))
                }
            }
            Text(copy.summaryPriceNote)
                .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func amount(_ caption: String, value: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: IumrahFoundation.Space.sm) {
                Text(caption).fixedSize()
                Spacer(minLength: 0)
                Text(value).fontWeight(.medium).monospacedDigit().fixedSize()
            }
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                Text(caption)
                Text(value).fontWeight(.medium).monospacedDigit()
            }
        }
        .font(IumrahType.body)
        .accessibilityElement(children: .combine)
    }
}

struct FamilyTripSummaryAccess: View {
    let summary: FamilyTripSummary
    @EnvironmentObject private var settings: AppSettingsStore
    private var language: AppSettingsStore.Language { settings.language }

    var body: some View {
        let copy = FamilyObserverCopy(language: language)
        let sharing = FamilySharingCopy(language: language)
        let item = summary.item
        if let point = summary.member.point {
            FamilyTripSummaryCard(title: FamilyRight.location.title(language), symbol: "location", key: "location",
                                  preview: copy.summaryTime(Date(timeIntervalSince1970: point.measuredAt / 1000))) {
                FamilySharedPin(point: point, copy: copy)
            }
        }
        let expiry = item.deadline.map { sharing.validUntil + " " + copy.summaryTime($0) }
        FamilyTripSummaryCard(title: copy.sharedNow, symbol: "eye", key: "rights", preview: expiry) {
            if let expiry {
                Text(expiry).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
            } else if summary.active {
                Text(item.access.duration.title(language)).font(IumrahType.secondary)
            }
            ForEach(FamilyRight.allCases.filter { item.access.allows($0) }, id: \.self) { right in
                Label(right == .sharedTrip ? copy.summaryCompanions : right.title(language), systemImage: "checkmark")
                    .font(IumrahType.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if item.access.locationPaused { Label(sharing.locationPaused, systemImage: "pause.circle") }
        }
    }
}

/// Match the client's Trip Summary disclosure, including the VoiceOver value.
/// Only the disclosure state animates. A scope or revision change replaces the
/// entire component immediately and does not animate old private fields away.
private struct FamilyTripSummaryCard<Details: View>: View {
    let title: String
    let symbol: String
    let key: String
    let preview: String?
    let details: () -> Details
    @State private var expanded: Bool
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(title: String, symbol: String, key: String, preview: String? = nil, open: Bool = false,
         @ViewBuilder details: @escaping () -> Details) {
        self.title = title
        self.symbol = symbol
        self.key = key
        self.preview = preview
        self.details = details
        _expanded = State(initialValue: open)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Button {
                withAnimation(reduceMotion ? nil : IumrahFoundation.Motion.change) { expanded.toggle() }
                IumrahHaptics.selection()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: IumrahFoundation.Space.sm) {
                    Image(systemName: symbol).font(.headline).frame(width: 22).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                        Text(title).font(IumrahType.cardTitle)
                        if !expanded, let preview, !preview.isEmpty {
                            Text(verbatim: preview)
                                .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(IumrahDisclosureCopy.state(expanded, settings.language))
            .accessibilityIdentifier("family.summary." + key)
            if expanded {
                Divider()
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                    details()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity)
            }
        }
        .foregroundStyle(Color.iumrahInk)
        .iumrahCard()
        .privacySensitive()
    }
}

struct FamilySharedPin: View {
    let point: FamilySharedPoint
    let copy: FamilyObserverCopy

    var body: some View {
        let expires = Date(timeIntervalSince1970: point.measuredAt / 1000 + 86_400)
        TimelineView(.explicit([expires])) { _ in
            if point.usable() {
                let coord = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
                let radius = min(240_000, max(850, point.accuracyMeters * 4))
                let region = MKCoordinateRegion(center: coord, latitudinalMeters: radius, longitudinalMeters: radius)
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                    Label(copy.lastFix, systemImage: "location").font(.headline)
                    Map(initialPosition: .region(region), interactionModes: []) {
                        MapCircle(center: coord, radius: max(1, point.accuracyMeters))
                            .foregroundStyle(Color.iumrahJourneyGreen.opacity(0.16))
                        Marker(copy.lastFix, coordinate: coord).tint(Color.iumrahJourneyGreen)
                    }
                    .id(point.measuredAt)
                    .frame(height: 176)
                    .clipShape(RoundedRectangle(cornerRadius: IumrahFoundation.Radius.smallCard, style: .continuous))
                    .accessibilityLabel(copy.lastFix)
                    let date = Date(timeIntervalSince1970: point.measuredAt / 1000)
                    let locale = Locale(identifier: copy.language.localeIdentifier)
                    Text(date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(locale)))
                        .font(IumrahType.secondary)
                    Text("± " + Measurement(value: point.accuracyMeters, unit: UnitLength.meters)
                        .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(locale)))
                        .font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                    if let level = point.batteryPercent {
                        Label(FamilyRight.battery.title(copy.language) + " · " + String(level) + "%", systemImage: "battery.75percent")
                            .font(IumrahType.secondary)
                    }
                }
                .privacySensitive()
            }
        }
    }
}
