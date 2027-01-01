import SwiftUI

/// A shared shelf, with live rows outside the horizontal editorial carousel.
/// The view is also used by preview, which supplies no operational callbacks/data.
struct IumrahAdaptiveCardShelf: View {
    let cards: [IumrahPageCard]
    let detail: (IumrahPageCard) -> String
    let isEnabled: (IumrahPageCard) -> Bool
    let open: (IumrahPageCard) -> Void

    private var groups: [[IumrahPageCard]] {
        var result: [[IumrahPageCard]] = []
        for card in cards {
            if card.style != .live, let last = result.last, last.first?.style == card.style {
                result[result.count - 1].append(card)
            } else { result.append([card]) }
        }
        return result
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(groups, id: \.self) { group in
                if group.first?.style == .live {
                    ForEach(group) { card in row(card) }
                } else {
                    IumrahHomeStorefrontShelf {
                        ForEach(group) { card in
                            if isEnabled(card) {
                                Button { open(card) } label: { editorial(card) }.buttonStyle(.plain)
                            } else { editorial(card) }
                        }
                    }
                }
            }
        }
    }
    private func editorial(_ card: IumrahPageCard) -> some View {
        IumrahHomeEditorialCard(eyebrow: card.action.title, title: card.title, subtitle: detail(card), compact: card.style == .compact) {
            if let asset = card.action.asset {
                GeometryReader { proxy in
                    Image(asset).resizable().scaledToFill().frame(width: proxy.size.width, height: proxy.size.height).clipped()
                }
            } else {
                ZStack {
                    Color.iumrahRaisedBackground
                    Image(systemName: card.action.symbol).font(.system(size: 36, weight: .medium)).foregroundStyle(Color.iumrahInk)
                }
            }
        }
        .accessibilityIdentifier("iumrah.adaptive.card.\(card.action.rawValue)")
    }
    @ViewBuilder private func row(_ card: IumrahPageCard) -> some View {
        if isEnabled(card) {
            Button { open(card) } label: { live(card, actionable: true) }.buttonStyle(.plain)
        } else { live(card, actionable: false) }
    }
    private func live(_ card: IumrahPageCard, actionable: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: card.action.symbol).font(.title2).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(card.title).font(.system(.headline, design: .default, weight: .semibold))
                Text(detail(card)).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if actionable { Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true) }
        }
        .foregroundStyle(.primary)
        .iumrahLiveInformationCard()
        .accessibilityIdentifier("iumrah.adaptive.card.\(card.action.rawValue)")
    }
}

/// Only actual, scoped sessions reach this view. Preview has its own view type,
/// local navigation and static data; it never instantiates this operational page.
struct IumrahAdaptivePageView: View {
    let page: IumrahPageDefinition
    let bookingID: String
    let openLegacy: (AppTab) -> Void
    var contextual = false
    var selectContextTab: ((AppTab) -> Void)? = nil
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.iumrahTabIsActive) private var activeTab
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var notifications = ClientNotificationCenter.shared
    @EnvironmentObject private var settings: AppSettingsStore
    @State private var destination: IumrahPageAction?
    @State private var tripShortcut: IumrahTripShortcut?
    @State private var refreshing = false
    @State private var itineraryError = false
    @State private var checkoutLoading = false
    @State private var checkoutError = false
    @State private var checkoutRefreshID = UUID()
    @State private var flightResults: [String: IumrahFlightDetailResult] = [:]
    @State private var flightLoading = false
    @State private var flightRequest = UUID()
    @State private var travelNow = Date()
    private var monitorsFlights: Bool { [.preparation, .ready, .travel].contains(page.phase) }
    private var flightItems: [IumrahJourneyFlight] { session.map(IumrahJourneyFlight.all) ?? [] }
    private var preferredJourneyFlight: IumrahJourneyFlight? { IumrahJourneyFlight.preferred(flightItems, results: flightResults, now: .now) }
    private var preferredAirportFlight: IumrahJourneyFlight? { IumrahJourneyFlight.airportPreferred(flightItems, results: flightResults, stage: context.stage, completed: page.phase == .completed) }
    private var flightDisrupted: Bool { flightItems.contains { item in guard let result = flightResults[item.id], IumrahFlightIntelligencePolicy.isFresh(result), let date = item.departureDate, abs(date.timeIntervalSinceNow) <= 48 * 3600 else { return false }; return result.detail.map(IumrahFlightIntelligencePolicy.hasScheduleImpact) == true } }
    private var flightAttention: Bool { flightDisrupted || flightItems.contains { item in flightResults[item.id].map { IumrahFlightIntelligencePolicy.recentOperationalChange($0) } == true } }
    private var isEarlyBooking: Bool { page.phase == .verification || page.phase == .payment }
    private var isPreparation: Bool { page.phase == .preparation || page.phase == .ready }

    private var session: StoredBookingSession? {
        guard let snapshot = bookings.journeySnapshot(accountToken: account.bearerToken),
              snapshot.presentation == .actual(page.phase), snapshot.operationalBookingID == bookingID else { return nil }
        return bookings.journeySessions(accountToken: account.bearerToken).first { $0.id == bookingID }
    }
    private var unread: [ClientSystemNotification] {
        notifications.homeNotifications.filter { !$0.isRead && $0.destinationBookingID == bookingID }
    }
    private var events: [BookingItineraryItem] {
        guard session != nil else { return [] }
        return bookings.cachedItinerary(for: bookingID, language: settings.language) ?? []
    }
    private var programmeCurrent: Bool {
        guard !bookings.itineraryOffline.contains(bookingID), let date = bookings.itineraryObservedAt[bookingID] else { return false }
        return (0...600).contains(travelNow.timeIntervalSince(date)) || abs(travelNow.timeIntervalSince(date)) < 60
    }
    private var travelEvents: [IumrahTravelEvent] { events.filter { $0.bookingID == bookingID }.map(\.travelEvent) }
    private var travelFlightFacts: [IumrahTravelFlightFact] {
        flightItems.compactMap { item in
            guard let departure = item.departureDate else { return nil }
            let result = bookings.travelOperationalResults[bookingID]?[item.id] ?? flightResults[item.id], detail = result?.detail
            return .init(outbound: item.outbound, scheduledDeparture: departure, scheduledArrival: item.arrivalDate,
                         expectedArrival: IumrahFlightIntelligencePolicy.date(detail?.arrivalActualUTC ?? detail?.arrivalActual ?? detail?.arrivalEstimatedUTC ?? detail?.arrivalRevised),
                         status: detail?.status, fresh: result.map { IumrahFlightIntelligencePolicy.isFresh($0, now: travelNow) } ?? false,
                         destination: item.leg.destination)
        }
    }
    private var travelSelection: IumrahTravelSelection? {
        bookings.travelSelection(id: bookingID).flatMap { $0.valid(at: travelNow) ? $0 : nil }
    }
    private var travelPresentation: IumrahTravelContext {
        IumrahTravelContextPolicy.resolve(events: travelEvents, flights: travelFlightFacts, manualStage: travelSelection?.stage, manualCity: travelSelection?.city, current: programmeCurrent, now: travelNow)
    }
    private var travelConflicts: Set<String> { IumrahTravelContextPolicy.conflicts(events: travelEvents, flights: travelFlightFacts) }
    private var nextEvent: BookingItineraryItem? {
        let next = IumrahTravelContextPolicy.next(travelEvents, now: travelNow)
        return events.first { $0.id == next?.id }
    }
    private var context: IumrahCardContext {
        var value = IumrahCardContext()
        value.hasUnreadJourneyUpdate = !unread.isEmpty
        value.hasNextEvent = nextEvent != nil
        value.flightDisrupted = flightAttention
        value.hasUpcomingFlight = [session?.outboundFlight, session?.inboundFlight].compactMap { $0 }.contains { (0...86400).contains($0.departureAt.timeIntervalSinceNow) }
        // Presentation only: never transition the lifecycle by calendar.
        if page.phase == .travel { value.stage = travelPresentation.stage }
        else if let active = events.first(where: { $0.executionState == "in_progress" }), let kind = active.kind { value.stage = IumrahTripMoment(serverKind: kind) }
        return value
    }
    private var cards: [IumrahPageCard] {
        IumrahAdaptivePages.cards(for: page, context: context).filter { card in
            // No inert operational CTA for a not-yet-connected provider.
            if card.action.requiresFutureIntegration { return false }
            if !contextual && page.tab == .booking && card.action == .airport { return false }
            if monitorsFlights && card.action == .flights && (page.tab == .home || page.tab == .flights) && preferredJourneyFlight != nil { return false }
            if page.tab == .documents && [.documents, .wallet].contains(card.action) { return false }
            if card.action == .nextEvent { return page.phase != .travel && (nextEvent != nil || itineraryError) }
            if page.phase == .travel && page.tab == .home && travelPresentation.city != nil && [.prayer, .weather].contains(card.action) { return false }
            if card.action == .notifications && page.tab == .home { return !unread.isEmpty }
            if isPreparation && card.style == .live {
                if page.tab == .home && card.action == .status { return false }
                if (page.tab == .flights || (page.tab == .home && page.phase == .ready)) && card.action == .flights { return false }
                if page.tab == .documents && card.action == .documents { return false }
            }
            return true
        }
    }
    @ViewBuilder private func rootPage<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if !contextual, let section = IumrahNativeTab(page.tab) {
            IumrahNativeTabPage(section, onRefresh: refresh,
                                helpContext: section == .support ? "support.active" : "bookings.active") {
                journeyActions
                content()
            }
        } else {
            IumrahRootScrollingPage(onRefresh: refresh, helpContext: "bookings.active",
                scrollingRefresh: true, showsNavigationControls: !contextual) {
                journeyActions
            } content: { content() }
        }
    }

    var body: some View {
        Group {
            if let session {
                rootPage {
                    VStack(alignment: .leading, spacing: IumrahDesign.pagePadding) {
                        journeyFacts(session)
                        if let snap = bookings.journeySnapshot(accountToken: account.bearerToken), !snap.syncState.isCurrent {
                            Text("Показаны последние доступные данные. Статус может обновиться после синхронизации.")
                                .font(.footnote).foregroundStyle(.secondary).iumrahLiveInformationCard()
                        }
                        if page.tab == .home && page.phase == .travel && itineraryError {
                            Button("Обновить программу") { Task { await refresh() } }.buttonStyle(IumrahSecondaryButtonStyle())
                        }
                        if (isEarlyBooking || isPreparation || page.phase == .travel) && page.tab == .home && !unread.isEmpty {
                            IumrahAdaptiveCardShelf(cards: cards.filter { $0.action == .notifications }, detail: { description($0, session: session) }, isEnabled: { available($0.action) }, open: { open($0.action) })
                        }
                        if isEarlyBooking {
                            IumrahBookingExperiencePanel(page: page, session: session,
                                checkout: bookings.cachedCheckout(id: bookingID, token: account.bearerToken),
                                isLoading: checkoutLoading, hasError: checkoutError,
                                refresh: { Task { await refresh() } }, open: { open($0) })
                        }
                        if monitorsFlights && (page.tab == .flights || (page.tab == .home && shouldShowFlightFirst)) {
                            flightPanel(session)
                        }
                        if page.phase == .travel && page.tab == .home {
                            IumrahTravelTodayPanel(context: travelPresentation, selection: travelSelection, next: nextEvent,
                                conflict: nextEvent.map { travelConflicts.contains($0.id) } ?? false,
                                offline: !programmeCurrent, choose: { stage, city in
                                    bookings.setTravelSelection(id: bookingID, stage: stage, city: city); travelNow = .now
                                }, open: { open($0) })
                            if let city = travelPresentation.city, activeTab, scenePhase == .active {
                                IumrahTravelWorshipPanel(city: city, open: { open($0) }).id(city)
                            }
                        }
                        if monitorsFlights && (page.tab == .booking || page.tab == .care), let flight = preferredAirportFlight {
                            airportContextPanel(flight)
                        }
                        if monitorsFlights && page.tab == .booking && flightDisrupted {
                            flightImpactPanel
                        }
                        if monitorsFlights && page.tab == .care && flightDisrupted {
                            flightImpactPanel
                            Button("Связаться с поддержкой") { open(.care) }.buttonStyle(IumrahPrimaryButtonStyle())
                        }
                        if page.phase == .travel && page.tab == .care { IumrahFamilyEntryCard() }
                        if page.phase == .completed && (page.tab == .home || page.tab == .booking) { IumrahPostTravelPanel(session: session) }
                        if isPreparation {
                            IumrahPreparationExperiencePanel(page: page, session: session,
                                checkout: bookings.cachedCheckout(id: bookingID, token: account.bearerToken),
                                isLoading: checkoutLoading, hasError: checkoutError,
                                refresh: { Task { await refresh() } }, open: { open($0) })
                        }
                        if page.tab == .documents {
                            IumrahTravelWalletPanel(bookingID: session.id)
                        }
                        if !contextual && IumrahNativeTab(page.tab) == nil {
                            Text(page.tab == .home ? "Актуально для вас" : IumrahAdaptivePages.title(page.tab, phase: page.phase))
                                .font(.system(.title2, design: .default, weight: .bold)).accessibilityAddTraits(.isHeader)
                        }
                        IumrahAdaptiveCardShelf(cards: cards.filter { !((isEarlyBooking || isPreparation || page.phase == .travel) && page.tab == .home && $0.action == .notifications) }, detail: { description($0, session: session) }, isEnabled: { available($0.action) }, open: { open($0.action) })
                        if monitorsFlights && page.tab == .home && !shouldShowFlightFirst { flightPanel(session) }

                        if page.tab == .booking && page.phase == .travel {
                            IumrahSmartItineraryView(session: session, items: events, conflicts: travelConflicts, flights: flightItems, flightResults: bookings.travelOperationalResults[bookingID] ?? flightResults, observedAt: bookings.itineraryObservedAt[bookingID], offline: !programmeCurrent, open: { open($0) })
                        } else if page.tab == .booking && page.phase != .completed {
                            BookingItineraryCalendarView(bookingID: session.id, startDate: session.booking.input.startDate, endDate: session.booking.input.endDate, booking: session.booking, presentation: .preview, onOpenFullSchedule: { open(.schedule) })
                        }
                        if page.tab == .booking, page.phase != .completed,
                           bookings.journeySessions(accountToken: account.bearerToken).contains(where: {
                               $0.journeyCandidate.status == .inactive || $0.journeyCandidate.status.phase == .completed
                           }) {
                            Button { destination = .history } label: {
                                IumrahTravelRow(title: IumrahNavigationCopy.pastTrips(settings.language), symbol: "clock.arrow.circlepath")
                                    .padding(.horizontal, IumrahDesign.cardPadding).iumrahSurface()
                            }
                            .buttonStyle(.plain)
                        }
                        if isPreparation && page.tab == .booking {
                            Text("В Мекке и Медине").font(.system(.title2, design: .default, weight: .bold)).accessibilityAddTraits(.isHeader)
                            JourneyTravelInfoView(initialPage: .prayer, onOpenPrayer: { open(.prayer) }, onOpenWeather: { open(.weather) }, showsPageSelector: true)
                        }
                    }.padding(.horizontal, IumrahDesign.pagePadding).padding(.bottom, 28)
                }
                .navigationDestination(item: $tripShortcut) { shortcut in
                    if let current = self.session {
                        switch shortcut {
                        case .find: IumrahFindBookingView().toolbar(.hidden, for: .tabBar)
                        case .saved: detail(.saved, session: current).toolbar(.hidden, for: .tabBar)
                        case .lovedOnes: IumrahFamilyCircleView()
                        case .airport: airportBoard(for: current, keepsTabBar: true)
                        }
                    }
                }
                .navigationDestination(item: $destination) { action in
                    if let current = self.session { detail(action, session: current).toolbar(.visible, for: .navigationBar).toolbar(.hidden, for: .tabBar) }
                    else { Text("Поездка больше недоступна.") }
                }
            } else {
                ContentUnavailableView("Поездка недоступна", systemImage: "suitcase", description: Text("Обновите состояние или выберите поездку из меню."))
            }
        }
        .task(id: detailTaskID) {
            guard activeTab, scenePhase == .active, let current = session else { return }
            if (isEarlyBooking || isPreparation || page.tab == .documents),
               bookings.cachedCheckout(id: current.id, token: account.bearerToken) == nil {
                await refreshCheckout(force: false)
            }
            guard !Task.isCancelled, page.phase == .travel else { return }
            travelNow = .now
            await refreshItinerary(force: false)
            publishTravelPresentation()
            // Local time advances the “next event” card without polling the server.
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                guard activeTab, scenePhase == .active, session != nil else { return }
                travelNow = .now
                publishTravelPresentation()
            }
        }
        .task(id: flightTaskID) {
            guard monitorsFlights, activeTab, scenePhase == .active, session != nil else { return }
            await refreshFlights(automatic: true, missingOnly: true)
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(300)) } catch { break }
                guard !Task.isCancelled, activeTab, scenePhase == .active, session != nil else { break }
                await refreshFlights(automatic: true)
            }
        }
        .onChange(of: travelPresentation) { _, _ in publishTravelPresentation() }
        .onChange(of: account.bearerToken) { _, _ in
            flightRequest = UUID(); flightResults = [:]; flightLoading = false
            destination = nil
            checkoutRefreshID = UUID(); checkoutLoading = false; checkoutError = false
            tripShortcut = nil
            itineraryError = false
        }
        .accessibilityIdentifier("iumrah.adaptive.actual.\(page.phase.rawValue).\(page.tab.rawValue)")
    }
    private var detailTaskID: String {
        [bookingID, page.phase.rawValue, session?.effectiveStatus ?? "", session?.accessToken ?? "",
         account.bearerToken ?? "", settings.language.rawValue, String(activeTab),
         String(scenePhase == .active)].joined(separator: "|")
    }

    @MainActor private func refresh() async {
        guard !refreshing, let previous = session else { return }
        refreshing = true
        defer { refreshing = false }
        let owner = account.bearerToken
        switch page.tab {
        case .booking: await bookings.refreshTrips()
        case .care: await bookings.refreshJourneyStatuses(restoringAccount: true)
        default: await bookings.refreshJourneyStatuses()
        }
        guard !Task.isCancelled, account.bearerToken == owner, session?.accessToken == previous.accessToken else { return }
        if isEarlyBooking || isPreparation || page.tab == .documents { await refreshCheckout(force: true) }
        guard !Task.isCancelled, account.bearerToken == owner, session?.accessToken == previous.accessToken else { return }
        if page.phase == .travel || (page.tab == .booking && page.phase != .completed) {
            travelNow = .now
            await refreshItinerary(force: true)
            publishTravelPresentation()
        }
        if monitorsFlights && !Task.isCancelled && account.bearerToken == owner { await refreshFlights(automatic: false) }
    }

    private var flightTaskID: String {
        ([bookingID, session?.accessToken ?? "", account.bearerToken ?? "", page.phase.rawValue, page.tab.rawValue, String(activeTab), String(scenePhase == .active)] + flightItems.map(\.id)).joined(separator: "|")
    }
    private var shouldShowFlightFirst: Bool {
        if page.tab == .flights || flightAttention || page.phase == .ready { return true }
        if page.phase == .travel && flightItems.contains(where: { $0.departureDate.map { (0...6*3600).contains($0.timeIntervalSinceNow) } == true }) { return true }
        return page.phase == .travel && context.stage.map { [IumrahTripMoment.departure, .arrival, .returning].contains($0) } == true
    }
    @ViewBuilder private func flightPanel(_ session: StoredBookingSession) -> some View {
        if let preferredJourneyFlight {
            VStack(alignment: .leading, spacing: 12) {
                Text(page.tab == .flights ? "Ваши перелёты" : "Ваш ближайший рейс").font(.system(.title2, design: .default, weight: .bold))
                if page.tab == .flights {
                    ForEach(flightItems) { flight in IumrahFlightIntelligenceCard(flight: flight, result: flightResults[flight.id]) }
                } else { IumrahFlightIntelligenceCard(flight: preferredJourneyFlight, result: flightResults[preferredJourneyFlight.id]) }
                Button("Подробнее о рейсах") { destination = .flights }.buttonStyle(IumrahPrimaryButtonStyle())
                if [.ready, .travel].contains(page.phase), preferredJourneyFlight.leg.stops == 0, preferredJourneyFlight.leg.verifiedNumber != nil {
                    NavigationLink { IumrahFlightTrackingView(flight: preferredJourneyFlight, bookingID: session.id) } label: { Text("Отслеживать самолёт") }.buttonStyle(IumrahSecondaryButtonStyle())
                }
                if page.tab == .flights {
                    IumrahAirportBoardLinks(flight: preferredJourneyFlight, bookingID: session.id)
                    if flightLoading { ProgressView().frame(maxWidth: .infinity) }
                    Button("Обновить рейсы") { Task { await refreshFlights(automatic: false) } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(flightLoading)
                }
            }
        }
    }
    private func airportContextPanel(_ flight: IumrahJourneyFlight) -> some View {
        let result = flightResults[flight.id]
        let fresh = result.map { IumrahFlightIntelligencePolicy.isFresh($0) } ?? false
        let direction = IumrahAirportBoardPolicy.suggestedDirection(status: result?.detail?.status, fresh: fresh, arrivalStage: context.stage == .arrival, departure: flight.departureDate, arrival: flight.arrivalDate, now: .now)
        let detail = fresh ? result?.detail : nil
        return VStack(alignment: .leading, spacing: 8) {
            Text("Аэропорт · " + (direction == .departure ? flight.leg.origin : flight.leg.destination)).font(.headline)
            if let terminal = direction == .departure ? detail?.departureTerminal : detail?.arrivalTerminal { Text("Терминал: " + terminal).font(.subheadline) }
            if direction == .departure {
                if let gate = detail?.departureGate { Text("Выход на посадку: " + gate).font(.subheadline) }
                if let desk = detail?.checkInDesk { Text("Стойки регистрации: " + desk).font(.subheadline) }
            } else if let belt = detail?.baggageBelt { Text("Багажная лента: " + belt).font(.subheadline) }
            if !fresh { Text("Оперативные данные не подтверждены.").font(.caption).foregroundStyle(.secondary) }
            if page.tab != .booking {
                Button(IumrahNavigationCopy.airport(settings.language)) { destination = .airport }
                    .buttonStyle(IumrahSecondaryButtonStyle())
            }
        }.iumrahLiveInformationCard()
    }
    private var flightImpactPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Изменения перелёта").font(.headline)
            ForEach(flightItems.filter { item in
                guard let result = flightResults[item.id], IumrahFlightIntelligencePolicy.isFresh(result), let date = item.departureDate, abs(date.timeIntervalSinceNow) <= 48 * 3600 else { return false }
                return result.detail.map(IumrahFlightIntelligencePolicy.hasScheduleImpact) == true
            }) { item in
                Text((item.leg.verifiedNumber ?? item.leg.number) + " · изменилось расписание или статус").font(.subheadline)
            }
            Text("Время встречи, трансфера и заселения может потребовать уточнения. Согласованный маршрут не изменён автоматически.").font(.footnote).foregroundStyle(.secondary)
            Button("Открыть рейсы") { destination = .flights }.buttonStyle(IumrahSecondaryButtonStyle())
        }.iumrahLiveInformationCard()
    }
    @MainActor private func refreshFlights(automatic: Bool, missingOnly: Bool = false) async {
        guard let current = session, monitorsFlights, !flightLoading, activeTab, scenePhase == .active else { return }
        let items = flightItems.filter { item in
            if !automatic { return true }
            if missingOnly, flightResults[item.id] != nil { return false }
            guard let departure = item.departureDate else { return false }
            return IumrahFlightIntelligencePolicy.canPoll(departure: departure, arrival: item.arrivalDate, now: .now)
        }
        guard !items.isEmpty, !Task.isCancelled else { return }
        let token = account.bearerToken, generation = UUID()
        flightRequest = generation; flightLoading = true
        defer { if flightRequest == generation { flightLoading = false } }
        for item in items.prefix(8) {
            let value = await item.fetch(force: !automatic)
            guard !Task.isCancelled, flightRequest == generation, token == account.bearerToken, session?.accessToken == current.accessToken, flightItems.contains(item) else { return }
            flightResults[item.id] = value
            if page.phase == .travel { travelNow = .now; bookings.recordTravelFlight(id: current.id, flightID: item.id, result: value); publishTravelPresentation() }
            notifications.observeFlight(item, result: value, bookingID: current.id)
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
            await IumrahFlightActivityManager.shared.update(item, bookingID: current.id, result: value)
            #endif
        }
        if page.phase == .travel, !Task.isCancelled, flightRequest == generation, token == account.bearerToken, session?.accessToken == current.accessToken {
            await IumrahJourneyReminderScheduler.synchronize(bookings.journeySessions(accountToken: account.bearerToken), itineraries: bookings.reminderItineraries, operationalResults: bookings.travelOperationalResults)
        }
    }
    private func refreshCheckout(force: Bool) async {
        guard let current = session else { return }
        let token = account.bearerToken
        let request = UUID()
        checkoutRefreshID = request
        checkoutLoading = true
        defer { if checkoutRefreshID == request { checkoutLoading = false } }
        do {
            _ = try await bookings.loadCheckout(id: current.id, token: token, force: force)
            guard !Task.isCancelled, checkoutRefreshID == request, token == account.bearerToken, session?.accessToken == current.accessToken else { return }
            checkoutError = false
        } catch {
            if !Task.isCancelled, checkoutRefreshID == request, token == account.bearerToken, session?.accessToken == current.accessToken, !(error is CancellationError) { checkoutError = true }
        }
    }
    private func publishTravelPresentation() {
        guard page.phase == .travel, activeTab, scenePhase == .active, session != nil else { return }
        bookings.publishTravelContext(id: bookingID, value: travelPresentation)
    }
    private func refreshItinerary(force: Bool) async {
        guard let trip = session else { return }
        let token = account.bearerToken
        do {
            let language = settings.language
            if !force, bookings.cachedItinerary(for: bookingID, language: language) != nil {
                itineraryError = false
                return
            }
            _ = try await bookings.loadItinerary(for: bookingID, language: language, force: force)
            guard !Task.isCancelled, token == account.bearerToken, session?.accessToken == trip.accessToken else { return }
            itineraryError = false; travelNow = .now
            await IumrahJourneyReminderScheduler.synchronize(bookings.journeySessions(accountToken: account.bearerToken), itineraries: bookings.reminderItineraries, operationalResults: bookings.travelOperationalResults)
        } catch {
            if !Task.isCancelled, !(error is CancellationError), token == account.bearerToken, session?.accessToken == trip.accessToken {
                itineraryError = true; travelNow = .now
                await IumrahJourneyReminderScheduler.synchronize(bookings.journeySessions(accountToken: account.bearerToken), itineraries: bookings.reminderItineraries, operationalResults: bookings.travelOperationalResults)
            }
        }
    }
    @ViewBuilder
    private func journeyFacts(_ session: StoredBookingSession) -> some View {
        if page.tab != .care && page.tab != .account {
            VStack(alignment: .leading, spacing: 8) {
                if page.tab == .home && page.phase == .payment {
                    Text(session.booking.totalUsd.formatted(.currency(code: "USD").locale(Locale(identifier: "ru_RU"))))
                        .font(.system(.title, design: .default, weight: .bold)).monospacedDigit()
                    Text("Стоимость пакета по бронированию").font(.caption)
                } else if page.tab == .home && page.phase == .ready, let departure = session.outboundFlight?.departureAt ?? IumrahBookingExperiencePolicy.parseDate(session.booking.generatorTrace?.outbound.departureAt), departure > .now {
                    TimelineView(.periodic(from: .now, by: 60)) { timeline in
                        let minutes = IumrahPreparationPolicy.countdown(departure, now: timeline.date)
                        Text(minutes.map { "\($0 / 1440) дн. · \(($0 / 60) % 24) ч · \($0 % 60) мин" } ?? "Уточните статус отправления")
                            .font(.system(.title2, design: .default, weight: .bold)).monospacedDigit()
                    }
                    Text("До отправления по сохранённому расписанию").font(.caption)
                } else if page.tab == .flights {
                    Text(flightHeadline(session)).font(.system(.title2, design: .default, weight: .bold))
                    if let offer = preferredFlight(session) {
                        let iso = ISO8601DateFormatter()
                        let departure = IumrahPremiumFlightLeg.localParts(iso.string(from: offer.departureAt), code: offer.origin)
                        let arrival = IumrahPremiumFlightLeg.localParts(iso.string(from: offer.arrivalAt), code: offer.destination)
                        Text("\(offer.flightNumber) · \(departure?.time ?? "—") → \(arrival?.time ?? "—")")
                            .font(.system(.title3, design: .default, weight: .semibold)).monospacedDigit()
                        if let departure { Text(departure.day + " · местное время аэропорта").font(.caption) }
                    }
                    Text("Сохранённое расписание · оперативные сведения в деталях рейса").font(.caption)
                } else if page.tab == .home || page.tab == .booking {
                    Text("\(session.booking.input.startDate) — \(session.booking.input.endDate) · \(session.booking.input.travelers.totalPeople) чел.")
                        .font(.subheadline)
                    if page.tab == .home { IumrahJourneyProgress(current: (IumrahJourneyPhase.bookingPhases.firstIndex(of: page.phase) ?? 0) + 1, total: 6, accessibilityTitle: "Этап бронирования") }
                } else if page.tab == .documents {
                    Text(session.displayBookingNumber).font(.headline.monospacedDigit())
                } else if page.tab == .hotels {
                    Text(session.booking.hotelNames.makkah).font(.headline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Color.iumrahInk)
            .iumrahCard()
        }
    }

    @ViewBuilder
    private var journeyActions: some View {
        let travelQuick = travelPresentation.stage?.travelQuickActions ?? [.schedule, .prayer, .documents, .guide]
        let source = page.phase == .travel && page.tab == .home ? travelQuick : page.quick
        let trips = page.tab == .booking && !contextual
        let quick = source.filter { available($0) && (!trips || ![.history, .saved, .airport].contains($0)) }
        if trips {
            IumrahHeaderPills(
                tripActions: quick.map { ($0.title, $0.symbol) }, language: settings.language,
                onPrimary: { open(quick[$0]) }, onShortcut: { tripShortcut = $0 }
            )
        } else if !quick.isEmpty {
            IumrahHeaderPills(labels: quick.map(\.title), symbols: quick.map(\.symbol)) { index in
                if quick.indices.contains(index) { open(quick[index]) }
            }
        }
    }

    private func available(_ action: IumrahPageAction) -> Bool {
        guard session != nil, !action.requiresFutureIntegration else { return false }
        if action == .wallet && page.phase == .discovery { return false }
        return true
    }
    private func open(_ action: IumrahPageAction) {
        guard available(action) else { return }
        if action == .care && (isEarlyBooking || isPreparation) {
            if page.tab == .care {
                if bookings.canUseCareChat(for: bookingID) { destination = .care } else { chrome.requestedChatBookingID = nil; openLegacy(.care) }
            } else { selectPrimary(.care) }
            return
        }
        // Hotel details in a booking belong to that booking, even when the
        // second root shows the public package catalogue.
        if action == .hotels {
            destination = .hotels
            return
        }
        if let target = IumrahAdaptivePages.targetTab(for: action, phase: page.phase, from: page.tab) {
            // Contextual navigation does not replay a legacy deep link.
            selectPrimary(target); return
        }
        // The former Flights/Documents tab roots keep their operational panels,
        // but open as scoped contextual screens from the five-tab shell.
        if !contextual && page.tab != .flights && page.tab != .documents {
            if action == .flights {
                chrome.openJourneyContext(.flights, bookingID: bookingID); return
            }
            if action == .documents {
                chrome.openJourneyContext(.documents, bookingID: bookingID); return
            }
        }
        switch action {
        case .discovery: chrome.startNewTrip()
        case .profile: openLegacy(.account)
        case .care where page.phase == .travel:
            if bookings.canUseCareChat(for: bookingID) { destination = .care }
            else { chrome.requestedChatBookingID = nil; openLegacy(.care) }
        case .care, .feedback: chrome.requestedChatBookingID = nil; openLegacy(.care)
        case .history: destination = .history
        case .esim: destination = .esim
        default: destination = action
        }
    }
    private func selectPrimary(_ tab: AppTab) {
        if let selectContextTab { selectContextTab(tab) }
        else { chrome.currentTab = tab }
        IumrahHaptics.selection()
    }
    private func flightHeadline(_ trip: StoredBookingSession) -> String {
        let route = trip.booking.route
        if let offer = preferredFlight(trip) { return "\(offer.origin) → \(offer.destination)" }
        return "\(route.originCode) → \(route.outboundDestination)"
    }
    private func preferredFlight(_ trip: StoredBookingSession) -> FlightOffer? {
        let offers = [trip.outboundFlight, trip.inboundFlight].compactMap { $0 }.sorted { $0.departureAt < $1.departureAt }
        return offers.first { $0.departureAt > .now } ?? offers.last
    }
    private func description(_ card: IumrahPageCard, session: StoredBookingSession) -> String {
        switch card.action {
        case .status: return session.journeyCandidate.status.phase?.title ?? "Статус уточняется"
        case .updates: return session.orderedStatusHistory.last.map { (IumrahJourneyBookingStatus($0.newStatus).phase?.title ?? "Статус уточняется") + " · " + String($0.createdAt.prefix(10)) } ?? "История изменений пока недоступна"
        case .notifications: return unread.first?.title ?? "Центр уведомлений"
        case .nextEvent: return nextEvent.map { [$0.title, $0.dateLocal, $0.timeLocal ?? "", $0.location].filter { !$0.isEmpty }.joined(separator: " · ") } ?? "Не удалось обновить программу"
        case .flights:
            if let item = preferredJourneyFlight, let result = flightResults[item.id], IumrahFlightIntelligencePolicy.isFresh(result) { return item.leg.origin + " → " + item.leg.destination + " · " + IumrahFlightIntelligencePolicy.status(result.detail?.status) }
            return flightHeadline(session) + " · сохранённое расписание"
        case .hotels:
            let names = [session.booking.hotelNames.makkah, session.booking.hotelNames.madinah].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.joined(separator: " · ")
            return names.isEmpty ? "Данные проживания уточняются" : names
        case .airport: return "Вылеты и прилёты · данные источника при наличии"
        case .documents:
            if let checkout = bookings.cachedCheckout(id: session.id, token: account.bearerToken),
               !isPreparation || IumrahPreparationPolicy.acceptsCheckout(phase: page.phase, status: checkout.status, ok: checkout.ok) {
                return "Документов в ответе сервера: \(checkout.documents.count) · открыть оформление"
            }
            return "Проверить опубликованные документы"
        case .overview where page.phase == .completed || page.phase == .payment || page.phase == .verification:
            return "\(session.booking.totalUsd.formatted(.currency(code: "USD").locale(Locale(identifier: "ru_RU")))) · \(session.booking.input.travelers.totalPeople) чел."
        case .wallet: return "Защищённый кошелёк и идентификация"
        case .feedback: return "Поделиться впечатлениями с командой"
        case .preparation: return "Личный список вещей и действий перед отправлением"
        case .payment where page.phase != .payment: return "Подтверждения и сведения по бронированию"
        default: return card.subtitle
        }
    }
    @ViewBuilder private func airportBoard(for session: StoredBookingSession, keepsTabBar: Bool) -> some View {
        if let flight = preferredAirportFlight {
            let result = flightResults[flight.id]
            let direction: IumrahAirportBoardDirection = page.phase == .completed ? .arrival :
                IumrahAirportBoardPolicy.suggestedDirection(
                    status: result?.detail?.status, fresh: result.map { IumrahFlightIntelligencePolicy.isFresh($0) } ?? false,
                    arrivalStage: context.stage == .arrival, departure: flight.departureDate, arrival: flight.arrivalDate, now: .now)
            IumrahAirportBoardScreen(bookingID: session.id,
                                     initialAirport: direction == .departure ? flight.leg.origin : flight.leg.destination,
                                     initialDirection: direction, keepsTabBar: keepsTabBar)
        } else {
            IumrahAirportBoardScreen(bookingID: session.id, keepsTabBar: keepsTabBar)
        }
    }

    @ViewBuilder private func detail(_ action: IumrahPageAction, session: StoredBookingSession) -> some View {
        switch action {
        case .status, .payment: BookingStatusView(bookingID: session.id)
        case .documents: IumrahTravelWalletScreen(bookingID: session.id)
        case .passports: IumrahBookingPassportsView(bookingID: session.id)
        case .schedule, .nextEvent:
            if page.phase == .travel {
                ScrollView { IumrahSmartItineraryView(session: session, items: events, conflicts: travelConflicts, flights: flightItems, flightResults: bookings.travelOperationalResults[bookingID] ?? flightResults, observedAt: bookings.itineraryObservedAt[bookingID], offline: !programmeCurrent, open: { destination = nil; open($0) }).padding(IumrahDesign.pagePadding) }.navigationTitle("Маршрут")
            } else { BookingScheduleView(bookingID: session.id) }
        case .overview, .hotels, .services: BookingDetailView(bookingID: session.id)
        case .team: IumrahGuideTransferView(bookingID: session.id)
        case .guide: UmrahFlowRootView(initialStage: .start, guideLanguage: .russian)
        case .preparation:
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    IumrahPreparationChecklist(session: session)
                    NavigationLink { UmrahFlowRootView(initialStage: .start, guideLanguage: .russian) } label: {
                        Text("Открыть гид по умре").frame(maxWidth: .infinity)
                    }.buttonStyle(IumrahPrimaryButtonStyle())
                }.padding(IumrahDesign.pagePadding)
            }.navigationTitle("Подготовка к умре")
        case .prayer:
            if page.phase == .travel { IumrahTravelWorshipScreen(initialCity: travelPresentation.city, initialPage: .prayer) }
            else { JourneyTravelInfoScreen(initialPage: .prayer) }
        case .weather:
            if page.phase == .travel { IumrahTravelWorshipScreen(initialCity: travelPresentation.city, initialPage: .weather) }
            else { JourneyTravelInfoScreen(initialPage: .weather) }
        case .esim: ESIMView(bookingID: session.id)
        case .notifications: AccountNotificationsView()
        case .terms: IumrahPolicyDetailView(kind: .refund)
        case .saved: SavedJourneysView()
        case .history:
            IumrahTripsHistoryView(initialScopePast: true) { trip in
                if bookings.selectJourneyBooking(id: trip.id) { destination = nil; chrome.navigate(to: .home) }
            }
        case .wallet:
            IumrahTravelWalletScreen(bookingID: session.id)
        case .flights, .tracking, .baggage: IumrahAdaptiveFlightDetails(session: session)
        case .updates:
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(session.orderedStatusHistory.enumerated()), id: \.offset) { _, entry in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(IumrahJourneyBookingStatus(entry.newStatus).phase?.title ?? "Статус уточняется").font(.headline)
                            Text(entry.createdAt).font(.caption).foregroundStyle(.secondary)
                        }.iumrahLiveInformationCard()
                    }
                    if session.orderedStatusHistory.isEmpty { Text("История изменений пока недоступна") }
                }.padding(IumrahDesign.cardPadding)
            }.navigationTitle("История статусов")
        case .care: BookingChatView(bookingID: session.id)
        case .airport: airportBoard(for: session, keepsTabBar: false)
        case .profile, .discovery, .feedback: EmptyView() // handled before navigation; unavailable actions never create a destination
        }
    }
}

