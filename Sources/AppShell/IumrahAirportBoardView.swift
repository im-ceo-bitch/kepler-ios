import SwiftUI

extension IumrahJourneyFlight {
    static func airportPreferred(_ flights: [Self], results: [String: IumrahFlightDetailResult], stage: IumrahTripMoment?, completed: Bool, now: Date = .now) -> Self? {
        let candidates = flights.map { f in
            IumrahAirportRouteCandidate(id: f.id, outbound: f.outbound, departure: f.departureDate, arrival: f.arrivalDate, status: results[f.id]?.detail?.status, fresh: results[f.id].map { IumrahFlightIntelligencePolicy.isFresh($0, now: now) } ?? false)
        }
        let id = IumrahAirportBoardPolicy.preferredSegment(candidates, arrivalStage: stage == .arrival, returningStage: stage == .returning, completed: completed, now: now)
        return flights.first { $0.id == id }
    }
    var airportIdentity: IumrahAirportFlightIdentity? {
        guard leg.stops == 0, let number = leg.verifiedNumber else { return nil }
        let parts = IumrahPremiumFlightLeg.localParts(leg.departure, code: leg.origin)
        return .init(number: number, origin: leg.origin, destination: leg.destination, departure: departureDate, departureLocalMinute: parts.map { $0.day + "T" + $0.time })
    }
}

/// Public selections only. Trips gives each account and booking a separate
/// in-memory draft. Location, personal flight identities and credentials
/// are never cached here.
final class IumrahAirportBoardDraft {
    struct Filters {
        let airport: String
        let direction: IumrahAirportBoardDirection
        let query: String
        let airline: String
        let terminal: String
        let status: String
        let onlyMine: Bool
    }
    var filters: Filters?
}

/// The same public board is available to guests. Personal recognition is computed
/// locally from an authorized journey; the public endpoint receives only IATA.
struct IumrahAirportBoardScreen: View {
    var bookingID: String? = nil
    var initialAirport: String? = nil
    var initialDirection: IumrahAirportBoardDirection? = nil
    var demo = false
    var keepsTabBar = false
    var embedded = false
    var draft: IumrahAirportBoardDraft? = nil
    @State private var refreshID = UUID()
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dynamicTypeSize) private var typeSize
    private func tr(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        IumrahServiceLabels.text(settings.language, ru, en, uz, cy)
    }
    private var hasFilters: Bool {
        !query.isEmpty || !airline.isEmpty || !terminal.isEmpty || !status.isEmpty || onlyMine
    }
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("iumrah.airportBoard.favorites.v1") private var storedFavorites = ""
    @State private var airport = "TAS"
    @State private var direction: IumrahAirportBoardDirection = .departure
    @State private var initialized = false
    @State private var query = ""
    @State private var airportQuery = ""
    @State private var airline = ""
    @State private var terminal = ""
    @State private var status = ""
    @State private var onlyMine = false
    @State private var result: IumrahAirportBoardResult?
    @State private var loading = false
    @State private var generation = UUID()
    @State private var showAirports = false
    @State private var showFilters = false
    @State private var demoFavorites: Set<String> = []
    @State private var visible = false
    private var session: StoredBookingSession? {
        guard !demo, bookings.journeyMachine.previewPhase == nil else { return nil }
        let sessions = bookings.journeySessions(accountToken: account.bearerToken)
        if let bookingID { return sessions.first { $0.id == bookingID && $0.journeyCandidate.status.phase != nil } }
        guard let id = bookings.journeySnapshot(accountToken: account.bearerToken)?.operationalBookingID else { return nil }
        return sessions.first { $0.id == id && $0.journeyCandidate.status.phase != nil }
    }
    private var identities: [IumrahAirportFlightIdentity] {
        if demo { return [.init(number: "C6321", origin: "TAS", destination: "JED", departure: nil, departureLocalMinute: "2027-01-05T04:20")] }
        return session.map { IumrahJourneyFlight.all($0).compactMap(\.airportIdentity) } ?? []
    }
    private var favorites: Set<String> {
        demo ? demoFavorites : Set(storedFavorites.split(separator: ",").compactMap { IumrahAirportBoardPolicy.code(String($0)) })
    }
    private var allAirports: [String] {
        var seen = Set<String>()
        let route = identities.flatMap { [$0.origin, $0.destination] }.compactMap(IumrahAirportBoardPolicy.code)
        return (favorites.sorted() + route + IumrahAirportBoardPolicy.priority + FlightReferenceCatalog.airportCodes).filter { seen.insert($0).inserted }
    }
    private var city: String { cityName(airport) }
    private func cityName(_ code: String) -> String { IumrahAirportBoardPolicy.cities[code] ?? FlightReferenceCatalog.airport(code)?.city ?? code }
    private var board: IumrahAirportBoardData? { demo ? demoBoard : (result?.airport == airport && result?.usable() == true ? result?.board : nil) }
    private var directionRows: [IumrahAirportBoardRow] { board?.rows.filter { $0.direction == direction } ?? [] }
    private var filtered: [IumrahAirportBoardRow] {
        IumrahAirportBoardPolicy.filtered(directionRows, direction: direction, query: query, airline: airline, terminal: terminal, status: status, onlyMine: onlyMine, identities: identities)
    }
    private var boardContent: some View {
        let visibleRows = filtered
        let myFlights = identities
        return VStack(alignment: .leading, spacing: 0) {
            hero
            VStack(alignment: .leading, spacing: 16) {
                if board != nil { controls }
                if !favorites.isEmpty { favoriteAirports }
                if loading { ProgressView().frame(maxWidth: .infinity) }
                if !demo { sourceInfo }
                if let board {
                    if !board.availableDirections.contains(direction) {
                        Text("Источник не предоставил данные для этого направления.").iumrahLiveInformationCard()
                    } else if visibleRows.isEmpty {
                        Text(directionRows.isEmpty ? "Источник не вернул рейсов за этот интервал." : "По выбранным фильтрам рейсы не найдены.").iumrahLiveInformationCard()
                    } else {
                        Text("Рейсов: \(visibleRows.count)").font(.caption).foregroundStyle(.secondary)
                        LazyVStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Text("Время / Рейс").font(.caption.weight(.medium)); Spacer()
                                Text(direction == .departure ? "Гейт / Статус" : "Багаж / Статус").font(.caption.weight(.medium))
                            }.foregroundStyle(Color.iumrahMuted).padding(.horizontal, 10).padding(.bottom, 8)
                            ForEach(visibleRows) { row in
                                NavigationLink {
                                    IumrahAirportBoardFlightDetail(row: row, snapshot: result, demo: demo)
                                } label: {
                                    boardRow(row, mine: IumrahAirportBoardPolicy.mine(row, identities: myFlights))
                                }.buttonStyle(.plain)
                                Color.iumrahLine.frame(height: 1)
                            }
                        }.padding(12).iumrahSurface()
                    }
                } else if !demo && !IumrahClientReleasePolicy.airportBoardEnabled {
                    IumrahDiscoveryStatus(kind: .empty,
                        title: tr("Онлайн-табло недоступно", "Live flight information is unavailable", "Onlayn tablo mavjud emas", "Онлайн табло мавжуд эмас"),
                        detail: tr("Уточните расписание у авиакомпании или в аэропорту.", "Check the schedule with your airline or airport.", "Jadvalni aviakompaniya yoki aeroportdan aniqlang.", "Жадвални авиакомпания ёки аэропортдан аниқланг."),
                        symbol: "clock")
                } else if !loading, result != nil {
                    Text(IumrahAirportBoardPolicy.reason(result?.reason)).iumrahLiveInformationCard()
                }
                if !demo && IumrahClientReleasePolicy.airportBoardEnabled { Button(tr("Обновить табло", "Refresh board", "Tabloni yangilash", "Таблони янгилаш")) { Task { await refresh() } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(loading) }
                if board != nil { Text(demo ? "Демонстрационный режим. Все номера, времена и статусы условные." : "Табло отражает доступные сведения поставщика, а не гарантированно полное официальное расписание аэропорта. Перед посадкой сверяйте данные с авиакомпанией и аэропортом.").font(.footnote).foregroundStyle(.secondary) }
            }.padding(IumrahDesign.pagePadding).padding(.bottom, 24)
        }
    }

    var body: some View {
        Group {
            if embedded {
                boardContent
                    .tripServiceRefresh(.airport, id: refreshID,
                                        enabled: !demo && scenePhase == .active && IumrahClientReleasePolicy.airportBoardEnabled,
                                        action: refresh)
            } else {
                ScrollView { boardContent }
                    .scrollDismissesKeyboard(.interactively)
                    .background(Color.iumrahPageBackground.ignoresSafeArea())
                    .navigationTitle(IumrahNavigationCopy.airport(settings.language))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
                    .toolbar(keepsTabBar ? .visible : .hidden, for: .tabBar)
            }
        }
        .onAppear { visible = true; initialize() }
        .onDisappear {
            if initialized {
                draft?.filters = .init(airport: airport, direction: direction, query: query, airline: airline,
                                       terminal: terminal, status: status, onlyMine: onlyMine)
            }
            visible = false
            generation = UUID()
            loading = false
        }
        .task(id: "\(airport)|\(scenePhase == .active)|\(visible)|\(initialized)") {
            guard !demo, initialized, visible, scenePhase == .active else { return }
            guard IumrahClientReleasePolicy.airportBoardEnabled else { return }
            await refresh()
            guard !embedded else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(600)) } catch { break }
                guard !Task.isCancelled, visible, scenePhase == .active else { break }
                await refresh()
            }
        }
        .onChange(of: account.bearerToken) { _, _ in if !demo { onlyMine = false } }
        .onChange(of: scenePhase) { _, phase in if phase != .active { generation = UUID(); loading = false } }
        .sheet(isPresented: $showAirports) { airportPicker }
        .sheet(isPresented: $showFilters) { filters }
        .accessibilityIdentifier("iumrah.airportBoard")
    }
    private var hero: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Image(systemName: direction.symbol).font(.system(size: 28, weight: .medium)).accessibilityHidden(true)
                Text(airport).font(.system(.largeTitle, design: .default, weight: .bold)).monospacedDigit()
                Spacer()
                IumrahHeaderButton(systemName: favorites.contains(airport) ? "star.fill" : "star", accessibilityLabel: favorites.contains(airport) ? tr("Открепить аэропорт", "Unpin airport", "Aeroportni ajratish", "Аэропортни ажратиш") : tr("Закрепить аэропорт", "Pin airport", "Aeroportni biriktirish", "Аэропортни бириктириш")) { toggleFavorite(airport) }
            }
            if demo { Text("Демонстрационный режим").font(.caption.weight(.semibold)).foregroundStyle(Color.iumrahMuted) }
            Text(city).font(.system(.title, design: .default, weight: .bold))
            if let name = FlightReferenceCatalog.airport(airport)?.name { Text(name).font(.subheadline).foregroundStyle(Color.iumrahMuted) }
            if let zone = FlightReferenceCatalog.timeZone(for: airport), !demo {
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    Text(tr("Местное время", "Local time", "Mahalliy vaqt", "Маҳаллий вақт") + " · " + formatted(timeline.date, zone: zone, pattern: "HH:mm")).font(.subheadline.monospacedDigit())
                }
            }
            Button(tr("Выбрать аэропорт", "Choose airport", "Aeroportni tanlash", "Аэропортни танлаш")) { showAirports = true }.buttonStyle(IumrahSecondaryButtonStyle())
        }
        .foregroundStyle(Color.iumrahInk)
        .padding(.horizontal, IumrahDesign.pagePadding)
        .padding(.top, embedded ? 0 : IumrahDesign.pagePadding)
        .padding(.bottom, embedded ? 0 : IumrahDesign.pagePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(IumrahNavigationCopy.airport(settings.language), selection: Binding(
                get: { direction },
                set: { value in
                    guard direction != value else { return }
                    direction = value
                    resetFilters()
                }
            )) {
                Text(tr("Вылеты", "Departures", "Uchishlar", "Учишлар")).tag(IumrahAirportBoardDirection.departure)
                Text(tr("Прилёты", "Arrivals", "Qo‘nishlar", "Қўнишлар")).tag(IumrahAirportBoardDirection.arrival)
            }
            .pickerStyle(.segmented)
            TextField(tr("Рейс, город или авиакомпания", "Flight, city or airline", "Reys, shahar yoki aviakompaniya", "Рейс, шаҳар ёки авиакомпания"), text: $query).autocorrectionDisabled().iumrahField(.search)
            HStack {
                Button(tr("Фильтры", "Filters", "Filtrlar", "Фильтрлар")) { showFilters = true }.buttonStyle(IumrahSecondaryButtonStyle())
                if hasFilters { Button(tr("Сбросить", "Reset", "Tozalash", "Тозалаш")) { resetFilters() }.buttonStyle(IumrahSecondaryButtonStyle()) }
            }
            if !identities.isEmpty { Toggle(tr("Только мои рейсы", "My flights only", "Faqat mening reyslarim", "Фақат менинг рейсларим"), isOn: $onlyMine) }
        }
    }
    private var favoriteAirports: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(favorites.sorted(), id: \.self) { code in
                    Button { selectAirport(code) } label: {
                        IumrahDiscoveryFilterLabel(title: code, symbol: "star.fill", selected: airport == code)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(cityName(code))
                    .accessibilityAddTraits(airport == code ? .isSelected : [])
                }
            }
        }
    }
    @ViewBuilder private var sourceInfo: some View {
        if let result, result.airport == airport, result.usable() {
            VStack(alignment: .leading, spacing: 5) {
                Text((result.fresh() ? "Снимок табло" : "Последний сохранённый снимок") + " · " + (result.source ?? "Источник не указан")).font(.headline)
                if let date = IumrahFlightIntelligencePolicy.date(result.observedAt) { Text("Получено: " + formatted(date, zone: FlightReferenceCatalog.timeZone(for: airport), pattern: "dd.MM · HH:mm")).font(.caption) }
                if let start = IumrahFlightIntelligencePolicy.date(result.windowStart), let end = IumrahFlightIntelligencePolicy.date(result.windowEnd) {
                    Text("Интервал: " + formatted(start, zone: FlightReferenceCatalog.timeZone(for: airport), pattern: "dd.MM HH:mm") + " — " + formatted(end, zone: FlightReferenceCatalog.timeZone(for: airport), pattern: "dd.MM HH:mm")).font(.caption)
                }
                if !result.fresh() { Text("Актуальность не подтверждена. " + (result.reason.map(IumrahAirportBoardPolicy.reason) ?? "Обновите табло перед вылетом.")).font(.footnote) }
                if result.board?.partial == true { Text("Ответ источника частичный. Некоторые рейсы или направления отсутствуют.").font(.footnote) }
                Text("Время местное для аэропорта, если не указано UTC. Свежесть отдельных рейсов зависит от источника.").font(.caption)
            }.foregroundStyle(.secondary).iumrahLiveInformationCard()
        }
    }
    private func boardRow(_ row: IumrahAirportBoardRow, mine: Bool) -> some View {
        let fresh = !demo && result?.fresh() == true && row.sourceFresh(now: .now)
        let zone = FlightReferenceCatalog.timeZone(for: airport)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.own.scheduled.display(zone: zone) ?? "—").font(.system(.subheadline, design: .default, weight: .semibold)).monospacedDigit()
                if let value = row.own.actual.display(zone: zone) { Text("Факт: " + value).font(.caption2).monospacedDigit() }
                else if let value = row.own.revised.display(zone: zone) { Text("Ожид.: " + value).font(.caption2).monospacedDigit() }
            }.frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 108, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(row.number).font(.headline.monospacedDigit())
                Text(row.other.airport.map { IumrahAirportBoardPolicy.cities[$0] ?? row.other.city ?? $0 } ?? row.other.city ?? "Город не указан").font(.system(.headline, design: .default))
                Text(row.airline ?? row.airlineCode ?? "Авиакомпания не указана").font(.caption).foregroundStyle(Color.iumrahMuted)
                if mine { Text("Ваш рейс").font(.caption.weight(.semibold)) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 4) {
                Text(direction == .departure ? (row.own.gate ?? "—") : (row.own.baggageBelt ?? "—")).font(.system(.title3, design: .default, weight: .bold))
                Text(IumrahFlightIntelligencePolicy.status(row.status)).font(.caption.weight(.medium)).multilineTextAlignment(.trailing)
                    .foregroundStyle((fresh || demo) && IumrahFlightIntelligencePolicy.disrupted(row.status) ? Color.orange : Color.iumrahMuted)
                if let terminal = row.own.terminal { Text("Терминал " + terminal).font(.caption2) }
                if !fresh && !demo { Text("Не подтверждено").font(.caption2).foregroundStyle(Color.iumrahMuted).multilineTextAlignment(.trailing) }
            }.frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 108, alignment: typeSize.isAccessibilitySize ? .leading : .trailing)
        }.foregroundStyle(Color.iumrahInk).padding(10).background(mine ? Color.iumrahRaisedBackground : Color.clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous)).contentShape(Rectangle())
    }
    private var airportPicker: some View {
        NavigationStack {
            List {
                if let code = IumrahAirportBoardPolicy.code(airportQuery), !allAirports.contains(code) {
                    Button("Открыть " + code) { selectAirport(code); showAirports = false }
                }
                ForEach(allAirports.filter { airportQuery.isEmpty || ($0 + " " + cityName($0) + " " + (FlightReferenceCatalog.airport($0)?.name ?? "")).localizedCaseInsensitiveContains(airportQuery) }, id: \.self) { code in
                    Button { selectAirport(code); showAirports = false } label: {
                        HStack { VStack(alignment: .leading) { Text(cityName(code)).font(.headline); Text(code).font(.caption).foregroundStyle(.secondary) }; Spacer(); if favorites.contains(code) { Image(systemName: "star.fill") }; if code == airport { Image(systemName: "checkmark") } }
                    }.tint(.primary)
                }
            }.searchable(text: $airportQuery, prompt: tr("Город или код IATA", "Search airports", "Aeroportlarni qidirish", "Аэропортларни қидириш")).navigationTitle(tr("Аэропорты", "Airports", "Aeroportlar", "Аэропортлар")).toolbar { ToolbarItem(placement: .topBarTrailing) { Button(IumrahNavigationCopy.close(settings.language)) { showAirports = false } } }
        }
    }
    private var filters: some View {
        let allLabel = IumrahNavigationCopy.text(settings.language, "Все", "All", "Barchasi", "Барчаси", "الكل", "Tümü", "Semua", "Semua")
        return NavigationStack {
            Form {
                Picker(IumrahNavigationCopy.text(settings.language, "Авиакомпания", "Airline", "Aviakompaniya", "Авиакомпания", "شركة الطيران", "Havayolu", "Maskapai", "Syarikat penerbangan"), selection: $airline) { Text(allLabel).tag(""); ForEach(Array(Set(directionRows.compactMap(\.airlineKey))).sorted(), id: \.self) { Text($0).tag($0) } }
                Picker(IumrahNavigationCopy.text(settings.language, "Терминал", "Terminal", "Terminal", "Терминал", "مبنى الركاب", "Terminal", "Terminal", "Terminal"), selection: $terminal) { Text(allLabel).tag(""); ForEach(Array(Set(directionRows.compactMap { $0.own.terminal })).sorted(), id: \.self) { Text($0).tag($0) } }
                Picker(IumrahNavigationCopy.text(settings.language, "Статус", "Status", "Holat", "Ҳолат", "الحالة", "Durum", "Status", "Status"), selection: $status) { Text(allLabel).tag(""); ForEach(Array(Set(directionRows.compactMap(\.status))).sorted(), id: \.self) { Text(IumrahFlightIntelligencePolicy.status($0)).tag($0) } }
                Button(IumrahNavigationCopy.text(settings.language, "Сбросить фильтры", "Reset filters", "Filtrlarni tozalash", "Фильтрларни тозалаш", "إعادة ضبط عوامل التصفية", "Filtreleri sıfırla", "Atur ulang filter", "Tetapkan semula penapis")) { resetFilters() }
            }.navigationTitle(tr("Фильтры", "Filters", "Filtrlar", "Фильтрлар")).toolbar { ToolbarItem(placement: .topBarTrailing) { Button(IumrahNavigationCopy.text(settings.language, "Готово", "Done", "Tayyor", "Тайёр", "تم", "Bitti", "Selesai", "Selesai")) { showFilters = false } } }
        }
    }
    private func formatted(_ date: Date, zone: TimeZone?, pattern: String) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.timeZone = zone ?? TimeZone(secondsFromGMT: 0); f.dateFormat = pattern
        return f.string(from: date) + (zone == nil ? " UTC" : "")
    }
    private func resetFilters() { airline = ""; terminal = ""; status = ""; query = ""; onlyMine = false }
    private func toggleFavorite(_ code: String) {
        var next = favorites
        if next.contains(code) { next.remove(code) } else if next.count < 32 { next.insert(code) }
        if demo { demoFavorites = next } else { storedFavorites = next.sorted().joined(separator: ",") }
    }
    private func selectAirport(_ code: String) {
        guard let code = IumrahAirportBoardPolicy.code(code), code != airport else { return }
        generation = UUID(); loading = false; result = nil; resetFilters(); airport = code
    }
    private func initialize() {
        guard !initialized else { return }
        if let stored = draft?.filters {
            airport = stored.airport
            direction = stored.direction
            query = stored.query
            airline = stored.airline
            terminal = stored.terminal
            status = stored.status
            onlyMine = stored.onlyMine
        } else if let initialAirport, let code = IumrahAirportBoardPolicy.code(initialAirport) {
            airport = code
            direction = initialDirection ?? .departure
        } else if let session {
            let kind = bookings.itineraries[session.id]?.first { $0.executionState == "in_progress" }?.kind
            let stage = kind.flatMap { IumrahTripMoment(serverKind: $0) }
            let completed = session.journeyCandidate.status.phase == .completed
            if let flight = IumrahJourneyFlight.airportPreferred(IumrahJourneyFlight.all(session), results: [:], stage: stage, completed: completed) {
                direction = initialDirection ?? (completed ? .arrival : IumrahAirportBoardPolicy.suggestedDirection(status: nil, fresh: false, arrivalStage: stage == .arrival, departure: flight.departureDate, arrival: flight.arrivalDate, now: .now))
                airport = IumrahAirportBoardPolicy.code(direction == .departure ? flight.leg.origin : flight.leg.destination) ?? "TAS"
            }
        } else { direction = initialDirection ?? .departure }
        initialized = true
    }
    @MainActor private func refresh() async {
        guard !demo, !loading, visible, scenePhase == .active else { return }
        guard IumrahClientReleasePolicy.airportBoardEnabled else { return }
        let code = airport, request = UUID(); generation = request; loading = true
        let value = await IumrahAirportBoardService.shared.board(airport: code)
        guard request == generation, airport == code, visible, scenePhase == .active, !Task.isCancelled else { if request == generation { loading = false }; return }
        result = value; loading = false
    }
    private var demoBoard: IumrahAirportBoardData {
        func row(_ number: String, _ from: String, _ to: String, _ direction: IumrahAirportBoardDirection, _ time: String, _ status: String, _ gate: String) -> IumrahAirportBoardRow {
            let dep = IumrahAirportBoardMovement(airport: from, scheduled: .init(local: "2027-01-05T" + time), terminal: "2", gate: gate, checkInDesk: "24–28")
            let arr = IumrahAirportBoardMovement(airport: to, scheduled: .init(local: "2027-01-05T09:40"), terminal: "1", baggageBelt: "6")
            return .init(id: direction.rawValue + number, number: number, direction: direction, airline: "Демонстрационная авиакомпания", status: status, departure: dep, arrival: arr)
        }
        let other = airport == "TAS" ? "JED" : "TAS"
        return .init(rows: [row("C6321",airport,other,.departure,"04:20","Boarding","B14"),row("HY335",airport,"IST" == airport ? "MED" : "IST",.departure,"05:10","Delayed","A07"),row("C6321",other,airport,.arrival,"04:20","Arrived","B14")], partial: false, availableDirections: [.departure,.arrival])
    }
}

struct IumrahAirportBoardFlightDetail: View {
    let row: IumrahAirportBoardRow
    let snapshot: IumrahAirportBoardResult?
    var demo = false
    private var premiumLeg: IumrahPremiumFlightLeg? {
        guard !demo, let from = row.departure.airport, let to = row.arrival.airport, let departure = row.departure.scheduled.utc ?? row.departure.scheduled.local, let number = FlightReferenceCatalog.normalizedVerifiedFlightNumber(row.number), IumrahPremiumFlightLeg.localParts(departure, code: from) != nil else { return nil }
        return .init(airline: row.airline ?? "", airlineCode: row.airlineCode ?? "", number: number, origin: from, destination: to, departure: departure, arrival: row.arrival.scheduled.utc ?? row.arrival.scheduled.local, duration: 0, stops: 0, aircraft: row.aircraft, departureTerminal: row.departure.terminal, arrivalTerminal: row.arrival.terminal)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(demo ? "Демонстрационный режим" : "Табло аэропорта").font(.caption).foregroundStyle(.secondary)
                    Text(row.number).font(.system(.largeTitle, design: .default, weight: .bold))
                    HStack(spacing: 10) {
                        if !demo, let code = row.airlineCode { AirlineLogoView(airlineCode: code, size: 42) }
                        Text(row.airline ?? row.airlineCode ?? "Авиакомпания не указана")
                    }
                    Text(IumrahFlightIntelligencePolicy.status(row.status)).font(.headline)
                    if !demo && !(snapshot?.fresh() == true && row.sourceFresh(now: .now)) { Text("Актуальность статуса не подтверждена.").font(.footnote).foregroundStyle(.secondary) }
                }.iumrahLiveInformationCard()
                movement("Отправление", row.departure, departure: true)
                movement("Прибытие", row.arrival, departure: false)
                VStack(alignment: .leading, spacing: 8) {
                    fact("Тип самолёта", row.aircraft); fact("Бортовой номер", row.registration)
                    fact("Время обновления источника", row.updatedAt)
                    fact("Источник", demo ? "Демонстрация" : snapshot?.source)
                }.iumrahLiveInformationCard()
                if let premiumLeg { NavigationLink { IumrahFlightTrackingView(flight: .init(leg: premiumLeg, outbound: true, index: 0)) } label: { Text("Отслеживать самолёт") }.buttonStyle(IumrahSecondaryButtonStyle()) }
                if let premiumLeg { NavigationLink { ScrollView { IumrahPremiumFlightDetail(leg: premiumLeg, language: .russian).padding(IumrahDesign.pagePadding) }.navigationTitle("Детали рейса").toolbar(.hidden, for: .tabBar) } label: { Text("Подробнее о рейсе") }.buttonStyle(IumrahPrimaryButtonStyle()) }
            }.padding(IumrahDesign.pagePadding)
        }.background(Color.iumrahPageBackground.ignoresSafeArea()).navigationTitle("Рейс " + row.number).navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
    }
    private func fact(_ title: String, _ value: String?) -> some View {
        HStack(alignment: .top) { Text(title).foregroundStyle(.secondary); Spacer(minLength: 10); Text(value ?? "Нет данных").multilineTextAlignment(.trailing) }.font(.subheadline)
    }
    private func movement(_ title: String, _ m: IumrahAirportBoardMovement, departure: Bool) -> some View {
        let zone = m.airport.flatMap(FlightReferenceCatalog.timeZone(for:))
        return VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.system(.title2, design: .default, weight: .bold))
            Text((m.airport ?? "—") + " · " + (IumrahAirportBoardPolicy.cities[m.airport ?? ""] ?? m.city ?? "Город не указан")).font(.headline)
            fact("Плановое время", m.scheduled.display(zone: zone)); fact("Ожидаемое время", m.revised.display(zone: zone)); fact("Фактическое время (ВПП)", m.actual.display(zone: zone)); fact("Терминал", m.terminal); fact(departure ? "Выход на посадку" : "Выход прибытия", m.gate)
            if departure { fact("Стойки регистрации", m.checkInDesk) } else { fact("Багажная лента", m.baggageBelt) }
        }.iumrahLiveInformationCard()
    }
}

/// Explicit departure/arrival choices for every verified segment. No automatic
/// paid FIDS request until the user opens one of the boards.
struct IumrahAirportBoardLinks: View {
    let flight: IumrahJourneyFlight
    let bookingID: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Аэропорты перелёта").font(.headline)
            NavigationLink { IumrahAirportBoardScreen(bookingID: bookingID, initialAirport: flight.leg.origin, initialDirection: .departure) } label: { Text("Вылеты · " + flight.leg.origin) }.buttonStyle(IumrahSecondaryButtonStyle())
            NavigationLink { IumrahAirportBoardScreen(bookingID: bookingID, initialAirport: flight.leg.destination, initialDirection: .arrival) } label: { Text("Прилёты · " + flight.leg.destination) }.buttonStyle(IumrahSecondaryButtonStyle())
        }.iumrahLiveInformationCard()
    }
}
