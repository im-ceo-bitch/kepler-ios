import SwiftUI

/// A local configurator session for the current user. The caller has already
/// obtained an authorized, sanitized export. No reference to the shared grant
/// or the pilgrim's checkout passes into this navigation stack.
struct FamilyRepeatFlow: View {
    let template: FamilyPackageTemplate

    private struct Run {
        let id = UUID()
        let draft: FamilyRepeatDraft
        let excluded: [String:Set<String>]
    }

    private struct Offer {
        let run: Run
        let journey: JourneyStore
        let at = ContinuousClock.now
    }

    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft: FamilyRepeatDraft
    @State private var airport: Airport?
    @State private var choosingAirport = false
    @State private var run: Run?
    @State private var offer: Offer?
    @State private var stage: FamilyRepeatStage = .flights
    @State private var failure: FamilyRepeatFailure?
    @State private var showFinal = false
    @State private var retryExclusions = [String:Set<String>]()
    @State private var stale = false

    init(template: FamilyPackageTemplate) {
        self.template = template
        _draft = State(initialValue: FamilyRepeatDraft(template: template))
    }

    private var copy: FamilyRepeatCopy { .init(language: settings.language) }
    private var familyCopy: FamilyObserverCopy { .init(language: settings.language) }
    private var locale: Locale { Locale(identifier: settings.language.localeIdentifier) }
    private var invalidAges: Bool { draft.ages.filter { $0 < 2 }.count > draft.adults }
    private var usable: Bool { template.valid && draft.valid() }
    private func t(_ key: String) -> String { L10n.text(key, settings.language) }

    var body: some View {
        NavigationStack {
            if showFinal, let offer {
                FinalPackageView(onBack: { showFinal = false })
                    .environmentObject(offer.journey)
                    .environment(\.smartBookingDone, { dismiss() })
            } else {
                editor
            }
        }
        .task(id: run?.id) {
            guard let attempt = run else { return }
            await calculate(attempt)
        }
        .onChange(of: draft) { _, newValue in
            if run?.draft != newValue { run = nil }
            if offer?.run.draft != newValue { offer = nil }
            retryExclusions = [:]
            failure = nil
            stale = false
        }
    }

    private var editor: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.lg) {
                    if let offer, offer.run.draft == draft {
                        result(offer).id("repeat-review")
                    } else {
                        if let failure { problem(failure).id("repeat-error") }
                        IumrahFoundationSectionTitle(title: copy.title, subtitle: copy.intro)
                        route
                        party
                        hotels
                        services
                    }
                }
                .frame(maxWidth: IumrahDiscoveryLayout.readableWidth)
                .frame(maxWidth: .infinity)
                .padding(IumrahDesign.pagePadding)
                .disabled(run != nil)
            }
            .onChange(of: offer?.run.id) { _, id in
                if id != nil { scroll.scrollTo("repeat-review", anchor: .top) }
            }
            .onChange(of: failure != nil) { _, failed in
                if failed { scroll.scrollTo("repeat-error", anchor: .top) }
            }
        }
        .background(Color.iumrahPageBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { run = nil; dismiss() } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel(t("close"))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { IumrahDiscoveryFooter { footer } }
        .sheet(isPresented: $choosingAirport) {
            AirportPickerView(selection: $airport, fallbackCode: $draft.origin)
        }
        .tint(.primary)
        .privacySensitive()
    }

    private var route: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Text(FamilyRight.route.title(settings.language)).font(IumrahType.cardTitle)
            Button { choosingAirport = true } label: {
                HStack {
                    Image(systemName: "airplane.departure")
                    Text(airport?.city ?? FlightReferenceCatalog.airport(draft.origin)?.city ?? draft.origin)
                    Spacer()
                    Text(draft.origin).font(.headline)
                    FamilyHomeChevron()
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("family.repeat.origin")
            Divider()
            Picker(t("trip_route_picker"), selection: Binding(
                get: { draft.both }, set: { draft.setScope(both: $0) }
            )) {
                Text(JourneyScope.makkahOnly.title(settings.language)).tag(false)
                Text(JourneyScope.makkahAndMadinah.title(settings.language)).tag(true)
            }.pickerStyle(.menu).frame(minHeight: 44)
            if draft.both {
                airportPicker(t("trip_arrival_picker"), code: $draft.arrival)
                airportPicker(copy.returnAirport, code: $draft.returnAirport)
            }
            Divider()
            let tomorrow = FamilyRepeatDraft.add(1, to: .now)
            let horizon = FamilyRepeatDraft.add(365, to: .now)
            DatePicker(t("departure"), selection: Binding(
                get: { draft.departure }, set: { draft.setDeparture($0) }
            ), in: tomorrow...horizon, displayedComponents: .date)
            .environment(\.locale, locale).frame(minHeight: 44)
            let earliest = FamilyRepeatDraft.add(draft.minimumStay, to: draft.departure)
            let latest = FamilyRepeatDraft.add(30, to: draft.departure)
            DatePicker(t("return"), selection: $draft.back, in: earliest...latest, displayedComponents: .date)
                .environment(\.locale, locale).frame(minHeight: 44)
        }.iumrahCard()
    }

    private func airportPicker(_ title: String, code: Binding<String>) -> some View {
        LabeledContent(title) {
            Picker(title, selection: code) {
                ForEach(SaudiArrivalAirport.allCases) { value in
                    Text(value.shortTitle(settings.language) + " · " + value.rawValue).tag(value.rawValue)
                }
            }.labelsHidden().pickerStyle(.menu).frame(minHeight: 44)
        }
    }

    private var party: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Text(t("trip_travelers_title")).font(IumrahType.cardTitle)
            Stepper(t("adults") + " · " + String(draft.adults), value: Binding(
                get: { draft.adults }, set: { draft.adults = $0; draft.adjustRooms() }
            ), in: 1...(6 - draft.ages.count)).frame(minHeight: 44)
            Stepper(t("children") + " · " + String(draft.ages.count), value: Binding(
                get: { draft.ages.count },
                set: { total in
                    if total > draft.ages.count {
                        draft.ages.append(contentsOf: repeatElement(5, count: total - draft.ages.count))
                    } else { draft.ages = Array(draft.ages.prefix(total)) }
                    draft.adjustRooms()
                }
            ), in: 0...(6 - draft.adults)).frame(minHeight: 44)
            ForEach(draft.ages.indices, id: \.self) { i in
                let label = copy.age + " " + String(i + 1)
                LabeledContent(label) {
                    Picker(label, selection: Binding(
                        get: { draft.ages.indices.contains(i) ? draft.ages[i] : 0 },
                        set: { if draft.ages.indices.contains(i) { draft.ages[i] = $0 } }
                    )) {
                        ForEach(0..<12, id: \.self) { age in Text(age == 0 ? "< 1" : String(age)).tag(age) }
                    }.labelsHidden().pickerStyle(.menu).frame(minHeight: 44)
                }
            }
            if invalidAges { Text(copy.infants).font(IumrahType.secondary).foregroundStyle(.red) }
            Divider()
            Stepper(t("rooms") + " · " + String(draft.rooms), value: $draft.rooms,
                    in: draft.minimumRooms...draft.adults).frame(minHeight: 44)
        }.iumrahCard()
    }

    private var hotels: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Text(FamilyRight.hotels.title(settings.language)).font(IumrahType.cardTitle)
            let preferred = template.hotels.filter { $0.city == "makkah" || draft.both }
            if !preferred.isEmpty {
                ForEach(preferred, id: \.city) { hotel in
                    Text(verbatim: t("city_" + hotel.city) + " · " + hotel.name)
                        .font(IumrahType.secondary)
                }
                Toggle(copy.tryHotels, isOn: $draft.preferHotels)
                    .tint(Color.iumrahJourneyGreen).frame(minHeight: 44)
            }
            let label = !preferred.isEmpty && draft.preferHotels ? copy.otherHotels : t("hotel_level")
            LabeledContent(label) {
                Picker(label, selection: $draft.tier) {
                    ForEach(PackageTier.allCases) { value in
                        Text(value.title(settings.language)).tag(value.rawValue)
                    }
                }.labelsHidden().pickerStyle(.menu).frame(minHeight: 44)
            }
            Toggle(copy.mealChoice, isOn: $draft.meals).tint(Color.iumrahJourneyGreen).frame(minHeight: 44)
        }.iumrahCard()
    }

    // Never infer the source package from a newly priced service. These labels
    // are based only on the exported service options and the new quote.
    private var originalServices: [String] {
        var list = template.extras.filter { $0 != "meals" }.compactMap { familyCopy.summaryService($0) }
        if let guide = template.guide {
            list.append(FamilyRight.guide.title(settings.language) + " · " +
                        (guide ? familyCopy.included : familyCopy.notIncluded))
        }
        return list
    }

    private var services: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Text(FamilyRight.transfers.title(settings.language)).font(IumrahType.cardTitle)
            Picker(FamilyRight.transfers.title(settings.language), selection: $draft.vehicle) {
                ForEach(TransferVehicleKind.allCases.filter { $0.passengerCapacity >= draft.party }) { vehicle in
                    Text(vehicle.modelName).tag(vehicle.rawValue)
                }
            }.pickerStyle(.menu).frame(minHeight: 44)
            if draft.both {
                Toggle(familyCopy.summaryTrain, isOn: $draft.train).tint(Color.iumrahJourneyGreen).frame(minHeight: 44)
                if draft.train {
                    Picker(familyCopy.summaryTrain, selection: $draft.business) {
                        Text(t("flight_cabin_economy")).tag(false)
                        Text(t("flight_cabin_business")).tag(true)
                    }.pickerStyle(.segmented)
                }
            }
            if !originalServices.isEmpty {
                Divider()
                Text(familyCopy.templateOriginal).font(IumrahType.body.weight(.medium))
                Text(verbatim: originalServices.joined(separator: " · "))
                    .font(IumrahType.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text(copy.details).font(IumrahType.secondary).foregroundStyle(.secondary)
        }.iumrahCard()
    }

    @ViewBuilder private var footer: some View {
        if run != nil {
            VStack(spacing: IumrahFoundation.Space.xs) {
                HStack {
                    ProgressView()
                    Text(progressTitle).font(IumrahType.body.weight(.medium))
                }.accessibilityElement(children: .combine)
                Button(t("cancel")) { run = nil }.buttonStyle(IumrahSecondaryButtonStyle())
            }
        } else if let offer {
            VStack(spacing: IumrahFoundation.Space.sm) {
                if stale {
                    Text(copy.expired).font(IumrahType.secondary)
                    Button(copy.check) { begin(excluding: offer.run.excluded) }.buttonStyle(IumrahPrimaryButtonStyle())
                } else {
                    Button(copy.review) {
                        guard isFresh(offer) else { stale = true; return }
                        showFinal = true
                        IumrahHaptics.selection()
                    }.buttonStyle(IumrahPrimaryButtonStyle())
                }
            }
            .task(id: offer.run.id) {
                let deadline = offer.at.advanced(by: .seconds(120))
                do { try await ContinuousClock().sleep(until: deadline) } catch { return }
                if !Task.isCancelled { stale = true }
            }
        } else {
            VStack(spacing: IumrahFoundation.Space.xs) {
                if !usable && !invalidAges { Text(copy.invalid).font(IumrahType.secondary) }
                Button(copy.check) { begin(excluding: retryExclusions) }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .disabled(!usable)
                    .accessibilityIdentifier("family.repeat.quote")
            }
        }
    }

    private var progressTitle: String {
        switch stage {
        case .flights: return copy.checking + " · " + FamilyRight.flights.title(settings.language)
        case .hotel(let city): return copy.checking + " · " + t("city_" + city)
        case .quote: return copy.pricing
        }
    }

    private func result(_ offer: Offer) -> some View {
        let journey = offer.journey
        return VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                Text(copy.total).font(IumrahType.body)
                if let quote = journey.quote, !stale && isFresh(offer) {
                    Text(IumrahPackageDisplayPrices.money(quote.totalPackagePrice, currency: quote.currency, language: settings.language))
                        .font(IumrahType.display).monospacedDigit()
                }
                Text(dates(.init(out: journey.trip.departureDate, back: journey.trip.returnDate))).font(IumrahType.secondary)
                Text(t("adults") + " · " + String(journey.trip.adults) + "    " + t("children") + " · " + String(journey.trip.children + journey.trip.infants))
                    .font(IumrahType.secondary)
            }.iumrahCard()
            if let out = journey.selectedOutbound, let back = journey.selectedInbound {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                    Text(FamilyRight.flights.title(settings.language)).font(IumrahType.cardTitle)
                    leg(out, direction: "outbound")
                    Divider()
                    leg(back, direction: "inbound")
                }.iumrahCard()
            }
            ForEach(["makkah","madinah"], id: \.self) { city in
                if let room = journey.localJourneyRooms[city + ":0"] {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                        Text(t("city_" + city)).font(IumrahType.cardTitle)
                        if draft.preferHotels,
                           let old = template.hotels.first(where: { $0.city == city }),
                           FamilyRepeatPolicy.key(old.name) != FamilyRepeatPolicy.key(room.hotel.name) {
                            Label(copy.changed, systemImage: "arrow.triangle.2.circlepath")
                                .font(IumrahType.body.weight(.medium))
                            Text(verbatim: old.name).font(IumrahType.secondary).foregroundStyle(.secondary)
                        }
                        Text(verbatim: room.hotel.name).font(.headline)
                        Text(dates(.init(out: room.checkin, back: room.checkout))).font(IumrahType.secondary)
                        Button(copy.another) {
                            var excluded = offer.run.excluded
                            excluded[city, default: []].insert(room.hotel.id)
                            begin(excluding: excluded)
                        }.buttonStyle(IumrahSecondaryButtonStyle())
                    }.iumrahCard()
                }
            }
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                Text(FamilyRight.extras.title(settings.language)).font(IumrahType.cardTitle)
                if let vehicle = journey.selectedTransferVehicle {
                    Label(vehicle.modelName, systemImage: "car")
                }
                if journey.haramainTrainSelected { Label(familyCopy.summaryTrain, systemImage: "tram") }
                if journey.localJourneyRooms.values.contains(where: { $0.meals?.dinner == true }) {
                    Label(familyCopy.meals, systemImage: "fork.knife")
                }
                if let price = journey.quote?.tripSummary {
                    quotedServices(price)
                }
                Text(copy.details).font(IumrahType.secondary).foregroundStyle(.secondary)
            }.iumrahCard()
            Button(copy.edit) { reset() }.buttonStyle(IumrahSecondaryButtonStyle())
        }
    }

    @ViewBuilder private func quotedServices(_ price: TripSummaryPublicPrice) -> some View {
        let codes = Set(price.components.map(\.code))
        let extraMap = ["visa": "visa", "esim": "esim",
                        "ziyaratMakkah": "ziyarat_makkah", "ziyaratMadinah": "ziyarat_madinah"]
        let included = extraMap.keys.sorted().filter { codes.contains(extraMap[$0] ?? "") }
        let missing = template.extras.filter { extraMap[$0] != nil && !included.contains($0) }
        if codes.contains("accompaniment") {
            Label(FamilyRight.guide.title(settings.language), systemImage: "person")
        }
        ForEach(included, id: \.self) { code in
            if let label = familyCopy.summaryService(code) { Label(label, systemImage: "checkmark") }
        }
        if !missing.isEmpty || (template.guide == true && !codes.contains("accompaniment")) {
            Divider()
            Text(familyCopy.templateChanged).font(IumrahType.body.weight(.semibold))
            if template.guide == true && !codes.contains("accompaniment") {
                Label(FamilyRight.guide.title(settings.language), systemImage: "minus")
            }
            ForEach(missing, id: \.self) { code in
                if let label = familyCopy.summaryService(code) { Label(label, systemImage: "minus") }
            }
        }
    }

    private func leg(_ value: FlightOffer, direction: String) -> some View {
        let old = template.flights.first { $0.direction == direction }
        return VStack(alignment: .leading, spacing: 4) {
            if FamilyRepeatPolicy.preference(old, number: value.flightNumber, airline: value.airline) > 0 {
                Label(copy.changed, systemImage: "arrow.triangle.2.circlepath").font(IumrahType.secondary)
            }
            Text(verbatim: value.origin + " → " + value.destination)
                .environment(\.layoutDirection, .leftToRight).font(.headline)
            Text(verbatim: value.airline + " · " + value.flightNumber).font(IumrahType.body)
        }
    }

    private func dates(_ selected: FamilyRepeatDates) -> String {
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(locale)
        return selected.out.formatted(style) + " – " + selected.back.formatted(style)
    }

    private func problem(_ issue: FamilyRepeatFailure) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            switch issue {
            case .invalid: Text(copy.invalid)
            case .network: Text(copy.network)
            case .pricing: Text(copy.unpriced)
            case .hotel(let city): Text(t("city_" + city) + " · " + copy.noHotel)
            case .noFlights(let alternatives):
                Text(copy.noFlight)
                if !alternatives.isEmpty {
                    Text(copy.nearby).font(.headline)
                    ForEach(alternatives, id: \.self) { pair in
                        Button(dates(pair)) {
                            draft.departure = pair.out
                            draft.back = pair.back
                            begin()
                        }.buttonStyle(IumrahSecondaryButtonStyle())
                    }
                }
            }
        }.font(IumrahType.body).iumrahCard().accessibilityIdentifier("family.repeat.unavailable")
    }

    private func isFresh(_ offer: Offer) -> Bool {
        offer.run.draft == draft && offer.at.duration(to: .now) < .seconds(120) &&
            SmartConfiguratorStore.validReview(offer.journey)
    }

    private func reset() {
        run = nil
        offer = nil
        failure = nil
        stale = false
        retryExclusions = [:]
    }

    private func begin(excluding: [String:Set<String>] = [:]) {
        guard run == nil, usable else { return }
        reset()
        stage = .flights
        retryExclusions = excluding
        run = Run(draft: draft, excluded: excluding)
        IumrahHaptics.selection()
    }

    @MainActor private func calculate(_ attempt: Run) async {
        do {
            let journey = try await FamilyRepeatBuilder.build(attempt.draft, from: template,
                                                              excluding: attempt.excluded) { progress in
                if run?.id == attempt.id { stage = progress }
            }
            guard !Task.isCancelled, run?.id == attempt.id, draft == attempt.draft else { return }
            withAnimation(reduceMotion ? nil : IumrahFoundation.Motion.change) {
                offer = Offer(run: attempt, journey: journey)
                run = nil
            }
            IumrahHaptics.success()
        } catch {
            guard !Task.isCancelled, run?.id == attempt.id else { return }
            failure = error as? FamilyRepeatFailure ?? .network
            run = nil
            IumrahHaptics.error()
        }
    }
}
