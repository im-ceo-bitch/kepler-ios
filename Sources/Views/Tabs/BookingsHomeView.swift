import Foundation
import SwiftUI
import UIKit

struct BookingsHomeView: View {
    private enum Destination: Hashable {
        case shortcut(IumrahTripShortcut), pastTrips, archived(String), checkout(String), tools(String)
    }

    @EnvironmentObject private var journey: JourneyStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    #if IUMRAH_AI_PILOT
    @Environment(\.iumrahTabIsActive) private var aiTabActive05
    @Environment(\.iumrahObserverNavigation) private var aiObserver05
    @Environment(\.iumrahRootNavigationSuppressed) private var aiSuppressed05
    @Environment(\.scenePhase) private var aiScene05
    @State private var aiTripID05: String?

    private var aiScope05: String? {
        guard !aiObserver05, !aiSuppressed05 else { return nil }
        return bookings.aiVisibleScope05(account)
    }
    private var aiActiveScope05: String? {
        guard aiTabActive05, chrome.currentTab == .booking, aiScene05 == .active else { return nil }
        return aiScope05
    }
    private var aiTripRequest05: UUID? {
        guard aiActiveScope05 != nil, bookings.aiNavigation05?.care == false else { return nil }
        return bookings.aiNavigation05?.nonce
    }
    private var showAITrips05: Bool {
        aiScope05 != nil && (!bookings.aiTrips05.isEmpty || bookings.aiLoading05 || bookings.aiRetry05)
    }
    #endif
    @State private var pendingDeleteID: String?
    @State private var deleteError: String?
    @State private var refreshError: String?
    @State private var checkoutError: String?
    @State private var showZiyarats = false
    @State private var destination: Destination?
    @State private var selectedRoute: IumrahTripRoute?
    @State private var serviceRefresh: IumrahTripServiceRefresh?
    @State private var airportDraft = IumrahAirportBoardDraft()

    /// A single per-render snapshot. Never mix sessions from one account with
    /// the selection of another while the root is binding its credentials.
    private struct Trips {
        let sessions: [StoredBookingSession]
        let selected: StoredBookingSession?
        let unknownStatus: Bool
        var panel: IumrahTripPanel = .status
        var stale = false

        var hasPastTrips: Bool {
            sessions.contains {
                let status = $0.journeyCandidate.status
                return status == .inactive || status.phase == .completed
            }
        }
    }

    private var trips: Trips {
        let token = account.bearerToken
        guard let snapshot = bookings.journeySnapshot(accountToken: token), !snapshot.presentation.isPreview else {
            return Trips(sessions: [], selected: nil, unknownStatus: false,
                         panel: selectedRoute?.panel(for: nil) ?? .status)
        }
        let scoped = bookings.journeySessions(accountToken: token)
        let selected = scoped.first {
            $0.id == snapshot.actualBookingID && $0.journeyCandidate.status.isActive
        }
        return Trips(sessions: scoped, selected: selected,
                     unknownStatus: snapshot.unavailableReason == .unknownStatus && !scoped.isEmpty,
                     panel: selectedRoute?.panel(for: selected?.id) ?? .status,
                     stale: snapshot.syncState == .failed || snapshot.syncState == .partial)
    }

    private func bookingTabContent(_ trips: Trips) -> some View {
        VStack(spacing: IumrahFoundation.Space.sm) {
            #if IUMRAH_AI_PILOT
            if showAITrips05, trips.panel == .status {
                AITripRows05 { id in aiTripID05 = id }
                    .padding(.horizontal, IumrahDesign.pagePadding)
                    .opacity(aiScene05 == .active ? 1 : 0)
                    .privacySensitive()
            }
            #endif
            if trips.unknownStatus {
                journeyStatusUnavailable
            } else if let activeSession = trips.selected {
                if trips.stale && refreshError == nil {
                    Text(localized("Показаны последние данные. Потяните вниз, чтобы обновить статус.",
                                   "Last known status. Pull down to refresh.", "Oxirgi holat. Yangilash uchun pastga torting.",
                                   "Охирги ҳолат. Янгилаш учун пастга тортинг."))
                        .font(.footnote).foregroundStyle(.secondary)
                        .padding(.horizontal, IumrahDesign.pagePadding)
                }
                activeBookingHub(activeSession, sessions: trips.sessions, panel: trips.panel)
                    .id(activeSession.id)
            } else if account.account != nil && bookings.accountTripsRestoreState == .failed {
                accountBookingRestoreNotice(failed: true)
            } else if account.account != nil && bookings.accountTripsRestoreState != .loaded {
                accountBookingRestoreNotice(failed: false)
            } else {
                #if IUMRAH_AI_PILOT
                if !showAITrips05 || trips.panel != .status { emptyBookingHome }
                #else
                emptyBookingHome
                #endif
            }
            if trips.hasPastTrips {
                Button { destination = .pastTrips } label: {
                    IumrahTravelRow(
                        title: IumrahNavigationCopy.pastTrips(settings.language),
                        symbol: "clock.arrow.circlepath"
                    )
                    .padding(.horizontal, IumrahDesign.cardPadding)
                    .iumrahSurface()
                }
                .buttonStyle(.plain)
                .padding(.horizontal, IumrahDesign.pagePadding)
            }
        }
    }

    private var journeyStatusUnavailable: some View {
        VStack(spacing: IumrahFoundation.Space.sm) {
            IumrahDiscoveryStatus(kind: .failed,
                title: localized("Статус поездки уточняется", "Trip status is being verified", "Safar holati aniqlanmoqda", "Сафар ҳолати аниқланмоқда"),
                detail: localized("Сервер вернул неизвестное состояние. Обновите данные или обратитесь в поддержку.", "The server returned an unknown status. Refresh or contact support.", "Holat noma’lum. Yangilang yoki yordamga murojaat qiling.", "Ҳолат номаълум. Янгиланг ёки ёрдамга мурожаат қилинг."),
                symbol: "arrow.trianglehead.clockwise", actionTitle: localized("Обновить статус", "Refresh status", "Holatni yangilash", "Ҳолатни янгилаш"),
                action: { Task { await bookings.refreshJourneyStatuses() } })
            Button(localized("Связаться с поддержкой", "Contact support", "Yordamga murojaat qilish", "Ёрдамга мурожаат қилиш")) { chrome.navigate(to: .care) }
                .buttonStyle(IumrahSecondaryButtonStyle())
        }.padding(.horizontal, IumrahDesign.pagePadding)
    }

    private func accountBookingRestoreNotice(failed: Bool) -> some View {
        IumrahDiscoveryStatus(kind: failed ? .failed : .loading,
            title: failed ? localized("Не удалось загрузить бронирования", "Could not load bookings", "Bronlarni yuklab bo‘lmadi", "Бронларни юклаб бўлмади") : localized("Проверяем ваши поездки", "Checking your trips", "Safarlaringizni tekshiryapmiz", "Сафарларингизни текширяпмиз"),
            detail: failed ? localized("Проверьте интернет и попробуйте снова.", "Check your connection and try again.", "Internetni tekshirib qayta urinib ko‘ring.", "Интернетни текшириб қайта уриниб кўринг.") : nil,
            symbol: "wifi.exclamationmark",
            actionTitle: failed ? localized("Повторить", "Try again", "Qayta urinish", "Қайта уриниш") : nil, action: {
                if let token = account.bearerToken { Task { await bookings.restoreAccountTrips(token: token) } }
            }).padding(.horizontal, IumrahDesign.pagePadding)
    }

    private func helpContext(_ snapshot: Trips) -> String {
        switch snapshot.panel {
        case .status: return snapshot.selected == nil ? "bookings.empty" : "bookings.active"
        case .package: return "bookings.package"
        case .airport: return "bookings.airport"
        case .lovedOnes: return "bookings.lovedOnes"
        case .schedule: return "bookings.schedule"
        }
    }

    var body: some View {
        let snapshot = trips
        return IumrahNativeTabPage(.trips, onRefresh: { await refreshBookings() },
                                   helpContext: helpContext(snapshot),
                                   header: { bookingControls(snapshot) }) {
            switch snapshot.panel {
            case .airport:
                IumrahAirportBoardScreen(bookingID: snapshot.selected?.id,
                                         initialAirport: snapshot.selected == nil ? journey.trip.originCode : nil,
                                         embedded: true, draft: airportDraft)
                    .id(snapshot.selected?.id)
            case .lovedOnes:
                IumrahFamilyCircleView(embedded: true)
            case .status, .package, .schedule:
                if let refreshError {
                    Text(refreshError)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, IumrahDesign.pagePadding)
                }
                bookingTabContent(snapshot)
            }
        }
        .onPreferenceChange(IumrahTripRefreshKey.self) { serviceRefresh = $0 }
        .confirmationDialog(
            L10n.text("booking_delete_confirm_title", settings.language),
            isPresented: Binding(
                get: { pendingDeleteID != nil },
                set: { if !$0 { pendingDeleteID = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(L10n.text("booking_delete_confirm_action", settings.language), role: .destructive) {
                guard let id = pendingDeleteID else { return }
                pendingDeleteID = nil
                Task { await deleteBooking(id) }
            }
            Button(L10n.text("cancel", settings.language), role: .cancel) { pendingDeleteID = nil }
        } message: {
            Text(L10n.text("booking_delete_confirm_body", settings.language))
        }
        .navigationDestination(isPresented: $chrome.shouldStartTripBuilder) {
            TripBuilderView()
        }
        .navigationDestination(isPresented: $chrome.shouldStartFlightFirstBuilder) {
            FlightFirstPackageFlowView()
        }
        #if IUMRAH_AI_PILOT
        .task(id: aiActiveScope05) {
            guard aiActiveScope05 != nil else { return }
            await bookings.refreshAITrips05()
        }
        .onChange(of: aiTripRequest05, initial: true) { _, nonce in
            guard nonce != nil, let route = bookings.takeAITripNavigation05(care: false) else { return }
            selectedRoute = nil
            aiTripID05 = route.id
        }
        .navigationDestination(item: $aiTripID05) { id in
            AITripDetail05(id: id, care: false).id(id)
        }
        #endif
        .onAppear { openRequestedTrip() }
        .onChange(of: chrome.currentTab) { _, _ in openRequestedTrip() }
        .onChange(of: snapshot.selected?.id) { _, value in
            airportDraft = IumrahAirportBoardDraft()
            refreshError = nil
            deleteError = nil
            pendingDeleteID = nil
            if selectedRoute?.id != value { selectedRoute = nil }
            switch destination {
            case .checkout(let id), .tools(let id):
                if value != id { destination = nil }
            default: break
            }
        }
        .onChange(of: account.bearerToken) { _, _ in
            airportDraft = IumrahAirportBoardDraft()
            refreshError = nil
            deleteError = nil
            pendingDeleteID = nil
            selectedRoute = nil
            checkoutError = nil
            if destination != .shortcut(.find) && destination != .shortcut(.saved) {
                destination = nil
            }
        }
        .onChange(of: snapshot.sessions.map(\.id)) { _, _ in
            openRequestedTrip()
        }
        .navigationDestination(item: $destination) { destination in
            switch destination {
            case .shortcut(.find): IumrahFindBookingView()
            case .shortcut(.saved): SavedJourneysView()
            case .pastTrips: IumrahTripsHistoryView(initialScopePast: true)
            case let .archived(id):
                if snapshot.sessions.contains(where: { $0.id == id }) {
                    BookingDetailView(bookingID: id)
                }
            case let .checkout(id):
                if snapshot.selected?.id == id {
                    checkoutPage(id: id)
                }
            case let .tools(id):
                if let current = snapshot.selected, current.id == id,
                   let phase = current.journeyCandidate.status.phase,
                   let page = IumrahAdaptivePages.definition(phase, .booking) {
                    IumrahAdaptivePageView(page: page, bookingID: id, openLegacy: { chrome.navigate(to: $0) },
                                           contextual: true)
                        .navigationTitle(toolsTitle)
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
        .navigationDestination(isPresented: $showZiyarats) {
            ZiyaratJourneyView()
                .environmentObject(settings)
                .environmentObject(chrome)
        }
    }

    private func checkoutPage(id: String) -> some View {
        ScrollView {
            VStack(spacing: IumrahFoundation.Space.md) {
                if let checkoutError {
                    Text(checkoutError).font(.footnote).foregroundStyle(.secondary)
                }
                PilgrimCheckoutView(bookingID: id, presentation: .bookingStatus)
            }
            .padding(IumrahDesign.pagePadding)
        }
        .navigationTitle(checkoutTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .refreshable {
            let owner = account.bearerToken
            guard trips.selected?.id == id else { return }
            checkoutError = nil
            do {
                _ = try await bookings.loadCheckout(id: id, token: owner, force: true)
            } catch {
                guard account.bearerToken == owner, trips.selected?.id == id,
                      !Task.isCancelled, !(error is CancellationError) else { return }
                checkoutError = L10n.error(error, settings.language)
            }
        }
    }

    private func openRequestedTrip() {
        guard chrome.currentTab == .booking, let route = chrome.requestedTrip, let id = route.id,
              let session = trips.sessions.first(where: { $0.id == id }) else { return }
        let status = session.journeyCandidate.status
        if status == .inactive || status.phase == .completed {
            destination = .archived(id)
        } else {
            guard bookings.selectJourneyBooking(id: id) else { return }
            selectedRoute = status.isActive ? route : nil
        }
        chrome.clearTripRequest()
    }

    // Initial restoration belongs to the journey store. A return to the tab
    // must never trigger a full sync or an additional checkout request.
    @MainActor private func refreshBookings() async {
        let owner = account.bearerToken
        let snapshot = trips
        let initial = snapshot.selected
        let panel = snapshot.panel
        if panel == .airport || panel == .lovedOnes {
            if let serviceRefresh, serviceRefresh.panel == panel {
                await serviceRefresh.action()
            }
            return
        }
        #if IUMRAH_AI_PILOT
        if aiActiveScope05 != nil, panel == .status {
            await bookings.refreshAITrips05(force: true)
            guard !Task.isCancelled, account.bearerToken == owner else { return }
        }
        #endif
        refreshError = nil
        await bookings.refreshTrips()
        guard !Task.isCancelled, account.bearerToken == owner,
              let initial, let current = trips.selected, initial.id == current.id else { return }
        if bookings.journeySnapshot.syncState == .partial || bookings.journeySnapshot.syncState == .failed {
            refreshError = localized("Не удалось обновить все данные. Потяните вниз, чтобы повторить.",
                "Some updates failed. Pull down to retry.", "Ma’lumotlar to‘liq yangilanmadi. Qayta urinish uchun pastga torting.",
                "Маълумотлар тўлиқ янгиланмади. Қайта уриниш учун пастга тортинг.")
        }

        // A new access scope or lifecycle automatically reloads its own child.
        guard trips.panel == panel, initial.accessToken == current.accessToken,
              initial.effectiveStatus == current.effectiveStatus else { return }
        guard panel == .schedule else { return }
        do {
            _ = try await bookings.loadItinerary(for: current.id, language: settings.language, force: true)
        } catch {
            guard !Task.isCancelled, !(error is CancellationError), account.bearerToken == owner,
                  trips.selected?.id == current.id, trips.panel == panel else { return }
            refreshError = L10n.error(error, settings.language)
        }
    }

    // MARK: - Active booking

    @ViewBuilder
    private func bookingPanelContent(_ session: StoredBookingSession, panel: IumrahTripPanel) -> some View {
        if panel == .status {
            VStack(spacing: IumrahFoundation.Space.section) {
                bookingProgress(session)
                IumrahCompactBookingIdentity(session: session)
                tripManagement(session)
            }
            .padding(.bottom, IumrahFoundation.Space.md)
        } else if panel == .package {
            BookingDetailView(bookingID: session.id, embedded: true)
                .id(session.id)
        } else if panel == .schedule {
            if session.journeyCandidate.status.phase == .travel {
                Button { destination = .tools(session.id) } label: {
                    managementRow(icon: "map", title: toolsTitle,
                                  subtitle: localized("События, рейсы и изменения", "Events, flights and changes",
                                                      "Voqealar, reyslar va o‘zgarishlar", "Воқеалар, рейслар ва ўзгаришлар"))
                }.buttonStyle(.plain).iumrahSurface()
            }
            BookingItineraryCalendarView(bookingID: session.id, startDate: session.booking.input.startDate,
                endDate: session.booking.input.endDate, booking: session.booking, presentation: .fullScreen)
                .id(session.id)
                .padding(.bottom, 28)
        }
    }

    private func activeBookingHub(_ session: StoredBookingSession, sessions: [StoredBookingSession], panel: IumrahTripPanel) -> some View {
        let others = sessions.filter {
            $0.id != session.id && $0.journeyCandidate.status.isActive
        }
        return LazyVStack(spacing: IumrahFoundation.Space.sm) {
            bookingPanelContent(session, panel: panel)
            if panel == .status {
                IumrahBookingNotificationChannels(session: session).padding(.vertical, IumrahFoundation.Space.sm)
            }
            if !others.isEmpty {
                otherTrips(others)
                    .padding(.bottom, 12)
            }

            if let deleteError {
                Text(deleteError)
                    .font(.footnote)
                    .foregroundStyle(Color(uiColor: .systemRed))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(uiColor: .systemRed).opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.top, 8)
            }
        }
        .padding(.horizontal, IumrahDesign.pagePadding)
        .padding(.bottom, IumrahFoundation.Space.section)
        .background(Color.iumrahPageBackground.ignoresSafeArea(edges: .bottom))
        .animation(reduceMotion ? nil : .snappy(duration: 0.34), value: session.effectiveStatus)
    }

    private func bookingControls(_ snapshot: Trips) -> some View {
        IumrahHeaderPills(hasActiveBooking: snapshot.selected != nil, language: settings.language,
                         selection: snapshot.panel, onPanel: { panel in
            guard snapshot.selected == nil || panel != snapshot.panel else { return }
            refreshError = nil
            selectedRoute = .selecting(panel, bookingID: snapshot.selected?.id, current: snapshot.panel)
        }, onShortcut: { destination = .shortcut($0) })
        .id(snapshot.selected != nil)
    }

    // MARK: - Booking progress

    @ViewBuilder
    private func bookingProgress(_ session: StoredBookingSession) -> some View {
        // Stage zero is creation. Only a recognised server phase can advance the chain.
        if let current = session.journeyCandidate.status.timelineIndex {
            let stages = progressStages
            VStack(alignment: .leading, spacing: 18) {
                sectionHeader(title: statusTitle, trailing: progressCounter(current: current, total: stages.count))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(stages.enumerated()), id: \.offset) { index, stage in
                        processStep(stage, index: index, current: current,
                                    isLast: index == stages.count - 1, session: session)
                    }
                }
            }
            .accessibilityIdentifier("iumrah.trips.status.timeline")
        }
    }

    private func processStep(
        _ stage: BookingProgressStage,
        index: Int,
        current: Int,
        isLast: Bool,
        session: StoredBookingSession
    ) -> some View {
        let completed = index < current
        let active = index == current
        let future = index > current
        let nodeColor = active
            ? IumrahBookingStatusVisual.color(for: session.effectiveStatus)
            : (completed ? Color(uiColor: .systemGreen) : Color(uiColor: .secondaryLabel).opacity(0.62))
        let lineColor = completed
            ? Color(uiColor: .systemGreen).opacity(0.36)
            : Color.primary.opacity(0.12)

        return HStack(alignment: .top, spacing: 17) {
            IumrahJourneyTimelineNode(state: completed ? .completed : (active ? .current : .upcoming),
                                      tint: nodeColor, currentDot: activeNodeForeground(for: session.effectiveStatus))
                .frame(width: 26, height: 25, alignment: .top)

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(stage.title)
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .font(.headline.weight(active ? .bold : .semibold))
                        .foregroundStyle(future ? Color(uiColor: .secondaryLabel) : Color.primary)
                        .fixedSize(horizontal: false, vertical: true)

                    if index <= current,
                       let rawTimestamp = lifecycleStageTimestamp(index: index, session: session),
                       let date = createdDateText(rawTimestamp) {
                        Text(date)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    if active {
                        Text(activeStageSubtitle(session, fallback: stage.activeSubtitle))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if active {
                    activeStageCard(session, stage: stage)
                        .padding(.top, 4)
                        .padding(.bottom, 18)
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, isLast ? 0 : 13)
        }
        .overlay(alignment: .topLeading) {
            if !isLast {
                Rectangle()
                    .fill(lineColor)
                    .frame(width: 1)
                    .padding(.top, 25)
                    .frame(width: 26)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func activeStageCard(_ session: StoredBookingSession, stage: BookingProgressStage) -> some View {
        let tint = IumrahBookingStatusVisual.color(for: session.effectiveStatus)

        if session.isCheckingAvailability {
            VStack(alignment: .leading, spacing: 12) {
                Label(localized("Проверяем ваше путешествие", "Checking your trip", "Safaringizni tekshiryapmiz", "Сафарингизни текширяпмиз"), systemImage: "hourglass")
                    .font(.headline)
                Text(activeCardBody(session, fallback: stage.cardBody)).font(.subheadline).foregroundStyle(.secondary)
                lifecycleTimerPanel(session, tint: tint)
                statusCardActions(session)
            }
            .padding(IumrahDesign.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .iumrahSurface()
        } else {
            confirmedStageCard(session, stage: stage, tint: tint)
        }
    }

    private func confirmedStageCard(_ session: StoredBookingSession, stage: BookingProgressStage, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(tint)
                        .frame(width: 34, height: 34)
                    Image(systemName: IumrahBookingStatusVisual.symbol(for: session.effectiveStatus))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(activeNodeForeground(for: session.effectiveStatus))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(activeCardTitle(session, fallback: stage.cardTitle))
                        .font(IumrahType.cardTitle)

                        .fixedSize(horizontal: false, vertical: true)
                    Text(activeCardBody(session, fallback: stage.cardBody))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            lifecycleTimerPanel(session, tint: tint)

            Divider()
                .overlay(Color.primary.opacity(0.05))

            VStack(spacing: 13) {
                progressFact(title: routeTitle, value: "\(session.booking.route.originCode) → \(session.booking.route.outboundDestination)")
                progressFact(title: dateTitle, value: "\(L10n.date(session.booking.input.startDate, settings.language)) – \(L10n.date(session.booking.input.endDate, settings.language))")
                if !session.booking.hotelNames.makkah.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    progressFact(title: hotelTitle, value: session.booking.hotelNames.makkah)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(priceTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    PackagePriceView(amount: Decimal(session.booking.perPilgrimUsd), currency: "USD", showsPerPerson: false)
                }

                Spacer(minLength: 12)

                Text(pilgrimCountText(session.booking.input.travelers.totalPeople))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            statusCardActions(session)
        }
        .padding(IumrahDesign.cardPadding)
        .iumrahSurface()
    }

    @ViewBuilder
    private func lifecycleTimerPanel(_ session: StoredBookingSession, tint: Color) -> some View {
        if let phase = lifecyclePhase(for: session), let deadline = phase.deadline {
            // The system updates the countdown label. The surrounding card only
            // changes at the deadline, including when returning from background.
            let now = Date()
            let changes = now < deadline ? [now, deadline] : [now]
            TimelineView(.explicit(changes)) { context in
                let expired = context.date >= deadline
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 8) {
                        Text(lifecycleTimerTitle(phase, expired: expired))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: phase.symbol)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(tint)
                            .accessibilityHidden(true)
                    }
                    if phase.isAvailability && expired {
                        Text(localized("Проверяем", "Checking", "Tekshirilmoqda", "Текширилмоқда"))
                            .font(.title2.bold())
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Group {
                            if expired {
                                Text(verbatim: "00:00:00")
                            } else {
                                Text(timerInterval: min(now, deadline)...deadline, countsDown: true)
                            }
                        }
                        .font(.title.bold())
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    }
                    Text(lifecycleTimerFootnote(phase, expired: expired))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    private func statusCardActions(_ session: StoredBookingSession) -> some View {
        Button { checkoutError = nil; destination = .checkout(session.id) } label: {
            Label(checkoutTitle, systemImage: "doc.text")
        }
        .buttonStyle(IumrahPrimaryButtonStyle())
        .padding(.top, 2)
    }

    private func lifecyclePhase(for session: StoredBookingSession) -> BookingLifecyclePhase? {
        switch session.effectiveStatus.uppercased() {
        case "NEW", "AVAILABILITY_CHECK":
            return .availability(session.availabilityEstimateDeadline)
        case "PAYMENT_PENDING":
            if session.paymentReceivedAt != nil {
                let deadline = lifecycleDeadline(
                    explicit: session.paymentConfirmationDeadlineAt,
                    start: session.paymentReceivedAt,
                    duration: 10 * 60
                )
                return .paymentConfirmation(deadline)
            }
            let deadline = lifecycleDeadline(
                explicit: session.priceLockExpiresAt,
                start: session.priceLockStartedAt ?? transitionDate("payment_pending", session: session) ?? session.booking.updatedAt,
                duration: 30 * 60
            )
            return .priceLock(deadline)
        case "PAID", "BOOKING_CONFIRMED":
            let deadline = lifecycleDeadline(
                explicit: session.documentsDeadlineAt,
                start: session.documentsStartedAt ?? transitionDate("booking_confirmed", session: session) ?? session.booking.updatedAt,
                duration: 24 * 60 * 60
            )
            return .documents(deadline)
        default:
            return nil
        }
    }

    private func lifecycleDeadline(explicit: String?, start: String?, duration: TimeInterval) -> Date? {
        if let explicit, let value = Self.isoDate(explicit) { return value }
        guard let start, let value = Self.isoDate(start) else { return nil }
        return value.addingTimeInterval(duration)
    }

    private func lifecycleTimerTitle(_ phase: BookingLifecyclePhase, expired: Bool) -> String {
        switch phase {
        case .availability:
            return expired
                ? localized("Проверка занимает дольше обычного", "The check is taking longer than usual", "Tekshiruv odatdagidan uzoqroq davom etmoqda", "Текширув одатдагидан узоқроқ давом этмоқда")
                : localized("Ориентировочное время проверки", "Estimated check time", "Taxminiy tekshiruv vaqti", "Тахминий текширув вақти")
        case .priceLock:
            return expired
                ? localized("Срок фиксации цены завершён", "Price hold has ended", "Narxni saqlash muddati tugadi", "Нархни сақлаш муддати тугади")
                : localized("Цена зафиксирована ещё", "Price held for", "Narx yana shuncha vaqtga saqlanadi", "Нарх яна шунча вақтга сақланади")
        case .paymentConfirmation:
            return expired
                ? localized("Подтверждение занимает дольше обычного", "Confirmation is taking longer than usual", "Tasdiqlash odatdagidan uzoqroq davom etmoqda", "Тасдиқлаш одатдагидан узоқроқ давом этмоқда")
                : localized("Подтверждаем оплату", "Confirming payment", "To‘lov tasdiqlanmoqda", "Тўлов тасдиқланмоқда")
        case .documents:
            return expired
                ? localized("Подготовка занимает дольше обычного", "Preparation is taking longer than usual", "Tayyorlash odatdagidan uzoqroq davom etmoqda", "Тайёрлаш одатдагидан узоқроқ давом этмоқда")
                : localized("Плановый срок подготовки", "Planned preparation time", "Rejalashtirilgan tayyorlash muddati", "Режалаштирилган тайёрлаш муддати")
        }
    }

    private func lifecycleTimerFootnote(_ phase: BookingLifecyclePhase, expired: Bool) -> String {
        switch phase {
        case .availability:
            return expired
                ? localized("Мы продолжаем проверку. Статус обновится автоматически, как только все компоненты будут подтверждены.", "We are continuing the check. The status will update automatically once all components are confirmed.", "Tekshiruv davom etmoqda. Barcha qismlar tasdiqlangach holat avtomatik yangilanadi.", "Текширув давом этмоқда. Барча қисмлар тасдиқлангач ҳолат автоматик янгиланади.")
                : localized("Обычно проверка занимает около 30 минут, иногда дольше. Можно закрыть приложение — статус обновится автоматически.", "The check usually takes about 30 minutes, sometimes longer. You can close the app — the status will update automatically.", "Tekshiruv odatda 30 daqiqa, ba’zan uzoqroq davom etadi. Ilovani yopishingiz mumkin — holat avtomatik yangilanadi.", "Текширув одатда 30 дақиқа, баъзан узоқроқ давом этади. Иловани ёпишингиз мумкин — ҳолат автоматик янгиланади.")
        case .priceLock:
            return expired
                ? localized("Перед подтверждением оплаты iumrah повторно проверит актуальную итоговую стоимость.", "Before confirming payment, iumrah will recheck the current total price.", "To‘lovni tasdiqlashdan oldin iumrah yakuniy narxning dolzarbligini qayta tekshiradi.", "Тўловни тасдиқлашдан олдин iumrah якуний нархнинг долзарблигини қайта текширади.")
                : localized("Авиабилеты и некоторые другие компоненты имеют динамическую стоимость и после окончания периода могут потребовать повторной проверки.", "Flights and some other components have dynamic pricing and may require a fresh check after this period.", "Aviachiptalar va ayrim boshqa qismlar dinamik narxga ega, muddat tugagach qayta tekshiruv talab qilinishi mumkin.", "Авиачипталар ва айрим бошқа қисмлар динамик нархга эга, муддат тугагач қайта текширув талаб қилиниши мумкин.")
        case .paymentConfirmation:
            return localized("Оплата получена. Обычно проверка и окончательная фиксация бронирования занимают до 10 минут.", "Payment received. Verification and final booking confirmation usually take up to 10 minutes.", "To‘lov qabul qilindi. Tekshiruv va bronni yakuniy tasdiqlash odatda 10 daqiqagacha davom etadi.", "Тўлов қабул қилинди. Текширув ва бронни якуний тасдиқлаш одатда 10 дақиқагача давом этади.")
        case .documents:
            return localized("Обычно доступные документы готовятся в течение 24 часов. Срок визы может зависеть от доступности официальных визовых систем Саудовской Аравии и внешних ограничений.", "Available travel documents are usually prepared within 24 hours. Visa timing can depend on the availability of Saudi Arabia’s official visa systems and external restrictions.", "Mavjud safar hujjatlari odatda 24 soat ichida tayyorlanadi. Viza muddati Saudiya Arabistonining rasmiy viza tizimlari mavjudligi va tashqi cheklovlarga bog‘liq bo‘lishi mumkin.", "Мавжуд сафар ҳужжатлари одатда 24 соат ичида тайёрланади. Виза муддати Саудия Арабистонининг расмий виза тизимлари мавжудлиги ва ташқи чекловларга боғлиқ бўлиши мумкин.")
        }
    }

    private func activeStageSubtitle(_ session: StoredBookingSession, fallback: String) -> String {
        switch lifecyclePhase(for: session) {
        case .paymentConfirmation:
            return localized("Оплата получена · подтверждаем бронирование", "Payment received · confirming booking", "To‘lov qabul qilindi · bron tasdiqlanmoqda", "Тўлов қабул қилинди · брон тасдиқланмоқда")
        case .documents:
            return localized("Бронирование подтверждено · готовим документы", "Booking confirmed · preparing documents", "Bron tasdiqlandi · hujjatlar tayyorlanmoqda", "Брон тасдиқланди · ҳужжатлар тайёрланмоқда")
        default:
            return fallback
        }
    }

    private func activeCardTitle(_ session: StoredBookingSession, fallback: String) -> String {
        switch lifecyclePhase(for: session) {
        case .priceLock: return localized("Цена зафиксирована", "Price held", "Narx saqlandi", "Нарх сақланди")
        case .paymentConfirmation: return localized("Оплата получена", "Payment received", "To‘lov qabul qilindi", "Тўлов қабул қилинди")
        case .documents: return localized("Подготавливаем документы", "Preparing documents", "Hujjatlar tayyorlanmoqda", "Ҳужжатлар тайёрланмоқда")
        default: return fallback
        }
    }

    private func activeCardBody(_ session: StoredBookingSession, fallback: String) -> String {
        switch lifecyclePhase(for: session) {
        case .availability:
            return localized("iumrah подтверждает перелёт, отель и выбранные услуги. Обычно это занимает около 30 минут, иногда дольше.", "iumrah is confirming your flight, hotel and selected services. This usually takes about 30 minutes, sometimes longer.", "iumrah parvoz, mehmonxona va tanlangan xizmatlarni tasdiqlamoqda. Odatda 30 daqiqa, ba’zan uzoqroq.", "iumrah парвоз, меҳмонхона ва танланган хизматларни тасдиқламоқда. Одатда 30 дақиқа, баъзан узоқроқ.")
        case .priceLock:
            return localized("Итоговая цена пакета зафиксирована на время оплаты.", "Your package total is held during the payment window.", "Paketning yakuniy narxi to‘lov oynasi davomida saqlanadi.", "Пакетнинг якуний нархи тўлов ойнаси давомида сақланади.")
        case .paymentConfirmation:
            return localized("Проверяем полученную оплату и окончательно фиксируем бронирование.", "We are verifying the payment and finalizing your booking.", "Qabul qilingan to‘lov tekshirilmoqda va bron yakuniy tasdiqlanmoqda.", "Қабул қилинган тўлов текширилмоқда ва брон якуний тасдиқланмоқда.")
        case .documents:
            return localized("Бронирование подтверждено. Теперь готовим доступные документы поездки.", "Your booking is confirmed. We are now preparing the available travel documents.", "Bron tasdiqlandi. Endi mavjud safar hujjatlari tayyorlanmoqda.", "Брон тасдиқланди. Энди мавжуд сафар ҳужжатлари тайёрланмоқда.")
        case nil:
            return fallback
        }
    }

    private func progressFact(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 74, alignment: .leading)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var progressStages: [BookingProgressStage] {
        [
            BookingProgressStage(
                title: createdTitle,
                activeSubtitle: createdSubtitle,
                cardTitle: createdTitle,
                cardBody: createdSubtitle
            ),
            BookingProgressStage(
                title: availabilityTitle,
                activeSubtitle: availabilitySubtitle,
                cardTitle: availabilityCardTitle,
                cardBody: availabilityCardBody
            ),
            BookingProgressStage(
                title: paymentStageTitle,
                activeSubtitle: paymentStageSubtitle,
                cardTitle: paymentCardTitle,
                cardBody: paymentCardBody
            ),
            BookingProgressStage(
                title: confirmedStageTitle,
                activeSubtitle: confirmedStageSubtitle,
                cardTitle: confirmedCardTitle,
                cardBody: confirmedCardBody
            ),
            BookingProgressStage(
                title: documentsStageTitle,
                activeSubtitle: documentsStageSubtitle,
                cardTitle: documentsCardTitle,
                cardBody: documentsCardBody
            ),
            BookingProgressStage(
                title: inTripStageTitle,
                activeSubtitle: inTripStageSubtitle,
                cardTitle: inTripCardTitle,
                cardBody: inTripCardBody
            ),
            BookingProgressStage(
                title: completedStageTitle,
                activeSubtitle: completedStageSubtitle,
                cardTitle: completedCardTitle,
                cardBody: completedCardBody
            )
        ]
    }

    private func progressCounter(current: Int, total: Int) -> String {
        localized("\(current + 1) из \(total)", "\(current + 1) of \(total)", "\(current + 1) / \(total)", "\(current + 1) / \(total)")
    }

    private func activeNodeForeground(for status: String) -> Color {
        switch IumrahBookingStatusVisual.role(for: status) {
        case .waiting, .warning, .rating:
            return Color.black.opacity(0.78)
        default:
            return .white
        }
    }

    // MARK: - Management

    private func tripManagement(_ session: StoredBookingSession) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(title: manageSectionTitle, trailing: nil)

            VStack(spacing: 0) {
                Button { chrome.openBooking(id: session.id, panel: .package) } label: {
                    managementRow(icon: "slider.horizontal.3", title: manageTitle, subtitle: manageSubtitle)
                }
                .buttonStyle(.plain)

                managementDivider

                Button { destination = .tools(session.id) } label: {
                    managementRow(icon: "map", title: toolsTitle, subtitle: localized(
                        "Программа, рейсы и услуги", "Itinerary, flights and services",
                        "Dastur, reyslar va xizmatlar", "Дастур, рейслар ва хизматлар"))
                }
                .buttonStyle(.plain)
                managementDivider

                if bookings.canUseCareChat(for: session.id) {
                    NavigationLink {
                        BookingChatView(bookingID: session.id)
                    } label: {
                        managementRow(icon: "person.badge.plus", title: addPilgrimTitle, subtitle: addPilgrimSubtitle)
                    }.buttonStyle(.plain)
                } else {
                    Button { chrome.navigate(to: .care) } label: {
                        managementRow(icon: "lock.fill", title: addPilgrimTitle, subtitle: localized("Свяжитесь с поддержкой", "Contact support", "Yordam bilan bog‘laning", "Ёрдам билан боғланинг"))
                    }.buttonStyle(.plain)
                }

                managementDivider

                Button {
                    showZiyarats = true
                } label: {
                    managementRow(icon: "map", title: ziyaratsBookingTitle, subtitle: ziyaratsBookingSubtitle)
                }
                .buttonStyle(.plain)

                managementDivider

                Button {
                    startNewTrip()
                } label: {
                    managementRow(icon: "plus", title: newUmrahTitle, subtitle: newUmrahSubtitle)
                }
                .buttonStyle(.plain)
            }
            .iumrahSurface()
            if session.isCheckingAvailability && session.paymentReceivedAt == nil {
                Button(role: .destructive) { pendingDeleteID = session.id } label: {
                    Label(localized("Удалить бронирование", "Delete booking", "Bronni o‘chirish", "Бронни ўчириш"), systemImage: "trash")
                }
                .buttonStyle(IumrahActionButtonStyle(appearance: .tertiary, foreground: .red))
                .overlay(Capsule().strokeBorder(Color.red.opacity(0.45)).allowsHitTesting(false))
            } else {
                NavigationLink { BookingRefundView(bookingID: session.id, bookingToken: session.accessToken) } label: {
                    Label(localized("Отмена и возврат", "Cancellation and refund", "Bekor qilish va qaytarish", "Бекор қилиш ва қайтариш"), systemImage: "arrow.uturn.backward.circle")
                }.buttonStyle(IumrahSecondaryButtonStyle())
            }
        }
    }

    private var managementDivider: some View {
        Divider().padding(.leading, IumrahDesign.cardPadding + 44)
    }

    private func managementRow(icon: String, title: String, subtitle: String) -> some View {
        IumrahTravelRow(title: title, subtitle: subtitle, symbol: icon)
            .padding(.horizontal, IumrahDesign.cardPadding)
    }

    // MARK: - Other trips

    private func otherTrips(_ sessions: [StoredBookingSession]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(title: otherTripsTitle, trailing: nil)

            VStack(spacing: 10) {
                ForEach(sessions) { session in
                    Button { chrome.openBooking(id: session.id) } label: {
                        IumrahStoredTripSummaryCard(session: session, language: settings.language)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if session.isCheckingAvailability && session.paymentReceivedAt == nil {
                            Button(role: .destructive) {
                                pendingDeleteID = session.id
                            } label: {
                                Label(L10n.text("booking_delete", settings.language), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    private var emptyBookingHome: some View {
        VStack(spacing: 16) {
            Image(systemName: "suitcase.rolling")
                .font(.system(size: 31, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.78))
                .frame(width: 76, height: 76)
                .background(Color.primary.opacity(0.055), in: Circle())
                .accessibilityHidden(true)

            Text(emptyBookingTitle)
                .font(IumrahType.sectionTitle)
                .multilineTextAlignment(.center)
                .foregroundStyle(.primary)

            Text(emptyBookingNote)
                .font(IumrahType.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                IumrahHaptics.soft()
                startNewTrip()
            } label: {
                Text(localized("Создать путешествие", "Create a trip", "Safar yaratish", "Сафар яратиш"))
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, IumrahDesign.pagePadding)
        .padding(.bottom, IumrahFoundation.Space.section)
    }

    // MARK: - Shared helpers

    private func sectionHeader(title: String, trailing: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(IumrahType.sectionTitle).accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func startNewTrip() {
        journey.resetAfterTripChange()
        chrome.startNewTrip()
    }

    @MainActor
    private func deleteBooking(_ id: String) async {
        do {
            try await bookings.deleteBooking(id: id)
            deleteError = nil
            IumrahHaptics.success()
        } catch {
            deleteError = deleteErrorMessage(error)
            IumrahHaptics.error()
        }
    }

    private func deleteErrorMessage(_ error: Error) -> String {
        switch error {
        case APIError.status(let code) where code == 401 || code == 403:
            return localized(
                "Сессия аккаунта устарела. Обновите Account и повторите удаление.",
                "Your account session expired. Refresh Account and try deleting again.",
                "Akkaunt sessiyasi eskirgan. Account bo‘limini yangilang va o‘chirishni qayta urinib ko‘ring.",
                "Аккаунт сессияси эскирган. Account бўлимини янгиланг ва ўчиришни қайта уриниб кўринг."
            )
        case APIError.server(let code, let message):
            let normalized = message.uppercased()
            if normalized.contains("USE_CANCELLATION") { return localized("Бронирование уже подтверждено или оплачено. Используйте отмену и возврат.", "This booking is confirmed or paid. Use cancellation and refund.", "Bron tasdiqlangan yoki to‘langan. Bekor qilish bo‘limidan foydalaning.", "Брон тасдиқланган ёки тўланган. Бекор қилиш бўлимидан фойдаланинг.") }
            if code == 401 || code == 403 || normalized.contains("UNAUTHORIZED") || normalized.contains("TOKEN_EXPIRED") {
                return localized(
                    "Сессия аккаунта устарела. Обновите Account и повторите удаление.",
                    "Your account session expired. Refresh Account and try deleting again.",
                    "Akkaunt sessiyasi eskirgan. Account bo‘limini yangilang va o‘chirishni qayta urinib ko‘ring.",
                    "Аккаунт сессияси эскирган. Account бўлимини янгиланг ва ўчиришни қайта уриниб кўринг."
                )
            }
            return L10n.error(error, settings.language)
        default:
            return L10n.error(error, settings.language)
        }
    }

    private func createdDateText(_ raw: String) -> String? {
        guard let date = Self.isoDate(raw) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: settings.language.localeIdentifier)
        formatter.dateFormat = "d MMM · HH:mm"
        return formatter.string(from: date)
    }

    private func transitionDate(_ status: String, session: StoredBookingSession) -> String? {
        session.orderedStatusHistory.last(where: { $0.newStatus.lowercased() == status.lowercased() })?.createdAt
    }

    private func lifecycleStageTimestamp(index: Int, session: StoredBookingSession) -> String? {
        switch index {
        case 0:
            return session.booking.createdAt
        case 1:
            return session.availabilityStartedAt
                ?? session.latestStatusTimestamp(matching: ["availability_check", "new"])
                ?? session.booking.createdAt
        case 2:
            return session.priceLockStartedAt
                ?? session.latestStatusTimestamp(matching: ["payment_pending"])
        case 3:
            return session.documentsStartedAt
                ?? session.latestStatusTimestamp(matching: ["booking_confirmed", "paid"])
                ?? session.paymentReceivedAt
        case 4:
            return session.latestStatusTimestamp(matching: ["ready_to_travel", "documents_ready"])
                ?? transitionDate("ready_to_travel", session: session)
        case 5:
            return session.latestStatusTimestamp(matching: ["in_trip"])
                ?? transitionDate("in_trip", session: session)
        case 6:
            return session.latestStatusTimestamp(matching: ["completed"])
                ?? transitionDate("completed", session: session)
        default:
            return nil
        }
    }

    private func pilgrimCountText(_ count: Int) -> String {
        switch settings.language {
        case .russian:
            let mod10 = count % 10
            let mod100 = count % 100
            if mod10 == 1 && mod100 != 11 { return "\(count) паломник" }
            if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "\(count) паломника" }
            return "\(count) паломников"
        case .english, .turkish, .indonesian, .malay, .arabic:
            return count == 1 ? "1 pilgrim" : "\(count) pilgrims"
        case .uzbek:
            return "\(count) ziyoratchi"
        case .uzbekCyrillic:
            return "\(count) зиёратчи"
        }
    }

    private static func isoDate(_ raw: String) -> Date? {
        if let date = isoFormatterFractional.date(from: raw) { return date }
        return isoFormatter.date(from: raw)
    }

    private static let isoFormatterFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    // MARK: - Copy

    private var routeTitle: String { localized("Маршрут", "Route", "Yo‘nalish", "Йўналиш") }
    private var dateTitle: String { localized("Даты", "Dates", "Sanalar", "Саналар") }
    private var hotelTitle: String { localized("Отель", "Hotel", "Mehmonxona", "Меҳмонхона") }
    private var priceTitle: String { localized("На паломника", "Per pilgrim", "Bir ziyoratchiga", "Бир зиёратчига") }
    private var checkoutTitle: String {
        IumrahNavigationCopy.text(settings.language, "Документы и оплата", "Documents and payment", "Hujjatlar va to‘lov",
                                  "Ҳужжатлар ва тўлов", "المستندات والدفع", "Belgeler ve ödeme", "Dokumen dan pembayaran", "Dokumen dan bayaran")
    }
    private var toolsTitle: String {
        IumrahNavigationCopy.text(settings.language, "Моя поездка", "My trip", "Safarim", "Сафарим",
                                  "رحلتي", "Seyahatim", "Perjalanan saya", "Perjalanan saya")
    }
    private var statusTitle: String { localized("Статус бронирования", "Booking status", "Bron holati", "Брон ҳолати") }

    private var createdTitle: String { localized("Пакет создан", "Package created", "Paket yaratildi", "Пакет яратилди") }
    private var createdSubtitle: String { localized("Поездка добавлена в iumrah", "Trip added to iumrah", "Safar iumrah'ga qo‘shildi", "Сафар iumrah'га қўшилди") }

    private var availabilityTitle: String { localized("Проверка наличия", "Availability check", "Mavjudlik tekshiruvi", "Мавжудлик текшируви") }
    private var availabilitySubtitle: String { localized("Подтверждаем перелёт, отель и услуги", "Confirming flight, hotel and services", "Parvoz, mehmonxona va xizmatlar tasdiqlanmoqda", "Парвоз, меҳмонхона ва хизматлар тасдиқланмоқда") }
    private var availabilityCardTitle: String { localized("Проверяем ваш пакет", "Checking your package", "Paketingiz tekshirilmoqda", "Пакетингиз текширилмоқда") }
    private var availabilityCardBody: String { localized("iumrah подтверждает выбранные позиции. Пока от вас ничего не требуется.", "iumrah is confirming the selected items. No action is required from you yet.", "iumrah tanlangan xizmatlarni tasdiqlamoqda. Hozircha sizdan hech narsa talab qilinmaydi.", "iumrah танланган хизматларни тасдиқламоқда. Ҳозирча сиздан ҳеч нарса талаб қилинмайди.") }

    private var paymentStageTitle: String { localized("Оплата и паспорта", "Payment and passports", "To‘lov va pasportlar", "Тўлов ва паспортлар") }
    private var paymentStageSubtitle: String { localized("Наличие подтверждено · требуется действие", "Availability confirmed · action required", "Mavjudlik tasdiqlandi · amal kerak", "Мавжудлик тасдиқланди · амал керак") }
    private var paymentCardTitle: String { localized("Наличие подтверждено", "Availability confirmed", "Mavjudlik tasdiqlandi", "Мавжудлик тасдиқланди") }
    private var paymentCardBody: String { localized("Прикрепите паспорта и перейдите к оплате, чтобы закрепить бронирование.", "Attach passports and continue to payment to secure the booking.", "Bronni mustahkamlash uchun pasportlarni biriktiring va to‘lovga o‘ting.", "Бронни мустаҳкамлаш учун паспортларни бириктиринг ва тўловга ўтинг.") }

    private var confirmedStageTitle: String { localized("Бронирование подтверждено", "Booking confirmed", "Bron tasdiqlandi", "Брон тасдиқланди") }
    private var confirmedStageSubtitle: String { localized("Позиции закреплены за вами", "Your trip components are secured", "Safar xizmatlari siz uchun band qilindi", "Сафар хизматлари сиз учун банд қилинди") }
    private var confirmedCardTitle: String { confirmedStageTitle }
    private var confirmedCardBody: String { localized("Перелёт, проживание и выбранные услуги закреплены. Все детали доступны внутри бронирования.", "Flight, stay and selected services are secured. Full details are available inside the booking.", "Parvoz, yashash va tanlangan xizmatlar band qilindi. Barcha tafsilotlar bron ichida mavjud.", "Парвоз, яшаш ва танланган хизматлар банд қилинди. Барча тафсилотлар брон ичида мавжуд.") }

    private var documentsStageTitle: String { localized("Документы готовы", "Documents ready", "Hujjatlar tayyor", "Ҳужжатлар тайёр") }
    private var documentsStageSubtitle: String { localized("Всё готово к поездке", "Everything is ready for travel", "Safar uchun hammasi tayyor", "Сафар учун ҳаммаси тайёр") }
    private var documentsCardTitle: String { localized("Готово к поездке", "Ready to travel", "Safarga tayyor", "Сафарга тайёр") }
    private var documentsCardBody: String { localized("Проверьте билеты, бронирования и документы перед выездом.", "Review tickets, reservations and travel documents before departure.", "Jo‘nashdan oldin chiptalar, bronlar va hujjatlarni tekshiring.", "Жўнашдан олдин чипталар, бронлар ва ҳужжатларни текширинг.") }

    private var inTripStageTitle: String { localized("Паломник в поездке", "Pilgrim in trip", "Ziyoratchi safarda", "Зиёратчи сафарда") }
    private var inTripStageSubtitle: String { localized("iumrah сопровождает вашу поездку", "iumrah is accompanying your trip", "iumrah safaringizga hamroh", "iumrah сафарингизга ҳамроҳ") }
    private var inTripCardTitle: String { localized("Ваша Umrah идёт", "Your Umrah is underway", "Umrangiz davom etmoqda", "Умрангиз давом этмоқда") }
    private var inTripCardBody: String { localized("Маршрут, отель, расписание и помощь iumrah остаются под рукой на протяжении поездки.", "Your route, hotel, schedule and iumrah support stay close throughout the trip.", "Yo‘nalish, mehmonxona, jadval va iumrah yordami safar davomida doimo yoningizda.", "Йўналиш, меҳмонхона, жадвал ва iumrah ёрдами сафар давомида доимо ёнингизда.") }

    private var completedStageTitle: String { localized("Поездка завершена", "Trip completed", "Safar yakunlandi", "Сафар якунланди") }
    private var completedStageSubtitle: String { localized("История поездки сохранена", "Your trip history is saved", "Safar tarixi saqlandi", "Сафар тарихи сақланди") }
    private var completedCardTitle: String { completedStageTitle }
    private var completedCardBody: String { localized("Бронирование и история поездки останутся доступны в iumrah.", "The booking and trip history remain available in iumrah.", "Bron va safar tarixi iumrah'da saqlanadi.", "Брон ва сафар тарихи iumrah'да сақланади.") }

    private var manageSectionTitle: String { localized("Управление поездкой", "Trip management", "Safarni boshqarish", "Сафарни бошқариш") }
    private var emptyBookingTitle: String { localized("Пока нет активных бронирований", "No active bookings yet", "Hozircha faol bronlar yo‘q", "Ҳозирча фаол бронлар йўқ") }
    private var emptyBookingNote: String { localized("Здесь будут ваши путешествия, статусы и документы.", "Your trips, updates and documents will appear here.", "Safarlaringiz, holatlar va hujjatlar shu yerda ko‘rinadi.", "Сафарларингиз, ҳолатлар ва ҳужжатлар шу ерда кўринади.") }
    private var newUmrahTitle: String { localized("Новая Umrah", "New Umrah", "Yangi Umra", "Янги Умра") }
    private var newUmrahSubtitle: String { localized("Собрать новый пакет", "Build a new package", "Yangi paket tuzish", "Янги пакет тузиш") }
    private var addPilgrimTitle: String { localized("Добавить паломника", "Add pilgrim", "Ziyoratchi qo‘shish", "Зиёратчи қўшиш") }
    private var addPilgrimSubtitle: String { localized("Запрос через iumrah Care", "Request via iumrah Care", "iumrah Care orqali so‘rov", "iumrah Care орқали сўров") }
    private var manageTitle: String { localized("Управлять бронированием", "Manage booking", "Bronni boshqarish", "Бронни бошқариш") }
    private var manageSubtitle: String { localized("Отели, данные, услуги и документы", "Hotels, details, services and documents", "Mehmonxona, ma’lumotlar, xizmatlar va hujjatlar", "Меҳмонхона, маълумотлар, хизматлар ва ҳужжатлар") }
    private var otherTripsTitle: String { localized("Другие поездки", "Other trips", "Boshqa safarlar", "Бошқа сафарлар") }
    private var ziyaratsBookingTitle: String { localized("Зияраты", "Ziyarat", "Ziyorat", "Зиёрат") }
    private var ziyaratsBookingSubtitle: String { localized("Маршрут и места посещения", "Route and places to visit", "Yo‘nalish va tashrif joylari", "Йўналиш ва ташриф жойлари") }

    private func localized(_ ru: String, _ en: String, _ uz: String, _ uzCy: String) -> String {
        switch settings.language {
        case .russian: return ru
        case .english, .turkish, .indonesian, .malay, .arabic: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return uzCy
        }
    }
}

private enum BookingLifecyclePhase {
    case availability(Date?)
    case priceLock(Date?)
    case paymentConfirmation(Date?)
    case documents(Date?)

    var isAvailability: Bool {
        if case .availability = self { return true }
        return false
    }

    var deadline: Date? {
        switch self {
        case .availability(let value), .priceLock(let value), .paymentConfirmation(let value), .documents(let value):
            return value
        }
    }

    var symbol: String {
        switch self {
        case .availability: return "clock.badge.checkmark"
        case .priceLock: return "lock.clock"
        case .paymentConfirmation: return "creditcard.and.123"
        case .documents: return "doc.badge.clock"
        }
    }
}

private struct BookingProgressStage {
    let title: String
    let activeSubtitle: String
    let cardTitle: String
    let cardBody: String
}

/// Keep one native pull-to-refresh control. An embedded service advertises
/// its own action while mounted, so pulling the board never reloads trips.
private struct IumrahTripServiceRefresh: Equatable {
    let id: UUID
    let panel: IumrahTripPanel
    let action: @MainActor () async -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.panel == rhs.panel
    }
}

private enum IumrahTripRefreshKey: PreferenceKey {
    static var defaultValue: IumrahTripServiceRefresh? { nil }
    static func reduce(value: inout IumrahTripServiceRefresh?, nextValue: () -> IumrahTripServiceRefresh?) {
        if let next = nextValue() { value = next }
    }
}

extension View {
    func tripServiceRefresh(_ panel: IumrahTripPanel, id: UUID, enabled: Bool,
                            action: @escaping @MainActor () async -> Void) -> some View {
        preference(key: IumrahTripRefreshKey.self,
                   value: enabled ? IumrahTripServiceRefresh(id: id, panel: panel, action: action) : nil)
    }
}
