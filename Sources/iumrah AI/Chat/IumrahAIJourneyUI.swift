#if IUMRAH_AI_PILOT
import SwiftUI

extension IumrahAICopy {
    private var planLocale: Locale { Locale(identifier: language.localeIdentifier) }

    func journeyAirport(_ code: String) -> String {
        switch code {
        case "TAS": return tasCity
        case "SKD": return skdCity
        case "BHK": return bhkCity
        case "UGC": return ugcCity
        case "NMA": return nmaCity
        case "FEG": return fegCity
        case "NCU": return ncuCity
        case "TMJ": return tmjCity
        case "KSQ": return ksqCity
        case "AZN": return aznCity
        case "NAV": return navCity
        default: return code
        }
    }

    func amenityName(_ amenity: AIJourneyAmenity) -> String {
        switch amenity {
        case .wifi: return "Wi-Fi"
        case .parking: return planParking
        case .shuttle: return planShuttle
        }
    }

    func journeyRoute(_ route: AIJourneyRoute) -> String {
        let arrow = language == .arabic ? " ← " : " → "
        switch route {
        case .makkah: return makkahName
        case .makkahFirst: return makkahName + arrow + madinahName
        case .madinahFirst: return madinahName + arrow + makkahName
        }
    }

    func dateLabel(_ day: String) -> String {
        guard let value = AIJourneyDays.date(day) else { return day }
        let style = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: planLocale,
                                     calendar: AIJourneyDays.calendar, timeZone: AIJourneyDays.calendar.timeZone)
        return value.formatted(style)
    }

    func priceTime(_ time: Date) -> String {
        let style = Date.FormatStyle(date: .abbreviated, time: .standard, locale: planLocale,
                                     calendar: Calendar(identifier: .gregorian), timeZone: .autoupdatingCurrent)
        return time.formatted(style) + " " + (TimeZone.autoupdatingCurrent.abbreviation(for: time) ?? "")
    }

    func amountLabel(_ cents: Int) -> String {
        let value = Decimal(cents) / 100
        return value.formatted(.currency(code: "USD").precision(.fractionLength(cents % 100 == 0 ? 0 : 2))
            .locale(planLocale))
    }

    func requestTitle(_ query: AIJourneyQuery) -> String {
        let dates = dateLabel(query.start) + " – " + dateLabel(query.end)
        var parts = [query.origin, journeyRoute(query.route), dates,
                     adults + " " + String(query.adults)]
        if query.children > 0 { parts.append(children + " " + String(query.children)) }
        if query.infants > 0 { parts.append(infants + " " + String(query.infants)) }
        parts.append(rooms + " " + String(query.rooms))
        if let n = query.medinaNights { parts.append(madinahNights + " " + String(n)) }
        if query.direct { parts.append(directOnly) }
        if query.train == true { parts.append(train) }
        if let usd = query.budgetUsd {
            parts.append((query.budgetScope == .person ? perPersonBudget : budget) + " " + String(usd))
        }
        if let item = query.amenity { parts.append(amenityName(item)) }
        if let name = query.hotelName { parts.append(name) }
        if let stars = query.minStars { parts.append("≥ " + String(stars) + " ★") }
        if let meters = query.maxWalkMeters { parts.append(walkLimit + " " + String(meters)) }
        if query.needsAccessibleRoom == true { parts.append(accessibleRoom) }
        return parts.joined(separator: " · ")
    }
}

@MainActor
struct AIJourneySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @State private var editor: AIJourneyEditor
    @State private var editingDay: Leg?
    @State private var pendingDay = Date()
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var typingBudget: Bool
    let copy: IumrahAICopy
    let available: Bool
    let notice: String?
    let submit: (AIJourneyQuery) -> Bool
    private enum Leg { case out, back }
    private let calendar = AIJourneyDays.calendar

    init(editor: AIJourneyEditor, copy: IumrahAICopy, available: Bool, notice: String?, submit: @escaping (AIJourneyQuery) -> Bool) {
        _editor = State(initialValue: editor)
        self.copy = copy
        self.available = available
        self.notice = notice
        self.submit = submit
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(copy.departureAirport, selection: $editor.origin) {
                        Text(copy.choose).tag("")
                        ForEach(AIJourneyQuery.origins, id: \.self) { airport in
                            let city = copy.journeyAirport(airport)
                            Text(verbatim: city + " · " + airport).tag(airport)
                        }
                    }
                    .accessibilityIdentifier("iumrah.ai.plan.origin")
                    Picker(copy.routePlan, selection: $editor.route) {
                        ForEach(AIJourneyRoute.allCases, id: \.self) { route in
                            Text(copy.journeyRoute(route)).tag(route)
                        }
                    }
                    .accessibilityIdentifier("iumrah.ai.plan.route")
                    day(.out, copy.outward, editor.start)
                    day(.back, copy.homeward, editor.end)
                    if editor.route != .makkah {
                        stepper(copy.madinahNights, $editor.medinaNights, 1...29, "nights")
                    }
                } footer: {
                    if let n = editor.nights, editor.route == .makkah || editor.medinaNights < n,
                       let start = editor.start, AIJourneyDays.day(start) > AIJourneyDays.day(Date()) {
                        Text(copy.nights + " · " + String(n))
                    } else if let n = editor.nights, editor.route != .makkah, editor.medinaNights >= n {
                        Label(copy.makkahMinimum, systemImage: "exclamationmark.circle")
                    } else { Text(copy.dateLimit) }
                }
                Section {
                    stepper(copy.adults, $editor.adults, 1...9, "adults")
                    stepper(copy.children, $editor.children, 0...8, "children")
                    stepper(copy.infants, $editor.infants, 0...8, "infants")
                    stepper(copy.rooms, $editor.rooms, 1...9, "rooms")
                } header: { Text(copy.party) } footer: {
                    if !editor.validParty {
                        Label(copy.partyLimit, systemImage: "exclamationmark.circle")
                    }
                }
                Section {
                    Toggle(copy.directOnly, isOn: $editor.direct)
                        .accessibilityIdentifier("iumrah.ai.plan.direct")
                    if editor.route != .makkah {
                        Toggle(copy.train, isOn: $editor.train)
                            .accessibilityIdentifier("iumrah.ai.plan.train")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        let title = editor.budgetScope == .person ? copy.perPersonBudget : copy.budget
                        Text(title).font(.subheadline.weight(.medium))
                        if typeSize.isAccessibilitySize {
                            budgetMenu(title).pickerStyle(.menu)
                        } else {
                            budgetMenu(title).pickerStyle(.segmented)
                        }
                        TextField(copy.optional, text: $editor.budget)
                            .font(.system(size: 18)).keyboardType(.numberPad).focused($typingBudget)
                            .accessibilityLabel(title)
                            .accessibilityIdentifier("iumrah.ai.plan.budget")
                        if !editor.validBudget { Text(copy.budgetRange).font(.footnote) }
                    }.padding(.vertical, 6)
                    Picker(copy.tripCategory, selection: $editor.minStars) {
                        Text(copy.tripAny).tag(Int?.none)
                        ForEach(1...5, id: \.self) { stars in
                            Text("≥ " + String(stars) + " ★").tag(Optional(stars))
                        }
                    }.accessibilityIdentifier("iumrah.ai.plan.stars")
                    Picker(copy.tripAmenity, selection: $editor.amenity) {
                        Text(copy.tripAny).tag(AIJourneyAmenity?.none)
                        ForEach([AIJourneyAmenity.wifi, .parking, .shuttle], id: \.self) { item in
                            Text(copy.amenityName(item)).tag(Optional(item))
                        }
                    }.accessibilityIdentifier("iumrah.ai.plan.amenity")
                    TextField(copy.tripName, text: Binding(
                        get: { editor.hotelName ?? "" },
                        set: { editor.hotelName = $0.isEmpty ? nil : $0 }))
                        .font(.system(size: 18)).accessibilityIdentifier("iumrah.ai.plan.name")
                    if !AIJourneyQuery.validHotelName(editor.hotelName) {
                        Text(copy.tripInvalidName).font(.footnote).foregroundStyle(.secondary)
                    }
                    if editor.maxWalkMeters != nil || editor.needsAccessibleRoom { restrictions }
                } footer: { Text(copy.noBooking) }
            }
            .scrollContentBackground(.hidden)
            .background(Color.iumrahPageBackground)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(copy.journey)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(copy.cancelPlan) { dismiss() }
                        .accessibilityIdentifier("iumrah.ai.plan.cancel")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(copy.doneLabel) { typingBudget = false }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 4) {
                    if let notice, notice == "history_full" || notice == "travel_dates" {
                        Text(copy.error(notice)).font(.footnote).foregroundStyle(.secondary)
                    }
                    Button(available ? copy.sendJourney : copy.noNetwork) {
                        guard available, let query = editor.query(on: Date()), submit(query) else { return }
                        dismiss()
                    }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .disabled(!available || editingDay != nil || editor.query(on: Date()) == nil)
                    .accessibilityIdentifier("iumrah.ai.plan.submit")
                }
                .padding(.horizontal, 18).padding(.vertical, 10).frame(maxWidth: 600)
                .frame(maxWidth: .infinity).background(Color.iumrahPageBackground)
            }
            .sensoryFeedback(.selection, trigger: editor.route)
            .environment(\.locale, Locale(identifier: copy.language.localeIdentifier))
            .environment(\.calendar, calendar)
            .environment(\.timeZone, calendar.timeZone)
        }
        .opacity(phase == .active ? 1 : 0)
        .privacySensitive()
    }

    private func budgetMenu(_ title: String) -> some View {
        Picker(title, selection: $editor.budgetScope) {
            Text(copy.scopeGroup).tag(AIJourneyBudget.group)
            Text(copy.scopePerson).tag(AIJourneyBudget.person)
        }
    }

    private var restrictions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(copy.keepFilters).font(.subheadline.weight(.medium))
            if let meters = editor.maxWalkMeters {
                filter(copy.walkLimit + " " + String(meters)) { editor.maxWalkMeters = nil }
            }
            if editor.needsAccessibleRoom { filter(copy.accessibleRoom) { editor.needsAccessibleRoom = false } }
        }
    }

    private func filter(_ name: String, remove: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: name)
            Spacer()
            Button(action: remove) {
                Image(systemName: "xmark.circle").frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(copy.remove + " " + name)
        }
    }

    private func stepper(_ label: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, _ key: String) -> some View {
        Stepper(value: value, in: range) {
            Text(label + " · " + String(value.wrappedValue)).monospacedDigit()
        }
        .accessibilityLabel(label)
        .accessibilityValue(String(value.wrappedValue))
        .accessibilityIdentifier("iumrah.ai.plan." + key)
    }

    private func range(_ leg: Leg) -> ClosedRange<Date> {
        let today = calendar.startOfDay(for: Date())
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let last = AIJourneyDays.date("2099-12-31") ?? tomorrow
        if leg == .out {
            let latest = calendar.date(byAdding: .day, value: editor.route == .makkah ? -1 : -2, to: last) ?? last
            return min(tomorrow, latest)...latest
        }
        let departure = max(tomorrow, editor.start ?? tomorrow)
        let firstReturn = calendar.date(byAdding: .day, value: editor.route == .makkah ? 1 : 2, to: departure) ?? departure
        let lastReturn = calendar.date(byAdding: .day, value: 30, to: departure) ?? departure
        return min(firstReturn, last)...min(lastReturn, last)
    }

    @ViewBuilder private func day(_ leg: Leg, _ title: String, _ current: Date?) -> some View {
        let bounds = range(leg)
        let key = leg == .out ? "out" : "back"
        Button {
            typingBudget = false
            pendingDay = min(bounds.upperBound, max(bounds.lowerBound, current ?? bounds.lowerBound))
            withAnimation(reduce ? nil : .easeOut(duration: 0.18)) {
                editingDay = editingDay == leg ? nil : leg
            }
        } label: {
            LabeledContent(title) {
                Text(current.map { copy.dateLabel(AIJourneyDays.day($0)) } ?? copy.choose)
                    .multilineTextAlignment(.trailing)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(leg == .back && editor.start == nil)
        .accessibilityIdentifier("iumrah.ai.plan." + key)
        if editingDay == leg {
            VStack(spacing: 4) {
                DatePicker(title, selection: $pendingDay, in: bounds, displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden()
                    .onChange(of: bounds) { _, changed in
                        pendingDay = min(changed.upperBound, max(changed.lowerBound, pendingDay))
                    }
                Button(copy.choose + " · " + copy.dateLabel(AIJourneyDays.day(pendingDay))) {
                    if leg == .out {
                        editor.start = pendingDay
                        if let duration = editor.requestedDays, editor.end == nil {
                            editor.end = calendar.date(byAdding: .day, value: duration - 1, to: pendingDay)
                        }
                    } else { editor.end = pendingDay }
                    withAnimation(reduce ? nil : .easeOut(duration: 0.18)) { editingDay = nil }
                }
                .font(.headline).frame(minHeight: 44).buttonStyle(.borderless)
                .disabled(!bounds.contains(pendingDay))
                .accessibilityIdentifier("iumrah.ai.plan." + key + ".accept")
            }
        }
    }
}

/// Each result retains its original query and price window. There is no booking
/// control on an estimate. One scheduled invalidation per expiry replaces polling.
struct AIJourneySummary: View {
    let result: AIJourneyResult
    let copy: IumrahAICopy
    let enabled: Bool
    let edit: () -> Void
    var earlier = false
    @Environment(\.scenePhase) private var phase
    @State private var sources = false

    private var expiry: Int? { result.cutoff }
    private var source: String { result.source == .pilot ? "Kepler · " + copy.testData : "Kepler" }
    private var deadlines: [Date] {
        let now = Date()
        guard let expiry else { return [now] }
        let cutoff = Date(timeIntervalSince1970: Double(expiry))
        return cutoff > now ? [now, cutoff] : [now]
    }

    var body: some View {
        TimelineView(.explicit(deadlines)) { time in
            let expired = result.expired(at: max(Date(), time.date))
            VStack(alignment: .leading, spacing: 14) {
                if !result.offers.isEmpty {
                    ForEach(result.offers) { item in
                        offer(item, expired: expired)
                    }
                    DisclosureGroup(isExpanded: $sources) {
                        VStack(alignment: .leading, spacing: 6) {
                            stamp(copy.updated, result.observedAt)
                            if let expiry { stamp(copy.priceThrough, expiry) }
                            Text(copy.noBooking)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .font(.footnote).foregroundStyle(.secondary)
                    } label: {
                        Label(source, systemImage: "clock").font(.subheadline.weight(.medium)).frame(minHeight: 44)
                    }.tint(.secondary)
                }
                if !earlier {
                    Button(action: edit) {
                        Label(expired ? copy.recheck : copy.editJourney,
                              systemImage: expired ? "arrow.clockwise" : "slider.horizontal.3")
                            .font(.callout.weight(.semibold)).frame(minHeight: 44)
                            .padding(.horizontal, 16).padding(.vertical, 4)
                            .background(Color.iumrahRaisedBackground, in: Capsule())
                    }
                    .buttonStyle(.plain).disabled(!enabled)
                    .accessibilityIdentifier("iumrah.ai.plan.edit")
                }
            }
            .accessibilityIdentifier("iumrah.ai.plan.result." + result.status.rawValue)
        }
        .allowsHitTesting(phase == .active)
    }

    private func stamp(_ label: String, _ seconds: Int) -> some View {
        let time = Date(timeIntervalSince1970: TimeInterval(seconds))
        return Text(label + " · " + copy.priceTime(time))
    }

    private func offer(_ item: AIJourneyOffer, expired: Bool) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(copy.journeyRoute(item.route)).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 10) {
                flight(copy.outward, item.origin, item.destination, item.start, item.outbound)
                flight(copy.homeward, item.returnOrigin, item.origin, item.end, item.inbound)
                Text(item.stops == 0 ? copy.directOnly : copy.stops + " · " + String(item.stops))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Divider()
            if item.route == .madinahFirst, let name = item.medinaHotel {
                hotel(copy.madinahName, name, item.medinaNights)
            }
            hotel(copy.makkahName, item.makkahHotel, item.makkahNights)
            if item.route == .makkahFirst, let name = item.medinaHotel {
                hotel(copy.madinahName, name, item.medinaNights)
            }
            if let item = result.fields?.amenity {
                Label(copy.amenityName(item), systemImage: "checkmark").font(.subheadline)
            }
            if result.fields?.train == true {
                Label(copy.train, systemImage: "tram").font(.subheadline)
            }
            Divider()
            VStack(alignment: .leading, spacing: 5) {
                Text(copy.party + " " + String(item.adults + item.children + item.infants) +
                     " · " + copy.rooms + " " + String(item.rooms)).font(.footnote).foregroundStyle(.secondary)
                if expired {
                    Label(copy.expiredPrice, systemImage: "clock.badge.exclamation").font(.subheadline.bold())
                } else if result.status == .overBudget {
                    Label(copy.outsideBudget, systemImage: "exclamationmark.circle").font(.subheadline.bold())
                }
                Text(copy.groupEstimate).font(.subheadline)
                Text(copy.amountLabel(item.totalCents)).font(.title2.bold()).monospacedDigit()
                    .strikethrough(expired || earlier).foregroundStyle(expired ? Color.secondary : Color.primary)
                Text(copy.perPerson + " · " + copy.amountLabel(item.perPersonCents))
                    .font(.footnote).foregroundStyle(.secondary).strikethrough(expired || earlier)
                if !expired, let expiry { stamp(copy.priceThrough, expiry).font(.footnote).foregroundStyle(.secondary) }
            }
            .accessibilityElement(children: .combine)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(Color.primary.opacity(0.08), lineWidth: 0.75))
        .accessibilityIdentifier("iumrah.ai.plan.offer." + item.id)
    }

    private func flight(_ title: String, _ from: String, _ to: String, _ day: String, _ number: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title + " · " + copy.dateLabel(day)).font(.subheadline).foregroundStyle(.secondary)
            Text(verbatim: "\u{2066}" + from + " → " + to + " · " + number + "\u{2069}")
                .font(.body.weight(.medium))
        }.accessibilityElement(children: .combine)
    }

    private func hotel(_ city: String, _ hotel: String, _ nights: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(city + " · " + copy.nights + " " + String(nights)).font(.subheadline).foregroundStyle(.secondary)
            Text(verbatim: hotel).font(.body.weight(.medium))
        }.accessibilityElement(children: .combine)
    }
}
#endif
