import SwiftUI

/// A flight identity includes date and local scheduled time; a reused flight number
/// is never sufficient. No passenger data are passed to the operational provider.
struct IumrahJourneyFlight: Identifiable, Hashable {
    let leg: IumrahPremiumFlightLeg
    let outbound: Bool
    let index: Int
    var id: String { [outbound ? "out" : "back", String(index), leg.number, leg.origin, leg.destination, leg.departure].joined(separator: "|") }
    var direction: String { outbound ? "Перелёт туда" : "Обратный перелёт" }
    static func all(_ session: StoredBookingSession) -> [Self] {
        let a = legs(session.outboundFlight, trace: session.booking.generatorTrace?.outbound)
        let b = legs(session.inboundFlight, trace: session.booking.generatorTrace?.inbound)
        return a.enumerated().map { .init(leg: $0.element, outbound: true, index: $0.offset) } + b.enumerated().map { .init(leg: $0.element, outbound: false, index: $0.offset) }
    }
    static func legs(_ offer: FlightOffer?, trace: BookingGeneratorFlightSnapshot?) -> [IumrahPremiumFlightLeg] {
        if let offer {
            if let segments = offer.segments, !segments.isEmpty { return segments.map { IumrahPremiumFlightLeg($0, cabin: offer.cabinClass) } }
            let iso = ISO8601DateFormatter()
            return [.init(airline: offer.airline, airlineCode: offer.airlineCode ?? "", number: offer.flightNumber, origin: offer.origin, destination: offer.destination, departure: iso.string(from: offer.departureAt), arrival: iso.string(from: offer.arrivalAt), duration: offer.durationMinutes, stops: offer.stops, cabin: offer.cabinClass)]
        }
        guard let trace else { return [] }
        if let segments = trace.segments, !segments.isEmpty {
            return segments.map { .init(airline: $0.airline, airlineCode: $0.airlineCode ?? "", number: $0.flightNumber, origin: $0.origin, destination: $0.destination, departure: $0.departureAt, arrival: $0.arrivalAt, duration: 0, stops: 0, cabin: $0.cabin, aircraft: $0.aircraft, departureTerminal: $0.originTerminal, arrivalTerminal: $0.destinationTerminal, operatingCarrier: $0.operatingCarrier) }
        }
        return [.init(airline: trace.airline, airlineCode: "", number: trace.flightNumbers, origin: trace.origin, destination: trace.destination, departure: trace.departureAt, arrival: trace.arrivalAt, duration: trace.durationMinutes ?? 0, stops: trace.stops ?? -1)]
    }
    var departureDate: Date? { IumrahFlightIntelligencePolicy.date(leg.departure) }
    var arrivalDate: Date? { IumrahFlightIntelligencePolicy.date(leg.arrival) }
    func fetch(force: Bool = false) async -> IumrahFlightDetailResult {
        guard leg.stops == 0, let number = leg.verifiedNumber, let parts = IumrahPremiumFlightLeg.localParts(leg.departure, code: leg.origin) else { return .init(detail: nil, reason: "invalid_request") }
        return await IumrahFlightDetailService.shared.detail(number: number, day: parts.day, time: parts.time, origin: leg.origin.uppercased(), destination: leg.destination.uppercased(), force: force)
    }
    static func preferred(_ flights: [Self], results: [String: IumrahFlightDetailResult], now: Date) -> Self? {
        let ordered = flights.sorted { ($0.departureDate ?? .distantFuture) < ($1.departureDate ?? .distantFuture) }
        if let active = ordered.first(where: { f in
            guard let result = results[f.id], IumrahFlightIntelligencePolicy.isFresh(result, now: now) else { return false }
            return ["CheckIn", "Boarding", "GateClosed", "Departed", "EnRoute", "Approaching", "Delayed", "Canceled", "Cancelled", "Diverted"].contains(result.detail?.status ?? "") && f.departureDate.map { abs($0.timeIntervalSince(now)) < 48 * 3600 } == true
        }) { return active }
        if let current = ordered.first(where: { f in
            guard let d = f.departureDate, d <= now, let a = f.arrivalDate, a >= now else { return false }
            if let r = results[f.id], IumrahFlightIntelligencePolicy.isFresh(r, now: now), IumrahFlightIntelligencePolicy.terminal(r.detail?.status) { return false }
            return true
        }) { return current }
        return ordered.first { ($0.departureDate ?? .distantPast) > now } ?? ordered.last
    }
}

struct IumrahFlightIntelligenceCard: View {
    let flight: IumrahJourneyFlight
    let result: IumrahFlightDetailResult?
    var expanded = false
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let fresh = result.map { IumrahFlightIntelligencePolicy.isFresh($0, now: timeline.date) } ?? false
            let detail = result?.detail
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(flight.direction + " · " + flight.leg.title).font(.caption).foregroundStyle(.secondary)
                        Text(flight.leg.verifiedNumber ?? flight.leg.number).font(.system(.title2, design: .default, weight: .bold))
                    }
                    Spacer(minLength: 8)
                    if let detail {
                        Text((fresh ? "" : "Последний статус: ") + IumrahFlightIntelligencePolicy.status(detail.status))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(fresh && IumrahFlightIntelligencePolicy.disrupted(detail.status) ? Color.orange : Color.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
                if fresh, let result, IumrahFlightIntelligencePolicy.recentOperationalChange(result, now: timeline.date) {
                    Text("Изменились данные аэропорта. Проверьте выход на посадку и терминал.").font(.footnote.weight(.semibold)).foregroundStyle(.orange)
                }
                HStack(alignment: .center) {
                    endpoint(flight.leg.origin, original: flight.leg.departure, scheduled: detail?.departureScheduled, revised: detail?.departureRevised, actual: detail?.departureActual)
                    Spacer(minLength: 4)
                    Image(systemName: "airplane").font(.title2).accessibilityHidden(true)
                    Spacer(minLength: 4)
                    endpoint(flight.leg.destination, original: flight.leg.arrival, scheduled: detail?.arrivalScheduled, revised: detail?.arrivalRevised, actual: detail?.arrivalActual)
                }
                if !fresh || !IumrahFlightIntelligencePolicy.terminal(detail?.status) {
                    let updated = fresh ? IumrahFlightIntelligencePolicy.date(detail?.departureEstimatedUTC ?? detail?.departureRevised) : nil
                    if let countdown = IumrahFlightIntelligencePolicy.countdown(updated ?? flight.departureDate, now: timeline.date) {
                        Text((updated == nil ? "До вылета по сохранённому расписанию: " : "До ожидаемого вылета: ") + countdown).font(.subheadline).monospacedDigit()
                    }
                }
                if detail != nil {
                    Divider()
                    fact("Терминал вылета", detail?.departureTerminal)
                    fact("Выход на посадку", detail?.departureGate)
                    if expanded || detail?.baggageBelt != nil { fact("Багажная лента", detail?.baggageBelt) }
                    if expanded {
                        fact("Терминал прибытия", detail?.arrivalTerminal)
                        fact("Выход прибытия", detail?.arrivalGate)
                        fact("Тип самолёта", detail?.aircraft ?? flight.leg.aircraft)
                        fact("Бортовой номер", detail?.registration)
                        fact("Стойки регистрации", detail?.checkInDesk)
                        fact("Время посадки", nil)
                        fact("Предыдущий рейс самолёта", nil)
                    }
                }
                Text("Местное время каждого аэропорта. Фактическое время — время на ВПП, если опубликовано.").font(.caption).foregroundStyle(.secondary)
                if let result, detail != nil {
                    Text((fresh ? "Источник: " : "Последние доступные сведения: ") + (result.source ?? "авиационный сервис") + (result.observedAt.map { " · " + $0 } ?? " · время получения не опубликовано")).font(.caption).foregroundStyle(.secondary)
                    if let updated = detail?.updatedAt { Text("Обновление источника: " + updated).font(.caption2).foregroundStyle(.secondary) }
                    if !fresh { Text("Актуальность не подтверждена. Сверяйте время и выход с авиакомпанией и табло аэропорта.").font(.footnote).foregroundStyle(.secondary) }
                } else {
                    Text(result.map { IumrahFlightIntelligencePolicy.reason($0.reason) } ?? "Сохранённое расписание · оперативные сведения ещё не получены").font(.footnote).foregroundStyle(.secondary)
                }
            }.iumrahLiveInformationCard()
        }
    }
    private func fact(_ name: String, _ value: String?) -> some View {
        HStack(alignment: .top) {
            Text(name).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value ?? "Нет данных").font(.subheadline.weight(.medium)).multilineTextAlignment(.trailing)
        }
    }
    private func local(_ raw: String?, code: String) -> String? {
        IumrahPremiumFlightLeg.localParts(raw, code: code).map { $0.day + " · " + $0.time }
    }
    private func endpoint(_ code: String, original: String?, scheduled: String?, revised: String?, actual: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(code).font(.system(.largeTitle, design: .default, weight: .bold)).minimumScaleFactor(0.65).lineLimit(1)
            if let value = local(original, code: code) { Text(value).font(.caption).monospacedDigit() }
            if let value = local(scheduled, code: code), value != local(original, code: code) { Text("План: " + value).font(.caption) }
            if let value = local(revised, code: code) { Text("Ожид.: " + value).font(.caption.weight(.semibold)) }
            if let value = local(actual, code: code) { Text("Факт: " + value).font(.caption.weight(.semibold)) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct IumrahFlightChangeHistory: View {
    let history: [IumrahFlightChange]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("История изменений рейса").font(.system(.title2, design: .default, weight: .bold))
            if history.isEmpty { Text("Изменения пока не зафиксированы источником. Это не подтверждение отсутствия задержек.").font(.footnote).foregroundStyle(.secondary) }
            ForEach(Array(history.reversed().enumerated()), id: \.offset) { _, change in
                VStack(alignment: .leading, spacing: 4) {
                    Text(change.title).font(.headline)
                    Text((change.field == "status" ? IumrahFlightIntelligencePolicy.status(change.previous) : change.previous) + " → " + (change.field == "status" ? IumrahFlightIntelligencePolicy.status(change.current) : change.current)).font(.subheadline)
                    Text("Зафиксировано: " + change.observedAt).font(.caption).foregroundStyle(.secondary)
                }.iumrahLiveInformationCard()
            }
        }
    }
}

/// Scoped operational detail; uses the existing premium flight information and
/// routes to the secure wallet without claiming an unverified per-segment PDF match.
struct IumrahAdaptiveFlightDetails: View {
    let session: StoredBookingSession
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var results: [String: IumrahFlightDetailResult] = [:]
    @State private var loading = false
    private var allowed: Bool { bookings.journeySessions(accountToken: account.bearerToken).contains { $0.id == session.id && $0.accessToken == session.accessToken && $0.journeyCandidate.status.phase != nil } && bookings.journeyMachine.previewPhase == nil }
    private var flights: [IumrahJourneyFlight] { IumrahJourneyFlight.all(session) }
    var body: some View {
        ScrollView {
            if allowed {
                VStack(alignment: .leading, spacing: 18) {
                    if flights.isEmpty { Text("Данные перелётов пока недоступны").iumrahLiveInformationCard() }
                    ForEach(flights) { flight in
                        IumrahFlightIntelligenceCard(flight: flight, result: results[flight.id], expanded: true)
                        IumrahFlightChangeHistory(history: results[flight.id]?.history ?? [])
                        IumrahAirportBoardLinks(flight: flight, bookingID: session.id)
                        if flight.leg.stops == 0, flight.leg.verifiedNumber != nil, [.ready, .travel].contains(session.journeyCandidate.status.phase ?? .discovery) { NavigationLink { IumrahFlightTrackingView(flight: flight, bookingID: session.id) } label: { Text("Отслеживать самолёт") }.buttonStyle(IumrahSecondaryButtonStyle()) }
                        if flight.leg.stops == 0 { NavigationLink { ScrollView { IumrahPremiumFlightDetail(leg: flight.leg, language: .russian).padding(IumrahDesign.pagePadding) }.navigationTitle("Детали рейса") } label: { Text("Сведения об аэропортах и самолёте") }.buttonStyle(IumrahSecondaryButtonStyle()) }
                    }
                    baggage(session.outboundFlight, title: "Багаж · рейс туда")
                    baggage(session.inboundFlight, title: "Багаж · обратный рейс")
                    NavigationLink { IumrahTravelWalletScreen(bookingID: session.id, initialKind: .ticket) } label: { Text("Открыть авиабилеты") }.buttonStyle(IumrahPrimaryButtonStyle())
                    if loading { ProgressView().frame(maxWidth: .infinity) }
                    Button("Обновить рейсы") { Task { await refresh() } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(loading)
                }.padding(IumrahDesign.pagePadding)
            } else { Text("Поездка недоступна").padding() }
        }.navigationTitle("Рейсы").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar).toolbar(.hidden, for: .tabBar)
            .task(id: allowed && scenePhase == .active) { if allowed && scenePhase == .active { await refresh() } }
            .onChange(of: account.bearerToken) { _, _ in results = [:] }
    }
    @ViewBuilder private func baggage(_ offer: FlightOffer?, title: String) -> some View {
        if let baggage = offer?.baggage {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text("Ручная кладь: \(baggage.carryOn.map { "\($0) кг" } ?? "уточняется") · Багаж: \(baggage.checked.map { "\($0) кг" } ?? "уточняется")")
                Text("Сведения сохранённого предложения; сверяйте с выписанным билетом.").font(.caption).foregroundStyle(.secondary)
            }.iumrahLiveInformationCard()
        }
    }
    @MainActor private func refresh() async {
        guard allowed, !loading, scenePhase == .active else { return }
        loading = true; defer { loading = false }
        let token = account.bearerToken
        for flight in flights.prefix(8) {
            let value = await flight.fetch()
            guard allowed, token == account.bearerToken, !Task.isCancelled else { return }
            results[flight.id] = value
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
            await IumrahFlightActivityManager.shared.update(flight, bookingID: session.id, result: value)
            #endif
        }
    }
}
