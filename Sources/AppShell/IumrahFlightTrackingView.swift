import SwiftUI
import MapKit

struct IumrahFlightTrackingView: View {
    let flight: IumrahJourneyFlight
    var bookingID: String? = nil
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var result: IumrahFlightDetailResult?
    @State private var trail: [IumrahFlightTrackPoint] = []
    @State private var camera: MapCameraPosition = .automatic
    @State private var satellite = false
    @State private var following = false
    @State private var loading = false
    @State private var airports: [Airport] = []
    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
    @ObservedObject private var activities = IumrahFlightActivityManager.shared
    #endif
    private var session: StoredBookingSession? {
        guard let bookingID else { return nil }
        return bookings.journeySessions(accountToken: account.bearerToken).first { $0.id == bookingID && [.ready, .travel].contains($0.journeyCandidate.status.phase ?? .discovery) && IumrahJourneyFlight.all($0).contains(where: { $0.id == flight.id }) }
    }
    private var allowed: Bool { bookings.journeyMachine.previewPhase == nil && (bookingID == nil || session != nil) }
    private var endpoints: [Airport] { airports }
    private func coord(_ p: IumrahFlightTrackPoint) -> CLLocationCoordinate2D { .init(latitude: p.latitude, longitude: p.longitude) }
    private func coord(_ a: Airport) -> CLLocationCoordinate2D { .init(latitude: a.lat, longitude: a.lon) }
    var body: some View {
        ScrollView {
            if allowed {
                VStack(alignment: .leading, spacing: 16) {
                    IumrahFlightIntelligenceCard(flight: flight, result: result)
                    TimelineView(.periodic(from: .now, by: 30)) { timeline in
                        let point = IumrahFlightTrackingPolicy.current(result, now: timeline.date)
                        let history = IumrahFlightTrackingPolicy.merge([], trail, now: timeline.date)
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Отслеживание самолёта").font(.system(.title2, design: .default, weight: .bold))
                            flightMap(point: point, history: history)
                            Picker("Карта", selection: $satellite) { Text("Карта").tag(false); Text("Спутник").tag(true) }.pickerStyle(.segmented)
                            Button(following ? "Остановить слежение" : "Следовать за самолётом") {
                                following.toggle(); if following, let point { center(point) }
                            }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(point == nil && !following)
                            if let point {
                                Text("Позиция источника: " + point.reportedAt).font(.caption).foregroundStyle(.secondary)
                                let p = result?.detail?.position
                                if let feet = p?.altitudeFeet, feet.isFinite, abs(feet) < 100_000 { fact("Высота", "\(Int((feet * 0.3048).rounded())) м") }
                                if let speed = p?.speedKmh, speed.isFinite, (0...3000).contains(speed) { fact("Путевая скорость", "\(Int(speed.rounded())) км/ч") }
                            } else {
                                Text("Актуальная позиция не подтверждена. Самолёт не отображается; пунктир обозначает только направление между аэропортами.").font(.footnote).foregroundStyle(.secondary)
                            }
                            if history.count >= 2 { Text("Линия соединяет полученные координаты; участки между измерениями приблизительны.").font(.caption).foregroundStyle(.secondary) }
                            if let result, IumrahFlightIntelligencePolicy.isFresh(result, now: timeline.date), IumrahFlightTrackingPolicy.airborne(result.detail?.status), let progress = IumrahFlightTrackingPolicy.progress(start: IumrahFlightIntelligencePolicy.date(result.detail?.departureActualUTC ?? result.detail?.departureActual), end: IumrahFlightIntelligencePolicy.date(result.detail?.arrivalEstimatedUTC ?? result.detail?.arrivalScheduledUTC), now: timeline.date) {
                                ProgressView(value: progress); Text("Оценка прогресса по времени, не по расстоянию").font(.caption).foregroundStyle(.secondary)
                            }
                            if let result, IumrahFlightIntelligencePolicy.isFresh(result, now: timeline.date), let eta = IumrahFlightIntelligencePolicy.date(result.detail?.arrivalEstimatedUTC), eta > timeline.date {
                                Text("До ожидаемого прибытия: " + (IumrahFlightIntelligencePolicy.countdown(eta, now: timeline.date) ?? "—")).font(.subheadline.monospacedDigit())
                            }
                        }.iumrahLiveInformationCard()
                    }
                    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
                    if let session {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Живая активность").font(.headline)
                            Text("Статус рейса на экране блокировки и в Dynamic Island на совместимых устройствах.").font(.footnote).foregroundStyle(.secondary)
                            if let key = IumrahFlightActivityManager.key(flight), activities.activeKey == key {
                                Button("Завершить активность") { Task { await activities.stopAll() } }.buttonStyle(IumrahSecondaryButtonStyle())
                            } else {
                                Button("Запустить живую активность") { Task { await activities.start(flight, session: session, result: result, stillAllowed: { allowed && self.session?.accessToken == session.accessToken }) } }.buttonStyle(IumrahPrimaryButtonStyle()).disabled(!(result.map { IumrahFlightIntelligencePolicy.isFresh($0) } ?? false) || !IumrahFlightTrackingPolicy.canStart(departure: flight.departureDate, arrival: flight.arrivalDate, status: result?.detail?.status, now: .now))
                            }
                            if let message = activities.message { Text(message).font(.caption).foregroundStyle(.secondary) }
                        }.iumrahLiveInformationCard()
                    }
                    #endif
                    Button("Обновить сведения") { Task { await refresh() } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(loading)
                    if loading { ProgressView().frame(maxWidth: .infinity) }
                }.padding(IumrahDesign.pagePadding)
            } else { Text("Отслеживание недоступно").padding() }
        }.background(Color.iumrahPageBackground.ignoresSafeArea()).navigationTitle("Отслеживание рейса").navigationBarTitleDisplayMode(.inline)
            .task(id: allowed && scenePhase == .active) {
                guard allowed, scenePhase == .active else { return }
                await loadAirports(); await refresh()
                while !Task.isCancelled {
                    if let result, IumrahFlightIntelligencePolicy.isFresh(result), IumrahFlightIntelligencePolicy.terminal(result.detail?.status) { break }
                    try? await Task.sleep(for: .seconds(300)); if Task.isCancelled { break }; await refresh()
                }
            }
            .onChange(of: account.bearerToken) { _, _ in result = nil; trail = [] }
    }
    private func fact(_ label: String, _ value: String) -> some View { HStack { Text(label).foregroundStyle(.secondary); Spacer(); Text(value).fontWeight(.medium) }.font(.subheadline) }
    private func flightMap(point: IumrahFlightTrackPoint?, history: [IumrahFlightTrackPoint]) -> some View {
        let start = endpoints.first { $0.iata == flight.leg.origin.uppercased() }
        let end = endpoints.first { $0.iata == flight.leg.destination.uppercased() }
        let bearing = point.flatMap { p in history.last(where: { ($0.date ?? .distantFuture) < (p.date ?? .distantPast) }).flatMap { IumrahFlightTrackingPolicy.bearing($0, p) } }
        return Map(position: $camera, interactionModes: [.pan, .zoom]) {
            if let start { Marker(start.iata, coordinate: coord(start)) }
            if let end { Marker(end.iata, coordinate: coord(end)) }
            if let start, let end { MapPolyline(coordinates: [coord(start), coord(end)], contourStyle: .geodesic).stroke(Color.gray, style: StrokeStyle(lineWidth: 2, dash: [5, 6])) }
            if history.count >= 2 { MapPolyline(coordinates: history.map { coord($0) }, contourStyle: .geodesic).stroke(Color.blue, style: StrokeStyle(lineWidth: 3)) }
            if let point {
                Annotation(flight.leg.number, coordinate: coord(point)) {
                    Image(systemName: bearing == nil ? "location.circle.fill" : "airplane").font(.title2.bold()).rotationEffect(.degrees(bearing.map { $0 - 90 } ?? 0)).padding(9).background(.regularMaterial, in: Circle()).accessibilityLabel("Последняя подтверждённая позиция самолёта")
                }
            }
        }.mapStyle(satellite ? .imagery : .standard).frame(height: 300).clipShape(RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous))
    }
    @MainActor private func center(_ p: IumrahFlightTrackPoint) { withAnimation(.easeInOut(duration: 0.4)) { camera = .region(MKCoordinateRegion(center: coord(p), latitudinalMeters: 600_000, longitudinalMeters: 600_000)) } }
    @MainActor private func loadAirports() async {
        for code in [flight.leg.origin, flight.leg.destination].map({ $0.uppercased() }) {
            if airports.contains(where: { $0.iata == code }) { continue }
            if let local = AirportMapBootstrapCatalog.airports.first(where: { $0.iata == code }) { airports.append(local); continue }
            if let remote = try? await AirportSearchService().search(code, limit: 5), let exact = remote.first(where: { $0.iata == code && CLLocationCoordinate2DIsValid(coord($0)) }), !Task.isCancelled { airports.append(exact) }
        }
    }
    @MainActor private func refresh() async {
        guard allowed, scenePhase == .active, !loading else { return }
        guard let departure = flight.departureDate, IumrahFlightIntelligencePolicy.canPoll(departure: departure, arrival: flight.arrivalDate, now: .now) else {
            result = .init(detail: nil, reason: "outside_monitoring_window"); return
        }
        loading = true; defer { loading = false }
        let token = account.bearerToken
        let proof = session?.accessToken
        let value = await flight.fetch()
        guard allowed, token == account.bearerToken, proof == session?.accessToken, !Task.isCancelled else { return }
        result = value
        let point = IumrahFlightTrackingPolicy.current(value, now: .now)
        if IumrahFlightIntelligencePolicy.isFresh(value) { trail = IumrahFlightTrackingPolicy.merge(trail, (value.detail?.track ?? []) + (point.map { [$0] } ?? []), now: .now) }
        if following, let point { center(point) }
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
        if let session { await activities.update(flight, bookingID: session.id, result: value) }
        #endif
    }
}
