import SwiftUI
import Foundation

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var modes: FamilyModeState
    @StateObject private var observerChrome: AppChromeStore
    @ObservedObject private var familyAlerts = FamilyHomeAlerts.shared
    @StateObject private var familyAccess = FamilyAccessStore()
    @StateObject private var together = TogetherStore()
    @State private var togetherDay = TogetherCalendar.day(.now)
    @State private var restoreTogether = false
    @State private var switchingTo: FamilyMode?
    @State private var initialLogin = false
    @State private var checkingTrips = false
    private var sharedChrome: AppChromeStore { modes.visible == .observer ? observerChrome : chrome }
    @State private var didRestoreSelection = false
    @State private var askedForPilgrimNotifications = false
    @State private var suspendedSmart = false
    private var hasCompletedOnboarding: Bool { modes.hasWorkspace }
    private let launchRevision: UUID?
    @StateObject private var settings = AppSettingsStore()
    @ObservedObject var chrome: AppChromeStore
    let launchLink: URL?
    @StateObject private var journey = JourneyStore()
    @StateObject private var manualJourney = IumrahManualJourneyStore()
    @StateObject private var bookings = BookingStore()
    @StateObject private var account = IumrahAccountStore()
    @StateObject private var hotelStorefront = HotelStorefrontStore()
    @ObservedObject private var push = PushNotificationManager.shared
    @ObservedObject private var clientNotifications = ClientNotificationCenter.shared
    @ObservedObject private var quickActions = IumrahQuickActionCenter.shared
    @State private var hasBootstrappedAfterOnboarding = false
    @State private var journeyBootstrapFinished = false
    @State private var needsForegroundReconciliation = false
    @State private var lastRegistration: NotificationRegistration?
    @State private var pendingLinks = Set<String>()

    private struct NotificationRegistration: Equatable {
        let scope: Int
        let device: String?
        let locale: String
        let credentials: Set<BookingStore.SubscriptionCredential>
    }

    private struct AccountScope: Equatable {
        let token: String?
        let owner: String?
    }
    private var accountScope: AccountScope {
        AccountScope(token: account.bearerToken, owner: account.iumrahID)
    }
    @State private var isSupportQuickActionDialogPresented = false
    @State private var lastHandledLaunchLink: URL?
    @State private var handledPushRevision = 0
    @State private var pendingExternalBookingID: String?
    @State private var pendingExternalFlight = false
    @State private var familyFromPush = false
    @State private var legacyDestination: IumrahLegacyPageRoute?
    @State private var legacyReturnTab: AppTab = .home
    @State private var lastActualTab: AppTab = .home

    private var adaptiveSnapshot: IumrahJourneySnapshot? { bookings.journeySnapshot(accountToken: account.bearerToken) }
    private var actualPhase: IumrahJourneyPhase? { adaptiveSnapshot?.actualPhase }
    // Keep the slot available for a paid guest. Issuing a QR still requires
    // the server to verify that the sender owns this specific booking.
    private var togetherBooking: String? {
        guard adaptiveSnapshot?.presentation.isPreview != true else { return nil }
        let today = togetherDay
        let candidates = bookings.journeySessions(accountToken: account.bearerToken).filter { trip in
            guard IumrahFamilyPolicy.active(trip.booking.status.uppercased()),
                  IumrahFamilyPolicy.active(trip.effectiveStatus.uppercased()),
                  String(trip.booking.input.endDate.prefix(10)) >= today else { return false }
            if let owner = account.iumrahID {
                return FamilySenderPolicy.eligible(bookingID: trip.id, status: trip.effectiveStatus,
                    owner: trip.displayPilgrimID, accountOwner: owner,
                    verifiedByAccount: bookings.hasVerifiedAccountTrip(trip.id))
            }
            return account.bearerToken == nil
        }
        let selected = adaptiveSnapshot?.actualBookingID
        return candidates.first { $0.id == selected }?.id ?? candidates.first?.id
    }
    private var visibleTabs: [AppTab] {
        IumrahAdaptivePages.pilgrimTabs(IumrahAdaptivePages.tabs(actualPhase),
            paid: together.matches(account) && together.bookingID != nil,
            joined: together.matches(account) && together.hasMembership)
    }

    private func visibleTab(_ tab: AppTab) -> AppTab {
        if visibleTabs.contains(tab) { return tab }
        if tab == .together { return .home }
        if tab == .hotels { return visibleTabs.contains(lastActualTab) ? lastActualTab : .home }
        return IumrahAdaptivePages.normalized(tab, phase: actualPhase)
    }

    private func enterTogether() {
        guard together.matches(account), together.hasMembership else { return }
        suspendedSmart = false
        checkingTrips = false
        initialLogin = false
        switchingTo = nil
        familyFromPush = false
        legacyReturnTab = .together
        legacyDestination = nil
        chrome.closeSidebar()
        observerChrome.closeSidebar()
        chrome.closeNotifications()
        chrome.isESIMPresented = false
        chrome.isPrayerNotificationDestinationPresented = false
        chrome.requestedTab = nil
        chrome.requestedChatBookingID = nil
        modes.enter(.pilgrim)
        chrome.currentTab = .together
        lastActualTab = .together
        modes.remember("together", in: .pilgrim)
    }

    private var togetherHost: some View {
        journeyHost
            .modifier(TogetherLifecycle(mode: modes.visible, bookingID: togetherBooking,
                preview: adaptiveSnapshot?.presentation.isPreview == true,
                day: $togetherDay, onJoin: enterTogether, onObserver: openFamilyInvitation))
            .environmentObject(together)
            .onChange(of: visibleTabs) { _, tabs in
                guard legacyDestination == nil, chrome.requestedTab == nil else { return }
                if restoreTogether && tabs.contains(.together) && chrome.currentTab == .home {
                    restoreTogether = false
                    chrome.currentTab = .together
                } else if !tabs.contains(chrome.currentTab) {
                    chrome.currentTab = .home
                }
            }
    }

    init(chrome: AppChromeStore, launchLink: URL? = nil) {
        self.init(chrome: chrome, url: launchLink, revision: nil)
    }

    private init(chrome: AppChromeStore, url: URL?, revision: UUID?) {
        self.chrome = chrome
        launchLink = url
        launchRevision = revision
        let invitation = url.flatMap(FamilyInvitation.from)
        let initial = FamilyModeState(incoming: invitation)
        _modes = State(initialValue: initial)
        _observerChrome = StateObject(wrappedValue: AppChromeStore(
            initialTab: AppTab(rawValue: initial.tab(.observer)) ?? .home,
            pilgrimRoutes: chrome
        ))
        _lastHandledLaunchLink = State(initialValue: invitation == nil ? nil : url)
    }

    // The current app shell hands off IumrahLaunchLink?, not URL?. Keep the
    // legacy URL initializer for other callers and normalize the envelope here.
    init<LaunchLink>(chrome: AppChromeStore, launchLink: LaunchLink?) {
        self.init(chrome: chrome, url: RootLaunchURLAdapter.resolve(launchLink),
                  revision: (launchLink as? IumrahLaunchLink)?.id)
    }

    var body: some View {
        togetherHost
            .modifier(FamilySharingLifecycle(mode: modes.visible, preview: adaptiveSnapshot?.presentation.isPreview == true))
            .preferredColorScheme(settings.appearance.colorScheme)
            .environment(\.familySwitch, requestMode)
            .environment(\.layoutDirection, settings.language.isRightToLeft ? .rightToLeft : .leftToRight)
            .environmentObject(settings)
            .environmentObject(chrome)
            .environmentObject(journey)
            .environmentObject(manualJourney)
            .environmentObject(bookings)
            .environmentObject(account)
            .environmentObject(hotelStorefront)
            .environmentObject(familyAccess)
            #if IUMRAH_AI_PILOT
            .onChange(of: modes.visible == .pilgrim ? accountScope : nil, initial: true) { previous, active in
                if previous != active { IumrahAIStore.suspendSession() }
                IumrahAIPilotRouting.shared.select(active.map {
                    IumrahAIStorage(account: $0.owner, session: $0.token)
                })
                bookings.bindAITrips(active.map { IumrahAIStorage(account: $0.owner, session: $0.token) })
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("iumrah.pilot.access.ended"))) { message in
                bookings.clearAITrips(scope: message.object as? String)
            }
            #endif
            .task(id: accountScope) {
                let scope = accountScope
                if familyAccess.verifiedAt != nil && !familyAccess.matchesAccount(token: scope.token, owner: scope.owner) {
                    familyAlerts.cancel()
                }
                await familyAccess.setAccount(token: scope.token, owner: scope.owner)
                guard !Task.isCancelled, scope == accountScope else { return }
                if scope.token != nil && familyAccess.verifiedAt != nil {
                    await together.accountReady()
                }
            }
            .task {
                await IumrahIntelligence.shared.start(initialScreen: telemetryScreen)
            }
            .task {
                await IumrahNotificationSound.refreshPendingCalendarSounds()
            }
            .task { @MainActor in
                bookings.setAccountToken(account.bearerToken, owner: account.iumrahID)
                clientNotifications.bindScope(accountToken: account.bearerToken, sessions: bookings.journeySessions(accountToken: account.bearerToken))
                quickActions.refreshShortcutItems(language: settings.language, activeBooking: currentJourneyForShortcut)
                handlePendingLaunchLink()
            }
            .onChange(of: launchRevision) { _, _ in
                // The same URL can be opened twice. The launch host emits a new
                // receipt each time and is the sole scene-level URL receiver.
                lastHandledLaunchLink = nil
                handlePendingLaunchLink()
            }
            .onChange(of: launchLink) { _, _ in
                if launchRevision == nil { lastHandledLaunchLink = nil; handlePendingLaunchLink() }
            }
            .onChange(of: chrome.currentTab) { _, next in
                #if IUMRAH_AI_PILOT
                if next != .care, chrome.pendingAIConfiguratorDraft != nil { chrome.pendingAIConfiguratorDraft = nil }
                #endif
                if legacyDestination == nil && chrome.requestedTab == nil && visibleTabs.contains(next) { lastActualTab = next }
                restoreTogether = false
                if visibleTabs.contains(next) { modes.remember(next.rawValue, in: .pilgrim) }
                guard modes.visible == .pilgrim else { return }
                let screen = telemetryName(for: next)
                Task { await IumrahIntelligence.shared.screenChanged(to: screen) }
            }
            .onChange(of: chrome.requestedTab) { _, newValue in
                guard let newValue else { return }
                // A real booking handoff from shared pages always targets Trips.
                if modes.visible == .observer {
                    suspendedSmart = false
                    switchingTo = nil
                    modes.enter(.pilgrim)
                }
                bookings.returnToActualJourney()
                handleAdaptiveRequest(newValue)
                chrome.requestedTab = nil
                chrome.requestedContextBookingID = nil
            }
            .task {
                // Keep the first rendered app frame cheap and deterministic. Heavy
                // catalogue/network work is owned by the destination that needs it
                // (Home/Hotels) instead of starting underneath the splash.
                guard hasCompletedOnboarding else { return }
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }

                await bootstrapAfterOnboardingIfNeeded()
            }
            .onChange(of: push.deviceToken) { _, _ in
                guard journeyBootstrapFinished else { return }
                Task { await synchronizeNotifications() }
            }
            .onChange(of: bookings.sessions) { _, _ in
                bookingSessionsChanged()
            }
            .onChange(of: bookings.accountTripsRestoreState) { _, state in
                guard state == .loaded || state == .failed, journeyBootstrapFinished else { return }
                if notificationRegistration == lastRegistration { scheduleJourneyNotifications() }
                else { Task { await synchronizeNotifications() } }
            }
            .onChange(of: account.account) { oldAccount, newAccount in
                #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
                if oldAccount?.iumrahID != newAccount?.iumrahID { Task { await IumrahFlightActivityManager.shared.stopAll() } }
                #endif
                settings.syncAccountAutofill(from: oldAccount, to: newAccount)
                syncWidgets()
            }
            .onChange(of: settings.language.rawValue) { _, _ in
                syncWidgets()
                updateLocalNotifications()
                quickActions.refreshShortcutItems(language: settings.language, activeBooking: currentJourneyForShortcut)
                guard journeyBootstrapFinished else { return }
                Task { await synchronizeNotifications() }
            }
            .onChange(of: hasCompletedOnboarding) { _, completed in
                guard completed else { return }
                handlePendingLaunchLink()
                Task {
                    await IumrahIntelligence.shared.record("onboarding_completed", screen: "onboarding")
                    await IumrahIntelligence.shared.screenChanged(to: telemetryScreen)
                }
                Task { await bootstrapAfterOnboardingIfNeeded() }
            }
            .onChange(of: push.eventRevision) { _, _ in
                guard hasCompletedOnboarding else { return }
                Task {
                    if let event = push.lastEvent, event.type.hasPrefix("chat_") {
                        // An open conversation already owns this event and its sound.
                        if let key = bookings.careChatKey(for: event), push.activeChatBookingID != key {
                            _ = try? await bookings.loadChat(for: key)
                        }
                    } else {
                        await bookings.refreshAll()
                        await clientNotifications.refresh(accountToken: account.bearerToken)
                        if push.lastEvent?.notificationID?.hasPrefix("journey-flight:") == true, !bookings.journeySnapshot.presentation.isPreview {
                            await IumrahJourneyNotificationSync.shared.synchronize(sessions: bookings.journeySessions(accountToken: account.bearerToken), token: push.deviceToken, force: true)
                        }
                    }
                }
            }
            .sheet(isPresented: $familyFromPush) {
                NavigationStack { IumrahFamilyCircleView().toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Закрыть") { familyFromPush = false } } } }
                    .environmentObject(account).environmentObject(bookings)
                    .environmentObject(settings).environmentObject(chrome)
                    .environmentObject(familyAccess)
            }
            .onChange(of: account.bearerToken) { _, _ in familyFromPush = false }
            .onChange(of: adaptiveSnapshot?.presentation.isPreview) { _, preview in if preview == true {
                    IumrahFamilyLocationSession.shared.stop(); familyFromPush = false
                    #if IUMRAH_LOCATION_PUSH_ENABLED && os(iOS) && !targetEnvironment(macCatalyst)
                    IumrahFamilyLocationPushEnrollment.shared.stop()
                    #endif
                } }
            .onChange(of: push.openRevision) { _, _ in
                guard hasCompletedOnboarding else { return }
                handleOpenedPushIfNeeded()
            }
            .onChange(of: quickActions.pendingRequest) { _, request in
                guard let request else { return }
                handleQuickAction(request.action)
                quickActions.consume()
            }
            .confirmationDialog(
                quickActionSupportTitle,
                isPresented: $isSupportQuickActionDialogPresented,
                titleVisibility: .visible
            ) {
                Button(quickActionCallButtonTitle) {
                    callQuickActionSupport()
                }
                Button(L10n.text("cancel", settings.language), role: .cancel) {}
            } message: {
                Text(quickActionSupportMessage)
            }
            .onChange(of: scenePhase) { _, phase in
                #if IUMRAH_AI_PILOT
                if phase == .background {
                    IumrahAIStore.backgroundSession()
                    bookings.pauseAITrips05()
                }
                if phase == .active { IumrahAIStore.checkSessionExpiry() }
                #endif
                if phase == .background {
                    bookings.returnToActualJourney()
                    needsForegroundReconciliation = journeyBootstrapFinished
                    lastRegistration = nil
                }
                let screen = telemetryScreen
                Task {
                    switch phase {
                    case .background: await IumrahIntelligence.shared.enterBackground()
                    case .active: await IumrahIntelligence.shared.resume(initialScreen: screen)
                    default: break
                    }
                }
                guard phase == .active, hasCompletedOnboarding else { return }
                #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
                if journeyBootstrapFinished { Task { await IumrahFlightActivityManager.shared.reconcile(bookings.journeySessions(accountToken: account.bearerToken)) } }
                #endif
                quickActions.refreshShortcutItems(language: settings.language, activeBooking: currentJourneyForShortcut)
                syncWidgets()
            }
    }

    private var travelPrayerCity: IumrahTravelCity? {
        guard actualPhase == .travel, let id = adaptiveSnapshot?.operationalBookingID else { return nil }
        return bookings.currentTravelContext(id: id)?.city
    }
    private var travelPrayerTaskID: String {
        [String(adaptiveSnapshot?.presentation.isPreview == true), actualPhase?.rawValue ?? "none", adaptiveSnapshot?.actualBookingID ?? "", account.iumrahID ?? "", travelPrayerCity?.rawValue ?? "unknown", String(scenePhase == .active)].joined(separator: "|")
    }
    @MainActor private func synchronizeTravelPrayer() async {
        guard scenePhase == .active, !Task.isCancelled, adaptiveSnapshot?.presentation.isPreview != true else { return }
        let active = actualPhase == .travel
        await IumrahPrayerNotifications.setTravelContext(active: active, city: travelPrayerCity, refresh: active)
        guard active else { return }
        // Renew the short local window only while the app remains in the foreground.
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(3600)) } catch { break }
            guard !Task.isCancelled, scenePhase == .active, actualPhase == .travel, adaptiveSnapshot?.presentation.isPreview != true else { break }
            await IumrahPrayerNotifications.setTravelContext(active: true, city: travelPrayerCity, refresh: true)
        }
    }

    /// State synchronization belongs to the root, not one particular tab.
    private var journeyHost: some View {
        IumrahAdaptiveLayoutHost { rootContent }
            .task(id: travelPrayerTaskID) { await synchronizeTravelPrayer() }
            .onChange(of: account.bearerToken) { _, _ in
                #if IUMRAH_AI_PILOT
                chrome.resetConfiguratorHandoff()
                #endif
                chrome.requestedContextBookingID = nil
                legacyDestination = nil; legacyReturnTab = .home; lastActualTab = .home; chrome.currentTab = .home
            }
            .fullScreenCover(item: $legacyDestination, onDismiss: {
                chrome.currentTab = visibleTab(legacyReturnTab)
                lastActualTab = chrome.currentTab
                // Trips and Care consume their own pending deep links.
            }) { route in
                IumrahAdaptiveLayoutHost {
                    if route.tab == .flights || route.tab == .documents {
                        NavigationStack {
                            contextualTripScreen(route)
                                .toolbar {
                                    ToolbarItem(placement: .topBarTrailing) {
                                        Button { legacyDestination = nil } label: { Image(systemName: "xmark") }
                                            .accessibilityLabel(IumrahNavigationCopy.close(settings.language))
                                    }
                                }
                                .navigationBarTitleDisplayMode(.inline)
                                .toolbarBackground(Color.iumrahPageBackground, for: .navigationBar)
                                .toolbarBackground(.visible, for: .navigationBar)
                        }
                    } else if IumrahNativeTab(route.tab) != nil {
                        selectedTabScreen(for: route.tab)
                            .environment(\.iumrahCloseTabCover, { legacyDestination = nil })
                    } else {
                        VStack(spacing: 0) {
                            HStack {
                                IumrahHeaderButton(systemName: "xmark",
                                    accessibilityLabel: IumrahNavigationCopy.close(settings.language)) { legacyDestination = nil }
                                Spacer()
                            }
                            .padding(.horizontal, IumrahDesign.pagePadding).padding(.vertical, 6)
                            .background(Color.iumrahPageBackground.ignoresSafeArea(edges: .top))
                            selectedTabScreen(for: route.tab)
                        }
                    }
                }
                .environmentObject(settings).environmentObject(chrome).environmentObject(bookings)
                .environmentObject(account).environmentObject(journey).environmentObject(manualJourney)
                .environmentObject(hotelStorefront).environmentObject(familyAccess)
                .environment(\.iumrahNavigationChromeStyle, .sidebar)
                .environment(\.iumrahRootNavigationSuppressed, false)
                .background(Color.iumrahPageBackground.ignoresSafeArea())
                .onChange(of: account.bearerToken) { _, _ in legacyDestination = nil }
            }
            .onChange(of: accountScope) { _, scope in
                accountScopeChanged(scope)
            }
            .onChange(of: bookings.journeySnapshot.actualBookingID) { _, _ in
                quickActions.refreshShortcutItems(language: settings.language, activeBooking: currentJourneyForShortcut)
                syncWidgets()
            }
            .task(id: journeyBootstrapFinished && scenePhase == .active) {
                guard journeyBootstrapFinished, scenePhase == .active else { return }
                await maintainActiveJourneys()
            }
    }

    @MainActor
    private func handleQuickAction(_ action: IumrahQuickActionCenter.Action) {
        switch action {
        case .newTrip:
            chrome.startNewTrip()
        case .bookings:
            bookings.returnToActualJourney()
            if let session = currentJourneyForShortcut {
                chrome.openBooking(id: session.id)
            } else {
                chrome.navigate(to: .booking)
            }
        case .flights:
            sharedChrome.openHotels(board: .flights)
        case .supportBeforeDelete:
            isSupportQuickActionDialogPresented = true
        }
    }

    private var quickActionSupportTitle: String {
        switch settings.language {
        case .russian: return "Хотите удалить приложение?"
        case .english: return "Thinking of deleting the app?"
        case .uzbek: return "Ilovani o‘chirib tashlamoqchimisiz?"
        case .uzbekCyrillic: return "Иловани ўчириб ташламоқчимисиз?"
        default: return "Thinking of deleting the app?"
        }
    }

    private var quickActionSupportMessage: String {
        switch settings.language {
        case .russian: return "Мы точно можем помочь. Позвоните нам, и мы поможем с вашей поездкой, бронированием или входом в аккаунт."
        case .english: return "We can help. Call us and we will help with your trip, booking or sign-in."
        case .uzbek: return "Yordam bera olamiz. Safar, bron yoki akkauntga kirish bo‘yicha bizga qo‘ng‘iroq qiling."
        case .uzbekCyrillic: return "Ёрдам бера оламиз. Сафар, брон ёки аккаунтга кириш бўйича бизга қўнғироқ қилинг."
        default: return "We can help. Call us and we will help with your trip, booking or sign-in."
        }
    }

    private var quickActionCallButtonTitle: String {
        switch settings.language {
        case .russian: return "Позвонить"
        case .english: return "Call"
        case .uzbek: return "Qo‘ng‘iroq qilish"
        case .uzbekCyrillic: return "Қўнғироқ қилиш"
        default: return "Call"
        }
    }

    private func callQuickActionSupport() {
        let digits = IumrahQuickActionCenter.shared.supportPhoneNumber.filter { !$0.isWhitespace }
        guard let url = URL(string: "tel://\(digits)") else { return }
        UIApplication.shared.open(url)
    }

    // The launch wrapper can receive a URL before RootView is mounted. Route it
    // once after onboarding, using the same router as live universal links.
    @MainActor
    private func handlePendingLaunchLink() {
        guard let launchLink, launchLink != lastHandledLaunchLink else { return }
        if let ticket = TogetherTicket(scanned: launchLink.absoluteString) {
            lastHandledLaunchLink = launchLink
            initialLogin = false
            familyFromPush = false
            checkingTrips = false
            switchingTo = nil
            chrome.closeSidebar()
            observerChrome.closeSidebar()
            legacyDestination = nil
            bookings.returnToActualJourney()
            // Reconcile the live scope first. A pending preview reset must not
            // discard this invitation immediately after presenting it.
            together.configure(account, booking: togetherBooking, preview: false, language: settings.language)
            together.sheet = .join(ticket)
            return
        }
        if let invitation = FamilyInvitation.from(launchLink) {
            lastHandledLaunchLink = launchLink
            openFamilyInvitation(invitation)
            return
        }
        guard hasCompletedOnboarding, modes.entry == .workspace else { return }
        lastHandledLaunchLink = launchLink
        handleDeepLink(launchLink)
    }

    @MainActor
    private func handleDeepLink(_ url: URL) {
        bookings.returnToActualJourney()
        if url.scheme?.lowercased() == "iumrah",
           url.host?.lowercased() == "widget" {
            let components = url.pathComponents.filter { $0 != "/" }
            guard let destination = components.first?.lowercased() else { return }

            switch destination {
            case "booking", "flight":
                guard components.count >= 2 else { return }
                pendingExternalFlight = destination == "flight"
                let bookingID = components[1].removingPercentEncoding ?? components[1]
                guard !bookingID.isEmpty else { return }
                pendingExternalBookingID = bookingID
                resolveExternalBookingIfAuthorized()
            case "planned":
                chrome.openUmrahPlan()
            case "account":
                sharedChrome.navigate(to: .account)
            default:
                break
            }
            return
        }

        let hotelID: String?

        if url.scheme?.lowercased() == "https",
           url.host?.lowercased() == "iumrah.app" {
            let components = url.pathComponents.filter { $0 != "/" }
            if components.count == 3,
               components[0] == "flights",
               components[1] == "package",
               components[2].range(of: "^\\d{10}$", options: .regularExpression) != nil {
                sharedChrome.openPackage(id: components[2])
                return
            }
            guard components.count == 2 else { return }
            let rawValue = components[1].removingPercentEncoding ?? components[1]
            switch components[0] {
            case "booking":
                guard !rawValue.isEmpty else { return }
                pendingExternalFlight = false
                pendingExternalBookingID = rawValue
                resolveExternalBookingIfAuthorized()
                return
            case "h":
                hotelID = HotelStorefrontService.decodePublicHotelToken(rawValue)
            case "hotel":
                hotelID = rawValue
            default:
                hotelID = nil
            }
        } else if url.scheme?.lowercased() == "iumrahapp",
                  url.host?.lowercased() == "hotel" {
            let token = url.pathComponents.filter { $0 != "/" }.first ?? ""
            let rawValue = token.removingPercentEncoding ?? token
            hotelID = HotelStorefrontService.decodePublicHotelToken(rawValue)
        } else {
            hotelID = nil
        }

        guard let hotelID,
              !hotelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        var queryValues: [String: String] = [:]
        for item in query {
            guard let value = item.value else { continue }
            queryValues[item.name.lowercased()] = value
        }
        let truthy = { (value: String?) -> Bool in
            ["1", "true", "yes", "on"].contains(value?.lowercased() ?? "")
        }
        let openConfigurator = truthy(queryValues["configurator"])

        let configuratorDeepLink: HotelConfiguratorDeepLink?
        if openConfigurator {
            let hasMealSnapshot = queryValues["makkah_lunch"] != nil
                || queryValues["makkah_dinner"] != nil
                || queryValues["madinah_dinner"] != nil
            let meals = hasMealSnapshot
                ? PackageMealSelection(
                    makkahLunch: truthy(queryValues["makkah_lunch"]),
                    makkahDinner: truthy(queryValues["makkah_dinner"]),
                    madinahDinner: truthy(queryValues["madinah_dinner"])
                )
                : nil
            configuratorDeepLink = HotelConfiguratorDeepLink(
                hotelID: hotelID,
                adults: queryValues["adults"].flatMap { Int($0) },
                children: queryValues["children"].flatMap { Int($0) },
                infants: queryValues["infants"].flatMap { Int($0) },
                rooms: queryValues["rooms"].flatMap { Int($0) },
                scope: queryValues["scope"].flatMap { JourneyScope(rawValue: $0) },
                firstSaudiCity: queryValues["first_city"].map { $0.uppercased() }.flatMap { SaudiArrivalAirport(rawValue: $0) },
                mealSelection: meals,
                outboundOptionID: queryValues["outbound"],
                inboundOptionID: queryValues["inbound"]
            )
        } else {
            configuratorDeepLink = nil
        }

        sharedChrome.openHotel(
            id: hotelID,
            openConfigurator: openConfigurator,
            configuratorDeepLink: configuratorDeepLink
        )
    }

    private var currentJourneyForShortcut: StoredBookingSession? {
        guard let session = bookings.journeyActualSession,
              bookings.journeySessions(accountToken: account.bearerToken).contains(where: { $0.id == session.id }),
              session.journeyCandidate.status.isActive else { return nil }
        return session
    }

    @MainActor
    private func syncWidgets() {
        IumrahWidgetSyncService.sync(
            bookings: currentJourneyForShortcut.map { [$0] } ?? [],
            account: account.account,
            plannedTrip: UmrahPlanStore.shared.trip,
            languageCode: settings.language.rawValue
        )
    }

    @MainActor
    private func bootstrapAfterOnboardingIfNeeded() async {
        guard !hasBootstrappedAfterOnboarding else { return }
        hasBootstrappedAfterOnboarding = true

        // Keep the cinematic first launch independent from account/network restoration.
        // This prevents stale sessions or slow network calls from competing with the intro.
        bookings.setAccountToken(account.bearerToken, owner: account.iumrahID)
        await account.restore()
        settings.syncAccountAutofill(to: account.account)
        bookings.setAccountToken(account.bearerToken, owner: account.iumrahID)

        let initialScope = accountScope
        await bookings.refreshTrips()
        if accountScope == initialScope { await linkLocalBookingsToAccount() }
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
        await IumrahFlightActivityManager.shared.reconcile(bookings.journeySessions(accountToken: account.bearerToken))
        #endif
        syncWidgets()
        if modes.visible == .pilgrim {
            await requestPilgrimNotificationsOnce()
        } else {
            await push.refreshAndRegisterIfAllowed()
        }
        journeyBootstrapFinished = true
        // Login may have completed while session restoration or the system
        // authorization prompt was suspended.
        if initialScope != accountScope { accountScopeChanged(accountScope) }
        else { await synchronizeNotifications() }
        handleOpenedPushIfNeeded()
        resolveExternalBookingIfAuthorized()
    }

    @MainActor
    private func accountScopeChanged(_ scope: AccountScope) {
        lastRegistration = nil
        pendingLinks.removeAll()
        bookings.setAccountToken(scope.token, owner: scope.owner)
        updateLocalNotifications()
        if scope.token == nil {
            if let id = chrome.requestedTrip?.id,
               !bookings.journeySessions(accountToken: scope.token).contains(where: { $0.id == id }) {
                chrome.clearTripRequest()
            }
            for router in [chrome, observerChrome] {
                if let key = router.requestedChatBookingID, !bookings.canUseCareChat(for: key) {
                    router.requestedChatBookingID = nil
                }
            }
        }
        guard journeyBootstrapFinished else { return }
        Task {
            guard accountScope == scope else { return }
            if scope.token != nil {
                if bookings.accountTripsRestoreState == .notRequested {
                    await bookings.refreshTrips()
                } else if bookings.accountTripsRestoreState == .loading, let token = scope.token {
                    await bookings.restoreAccountTrips(token: token)
                }
                guard accountScope == scope else { return }
                await linkLocalBookingsToAccount()
            }
            guard accountScope == scope else { return }
            await synchronizeNotifications()
        }
    }

    @MainActor
    private func bookingSessionsChanged() {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(ActivityKit)
        if journeyBootstrapFinished { Task { await IumrahFlightActivityManager.shared.reconcile(bookings.journeySessions(accountToken: account.bearerToken)) } }
        #endif
        updateLocalNotifications()
        handleOpenedPushIfNeeded()
        resolveExternalBookingIfAuthorized()
        syncWidgets()
        quickActions.refreshShortcutItems(language: settings.language, activeBooking: currentJourneyForShortcut)
        guard journeyBootstrapFinished, bookings.accountTripsRestoreState != .loading else { return }
        // Status-only changes update local reminders. Only changes in the
        // authorization scope should trigger linking and push registration.
        if notificationRegistration != lastRegistration {
            Task {
                await linkLocalBookingsToAccount()
                await synchronizeNotifications()
            }
        } else {
            scheduleJourneyNotifications()
        }
    }

    @MainActor
    private func maintainActiveJourneys() async {
        // A system prompt can temporarily make the app inactive. Only a genuine
        // background return needs a foreground retry, never a tab transition.
        if needsForegroundReconciliation {
            await push.refreshAndRegisterIfAllowed()
            await bookings.refreshJourneyStatuses(restoringAccount: true)
            guard !Task.isCancelled else { return }
            needsForegroundReconciliation = false
            await synchronizeNotifications()
        }
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(60)) } catch { break }
            guard !Task.isCancelled else { break }
            await bookings.refreshJourneyStatuses(restoringAccount: bookings.accountTripsRestoreState == .failed)
            guard !Task.isCancelled else { break }
            if !bookings.journeySnapshot.presentation.isPreview {
                await IumrahJourneyNotificationSync.shared.synchronize(sessions: bookings.journeySessions(accountToken: account.bearerToken), token: push.deviceToken)
            }
        }
    }

    @MainActor
    private func updateLocalNotifications() {
        let scoped = bookings.journeySessions(accountToken: account.bearerToken)
        clientNotifications.bindScope(accountToken: account.bearerToken, sessions: scoped)
        clientNotifications.syncBookingReceipts(scoped, language: settings.language)
    }

    @MainActor
    private func scheduleJourneyNotifications() {
        guard !bookings.journeySnapshot.presentation.isPreview else { return }
        let scope = clientNotifications.scopeRevision
        Task { @MainActor in
            guard scope == clientNotifications.scopeRevision else { return }
            await IumrahJourneyReminderScheduler.syncDelivered()
            guard scope == clientNotifications.scopeRevision else { return }
            let scoped = bookings.journeySessions(accountToken: account.bearerToken)
            await IumrahJourneyReminderScheduler.synchronize(scoped, itineraries: bookings.reminderItineraries, operationalResults: bookings.travelOperationalResults)
            guard scope == clientNotifications.scopeRevision else { return }
            await IumrahJourneyNotificationSync.shared.synchronize(sessions: scoped, token: push.deviceToken)
        }
    }

    private var notificationRegistration: NotificationRegistration {
        NotificationRegistration(scope: clientNotifications.scopeRevision, device: push.deviceToken,
                                 locale: settings.language.rawValue,
                                 credentials: Set(bookings.sessions.map(BookingStore.SubscriptionCredential.init)))
    }

    @MainActor
    private func synchronizeNotifications() async {
        guard journeyBootstrapFinished, !needsForegroundReconciliation,
              bookings.accountTripsRestoreState != .loading else { return }
        updateLocalNotifications()
        let inputs = notificationRegistration
        guard inputs != lastRegistration else { return }
        lastRegistration = inputs
        scheduleJourneyNotifications()
        let device = inputs.device
        let locale = inputs.locale
        await clientNotifications.sync(
            deviceToken: device,
            accountToken: account.bearerToken,
            hasTrip: !bookings.journeyScopedSessions.isEmpty,
            locale: locale
        )
        guard inputs == notificationRegistration, let device, !device.isEmpty else { return }
        await bookings.syncPushSubscriptions(deviceToken: device, locale: locale)
    }

    @MainActor
    private func handleOpenedPushIfNeeded() {
        guard modes.visible != nil, handledPushRevision != push.openRevision, let event = push.lastOpenedEvent else { return }
        // An actual incoming notification never routes inside a demo context.
        bookings.returnToActualJourney()
        if event.type == "family_event" {
            handledPushRevision = push.openRevision
            if IumrahClientReleasePolicy.familyEnabled && account.isAuthenticated { familyFromPush = true }
            return
        }
        if event.type.hasPrefix("chat_") {
            guard let key = bookings.careChatKey(for: event) else { return }
            handledPushRevision = push.openRevision
            sharedChrome.openChat(bookingID: key)
            return
        }
        if let pilgrimID = event.pilgrimID, !IumrahSeamlessBookingPolicy.sameIdentity(pilgrimID, account.account?.iumrahID) {
            guard let bookingID = event.bookingID, let local = bookings.booking(id: bookingID),
                  !local.accessToken.isEmpty, let owner = local.displayPilgrimID,
                  IumrahSeamlessBookingPolicy.sameIdentity(owner, pilgrimID) else { return }
        }
        if event.type == "system_notification" {
            if let id = event.destinationBookingID, !bookings.canOpenBookingFromPush(id: id) { return }
            handledPushRevision = push.openRevision
            routeNotification(destination: event.destination, bookingID: event.destinationBookingID)
            if let id = event.notificationID, let booking = event.destinationBookingID { clientNotifications.markJourneyEventOpened(id: id, bookingID: booking) }
            if let id = event.notificationID, let notification = clientNotifications.notification(id: id) {
                Task { await clientNotifications.markOpened(notification, accountToken: account.bearerToken) }
            }
            return
        }
        if let bookingID = event.bookingID ?? event.destinationBookingID {
            if bookings.canOpenBookingFromPush(id: bookingID) {
                handledPushRevision = push.openRevision
                chrome.openBooking(id: bookingID)
            }
        }
    }

    @MainActor
    private func resolveExternalBookingIfAuthorized() {
        guard let id = pendingExternalBookingID, bookings.canOpenBookingFromPush(id: id) else { return }
        pendingExternalBookingID = nil
        let flight = pendingExternalFlight; pendingExternalFlight = false
        bookings.returnToActualJourney()
        if flight, let session = bookings.journeySessions(accountToken: account.bearerToken).first(where: { $0.id == id }), [.ready, .travel].contains(session.journeyCandidate.status.phase ?? .discovery), bookings.selectJourneyBooking(id: id) {
            chrome.openJourneyContext(.flights, bookingID: id)
        } else { chrome.openBooking(id: id) }
    }

    @MainActor
    private func routeNotification(destination: String?, bookingID: String?) {
        switch destination {
        case "hotels": sharedChrome.navigate(to: .hotels)
        case "bookings": chrome.navigate(to: .booking)
        case "care", "chat":
            if let bookingID, bookings.canUseCareChat(for: bookingID) { sharedChrome.openChat(bookingID: bookings.careChatKey(for: bookingID)) }
            else if bookingID == nil { sharedChrome.navigate(to: .care) }
        case "account": sharedChrome.navigate(to: .account)
        case "prayer": sharedChrome.openPrayerNotificationsDestination()
        case "route":
            guard let bookingID, bookings.canOpenBookingFromPush(id: bookingID) else { return }
            chrome.openBooking(id: bookingID, panel: .schedule)
        case "flights", "documents":
            guard let bookingID, bookings.canOpenBookingFromPush(id: bookingID), bookings.selectJourneyBooking(id: bookingID) else { return }
            chrome.closeNotifications()
            if destination == "flights" { chrome.openJourneyContext(.flights, bookingID: bookingID) }
            else { chrome.openJourneyContext(.documents, bookingID: bookingID) }
        case "booking":
            if let bookingID, bookings.canOpenBookingFromPush(id: bookingID) { chrome.openBooking(id: bookingID) }
            else { chrome.navigate(to: .booking) }
        default: sharedChrome.navigate(to: .home)
        }
    }

    @MainActor
    private func linkLocalBookingsToAccount() async {
        guard account.isAuthenticated else { return }
        let scope = accountScope
        for session in bookings.sessions {
            guard accountScope == scope, !Task.isCancelled else { return }
            guard !bookings.hasVerifiedAccountTrip(session.id) else { continue }
            // A restored profile may coexist with older guest bookings on this device.
            // Never attach those to a different person merely because they are local.
            guard let owner = session.displayPilgrimID, let current = account.iumrahID,
                  IumrahSeamlessBookingPolicy.sameIdentity(owner, current) else { continue }
            let bookingToken = session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !bookingToken.isEmpty, pendingLinks.insert(session.id).inserted else { continue }
            defer { if accountScope == scope { pendingLinks.remove(session.id) } }
            if let linked = try? await account.linkBooking(bookingID: session.id, bookingToken: bookingToken),
               linked.ok, accountScope == scope, !Task.isCancelled,
               bookings.booking(id: session.id)?.accessToken == session.accessToken,
               IumrahSeamlessBookingPolicy.sameIdentity(linked.pilgrimID, current) {
                bookings.applyCanonicalLink(linked, to: session.id)
            }
        }
    }

    private var telemetryScreen: String {
        guard let mode = modes.visible else { return "onboarding" }
        if mode == .observer {
            return observerChrome.currentTab == .booking ? "family_locator" : "family_" + telemetryName(for: observerChrome.currentTab)
        }
        return telemetryName(for: chrome.currentTab)
    }

    private func telemetryName(for tab: AppTab) -> String {
        switch tab {
        case .home: return "home"
        case .hotels: return "packages"
        case .together: return "family_together"
        case .booking: return "bookings"
        case .care: return "care"
        case .account: return "account"
        case .flights: return "flights"
        case .documents: return "documents"
        }
    }

    // Mount each workspace on first visit. Hiding it keeps its NavigationStacks,
    // scroll positions and forms alive; the inactive trees receive no input.
    private var rootContent: some View {
        ZStack {
            familyWorkspaces
                .allowsHitTesting(switchingTo == nil)
                .accessibilityHidden(switchingTo != nil)
            if let switchingTo {
                FamilyModeTransition(destination: switchingTo)
                    .transition(.opacity)
                    .zIndex(4)
                    .task(id: switchingTo) { await completeSwitch(to: switchingTo) }
            }
        }
        .onAppear {
            guard !didRestoreSelection else { return }
            didRestoreSelection = true
            if chrome.requestedTab == nil, chrome.currentTab == .home {
                let target = AppTab(rawValue: modes.tab(.pilgrim)) ?? .home
                restoreTogether = target == .together && !visibleTabs.contains(.together)
                chrome.currentTab = visibleTab(target)
                lastActualTab = chrome.currentTab
            }
        }
        .onChange(of: modes) { _, value in value.save() }
        .task(id: checkingTrips) {
            guard checkingTrips else { return }
            defer { if !Task.isCancelled { checkingTrips = false } }
            guard let token = account.bearerToken, modes.entry == .choice else { return }
            bookings.setAccountToken(token, owner: account.iumrahID)
            await bookings.restoreAccountTrips(token: token)
            guard !Task.isCancelled, checkingTrips, modes.entry == .choice,
                  account.bearerToken == token else { return }
            // An unavailable server is not evidence of an empty account.
            modes.select(.pilgrim, hasOwnJourney: hasOwnJourney || bookings.accountTripsRestoreState != .loaded)
        }
        .onChange(of: familyAlerts.pending, initial: true) { _, request in
            guard request != nil else { return }
            if modes.entry == .smart { suspendedSmart = true }
            checkingTrips = false
            openRecipientTab(.home)
        }
        .onChange(of: observerChrome.currentTab) { _, tab in
            modes.remember(tab.rawValue, in: .observer)
            guard modes.visible == .observer else { return }
            let screen = telemetryScreen
            Task { await IumrahIntelligence.shared.screenChanged(to: screen) }
        }
        .onChange(of: modes.visible, initial: true) { _, next in
            #if IUMRAH_AI_PILOT
            if next != .pilgrim { chrome.resetConfiguratorHandoff() }
            #endif
            chrome.observerCommands = next == .observer ? observerChrome : nil
            guard let next else { return }
            handlePendingLaunchLink()
            if journeyBootstrapFinished { handleOpenedPushIfNeeded() }
            let screen = telemetryScreen
            Task {
                if next == .pilgrim && journeyBootstrapFinished {
                    await requestPilgrimNotificationsOnce()
                }
                await IumrahIntelligence.shared.screenChanged(to: screen)
            }
        }
        .onChange(of: account.iumrahID) { old, new in
            #if IUMRAH_AI_PILOT
            chrome.resetConfiguratorHandoff()
            #endif
            if new != nil { initialLogin = false }
            // Purge private routes on identity change without changing modes.
            if old != nil && old != new {
                observerChrome.currentTab = .home
                observerChrome.closeNotifications()
                observerChrome.requestedChatBookingID = nil
                observerChrome.isPrayerNotificationDestinationPresented = false
                observerChrome.isESIMPresented = false
            }
        }
        .sheet(isPresented: $initialLogin) {
            FamilyEntrySignInView()
                .environment(\.iumrahObserverNavigation, true)
        }
    }

    @ViewBuilder private var familyWorkspaces: some View {
        if modes.mounted.contains(.pilgrim) {
            pilgrimSpace
                .environment(\.iumrahRootNavigationSuppressed, legacyDestination != nil || modes.visible != .pilgrim)
                .familyWorkspaceVisibility(modes.visible == .pilgrim)
        }
        if modes.mounted.contains(.observer) {
            IumrahFamilyObserverWorkspace(openInvitation: { openFamilyInvitation(nil) })
                .environmentObject(observerChrome)
                .environment(\.iumrahRootNavigationSuppressed, modes.visible != .observer)
                .familyWorkspaceVisibility(modes.visible == .observer)
        }
        if modes.entry == .choice {
            FamilyModeEntry(choose: chooseMode, signIn: { initialLogin = true }, checkingTrips: checkingTrips)
                .transition(.opacity)
        }
        if modes.entry == .smart || suspendedSmart {
            SmartConfiguratorFlow(firstLaunch: true) {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
                    suspendedSmart = false
                    modes.enter(.pilgrim)
                }
            }
            .environment(\.iumrahTabIsActive, modes.entry == .smart)
            .familyWorkspaceVisibility(modes.entry == .smart)
        }
        if modes.entry == .connect {
            FamilyInvitationEntry(invitation: modes.invitation, onContinue: {
                openRecipientTab(.home)
            }, onBack: connectionBack, onDismiss: finishConnection, onAccount: {
                openRecipientTab(.account)
            })
                .id(modes.invitation?.id)
                .transition(.opacity)
        }
    }

    private func openRecipientTab(_ tab: AppTab) {
        observerChrome.closeSidebar()
        observerChrome.closeNotifications()
        observerChrome.isESIMPresented = false
        observerChrome.isPrayerNotificationDestinationPresented = false
        observerChrome.requestedTab = nil
        observerChrome.currentTab = tab
        modes.enter(.observer)
        modes.remember(tab.rawValue, in: .observer)
    }

    private var connectionBack: (() -> Void)? {
        if !suspendedSmart && modes.mode != .observer {
            return { modes.back() }
        }
        return nil
    }

    private func finishConnection() {
        if suspendedSmart && modes.mode != .observer {
            suspendedSmart = false
            modes.select(.pilgrim, hasOwnJourney: false)
        } else if modes.invitation != nil {
            modes.back()
        } else {
            modes.finishIntroduction()
        }
    }

    private func openFamilyInvitation(_ link: FamilyInvitation?) {
        initialLogin = false
        checkingTrips = false
        switchingTo = nil
        chrome.closeSidebar()
        observerChrome.closeSidebar()
        familyFromPush = false
        legacyDestination = nil
        if modes.entry == .smart { suspendedSmart = true }
        modes.open(link)
    }

    private var pilgrimSpace: some View {
        IumrahAdaptiveAppShell {
            pilgrimPages(compact: true)
        } detail: { _ in
            pilgrimPages(compact: false)
        }
    }

    @ViewBuilder private func pilgrimPages(compact: Bool) -> some View {
        if let phase = bookings.journeySnapshot(accountToken: account.bearerToken)?.previewPhase {
            IumrahJourneyPreviewView(phase: phase, openMenu: compact ? { chrome.openSidebar() } : nil,
                                     returnToActual: { bookings.returnToActualJourney() })
                .id(phase)
        } else {
            tabs
        }
    }

    private var hasOwnJourney: Bool {
        let saved = HomePersonalizationStore.shared.snapshot(owner: HomePersonalizationStore.owner(account))
        return !bookings.journeySessions(accountToken: account.bearerToken).isEmpty ||
            saved.smart != nil || saved.flightSearch != nil
    }

    private func chooseMode(_ target: FamilyMode) {
        checkingTrips = false
        if target == .pilgrim && suspendedSmart {
            suspendedSmart = false
            modes.select(.pilgrim, hasOwnJourney: false)
            return
        }
        // A returning customer may have signed in on the first screen of a
        // clean installation. Join the existing restoration before offering Smart.
        if target == .pilgrim, modes.needsPilgrimIntroduction, !hasOwnJourney,
           account.isAuthenticated, bookings.accountTripsRestoreState != .loaded {
            if modes.entry == .choice {
                checkingTrips = true
            } else {
                // Never hold the Orbit transition open for a network request.
                modes.enter(.pilgrim)
            }
            return
        }
        modes.select(target, hasOwnJourney: hasOwnJourney)
    }

    private func requestMode(_ target: FamilyMode) {
        chrome.closeSidebar()
        observerChrome.closeSidebar()
        familyFromPush = false
        guard switchingTo == nil, target != modes.visible else { return }
        IumrahHaptics.selection()
        withAnimation(.easeOut(duration: reduceMotion ? 0.08 : 0.16)) { switchingTo = target }
    }

    @MainActor private func completeSwitch(to target: FamilyMode) async {
        do {
            try await Task.sleep(for: .milliseconds(reduceMotion ? 80 : 175))
            guard !Task.isCancelled, switchingTo == target else { return }
            chooseMode(target)
            if !reduceMotion { try await Task.sleep(for: .milliseconds(540)) }
            guard !Task.isCancelled, switchingTo == target else { return }
            withAnimation(.easeOut(duration: reduceMotion ? 0.10 : 0.20)) { switchingTo = nil }
        } catch { /* An external route superseded this transition. */ }
    }

    @MainActor private func requestPilgrimNotificationsOnce() async {
        guard !askedForPilgrimNotifications, modes.visible == .pilgrim else { return }
        askedForPilgrimNotifications = true
        await push.ensureAuthorizationForClientNotifications()
    }

    private var adaptiveTabSelection: Binding<AppTab> {
        Binding(get: { visibleTab(chrome.currentTab) }, set: { tab in
            guard legacyDestination == nil, visibleTabs.contains(tab) else { return }
            #if IUMRAH_AI_PILOT
            // A normal Packages tab tap resets its board and pops Smart.
            // Return to the exact existing stack after discussing a copy.
            if tab == .hotels, chrome.takeSmartPackagesReturn() {
                chrome.currentTab = tab
                lastActualTab = tab
                return
            }
            #endif
            if tab == .hotels { chrome.selectPackages() }
            chrome.currentTab = tab
            lastActualTab = tab
        })
    }

    private func handleAdaptiveRequest(_ tab: AppTab) {
        chrome.closeSidebar()
        if tab == .together {
            guard visibleTabs.contains(tab) else { return }
            closeContextAndSelect(tab)
            return
        }
        if tab == .hotels && !visibleTabs.contains(.hotels) {
            openLegacyPage(.hotels)
            return
        }
        if IumrahAdaptivePages.usesLegacyDestination(tab, phase: actualPhase) {
            openLegacyPage(tab)
        } else {
            if legacyDestination != nil { legacyReturnTab = tab; legacyDestination = nil }
            chrome.currentTab = IumrahAdaptivePages.normalized(tab, phase: actualPhase)
            lastActualTab = chrome.currentTab
        }
    }

    private func openLegacyPage(_ tab: AppTab) {
        guard adaptiveSnapshot?.presentation.isPreview != true else { return }
        if tab == .booking || tab == .care {
            closeContextAndSelect(tab)
            return
        }
        if tab == .account, let route = legacyDestination, route.tab == .flights || route.tab == .documents {
            closeContextAndSelect(.account)
            return
        }
        if legacyDestination == nil {
            legacyReturnTab = visibleTab(lastActualTab)
        }
        if IumrahAdaptivePages.tabs(nil).contains(tab) { chrome.currentTab = tab }
        let contextual = tab == .flights || tab == .documents
        let bookingID = contextual ? (chrome.requestedContextBookingID ?? adaptiveSnapshot?.operationalBookingID) : nil
        if legacyDestination?.tab != tab || legacyDestination?.bookingID != bookingID {
            legacyDestination = IumrahLegacyPageRoute(tab: tab, bookingID: bookingID)
        }
    }

    private var tabs: some View {
        TabView(selection: adaptiveTabSelection) {
            ForEach(visibleTabs, id: \.self) { tab in
                selectedTabScreen(for: tab)
                    .tabItem { Label(tab.title(for: settings.language), systemImage: tab.systemImage) }
                    .tag(tab)
            }
        }
        .tint(Color.primary)
        .toolbar((chrome.isImmersiveMode || chrome.isInternalNavigationActive) ? .hidden : .visible, for: .tabBar)
        // A login changes every private route. Selecting a booking only
        // resets booking-specific stacks, preserving the video and catalogue.
        .id(account.iumrahID)
    }

    // Each primary tab keeps one navigation stack, even while the selected
    // trip is being restored or changes phase. Care consumes its chat route.
    @ViewBuilder
    private func selectedTabScreen(for tab: AppTab) -> some View {
        switch tab {
        case .home: tabScreen(for: .home) { HomeDashboardView(openLegacy: openLegacyPage) }
        case .hotels: tabScreen(for: .hotels) { HotelsHomeView() }
        case .together: tabScreen(for: .together) { TogetherHomeView() }.id(together.joined)
        case .booking: tabScreen(for: .booking) { BookingsHomeView() }
        case .care: tabScreen(for: .care) { CareHomeView() }
        case .account: tabScreen(for: .account) { IumrahAccountView() }
        case .flights, .documents:
            // Auxiliary destinations are never TabView children.
            contextualTripScreen(IumrahLegacyPageRoute(tab: tab, bookingID: adaptiveSnapshot?.operationalBookingID))
        }
    }

    @ViewBuilder
    private func contextualTripScreen(_ route: IumrahLegacyPageRoute) -> some View {
        if let id = route.bookingID,
           let session = bookings.journeySessions(accountToken: account.bearerToken).first(where: { $0.id == id && $0.journeyCandidate.status.phase != nil }),
           adaptiveSnapshot?.presentation.isPreview != true {
            if adaptiveSnapshot?.operationalBookingID == id,
               let phase = session.journeyCandidate.status.phase,
               let page = IumrahAdaptivePages.definition(phase, route.tab) {
                IumrahAdaptivePageView(page: page, bookingID: id, openLegacy: openLegacyPage,
                    contextual: true, selectContextTab: closeContextAndSelect)
                    .navigationTitle(route.tab.title(for: settings.language))
                    .toolbar(.visible, for: .navigationBar)
            } else if route.tab == .flights {
                IumrahAdaptiveFlightDetails(session: session)
                    .navigationTitle(route.tab.title(for: settings.language))
            } else {
                IumrahTravelWalletScreen(bookingID: id)
            }
        } else {
            ContentUnavailableView("Поездка недоступна", systemImage: "suitcase", description: Text("Выберите доступную поездку в разделе «Поездки»."))
                .navigationTitle(route.tab.title(for: settings.language))
        }
    }

    private func closeContextAndSelect(_ tab: AppTab) {
        guard visibleTabs.contains(tab) else { return }
        legacyReturnTab = tab
        chrome.currentTab = tab
        legacyDestination = nil
    }

    private func tabScreen<Content: View>(for tab: AppTab, @ViewBuilder content: () -> Content) -> some View {
        AppNavigationContainer(tab: tab) { content() }
    }
}

private extension View {
    func familyWorkspaceVisibility(_ active: Bool) -> some View {
        self.opacity(active ? 1 : 0)
            .allowsHitTesting(active)
            .accessibilityHidden(!active)
            .disabled(!active)
    }
}

private struct IumrahLegacyPageRoute: Identifiable {
    let id = UUID()
    let tab: AppTab
    let bookingID: String?
}
// Compatibility boundary for the launch wrapper. Keep the existing URL router
// independent of the wrapper's concrete type (which changed after V30's base).
private enum RootLaunchURLAdapter {
    static func resolve<T>(_ link: T?) -> URL? {
        guard let link else { return nil }
        return extract(link, depth: 0, allowsString: false)
    }

    private static func extract(_ value: Any, depth: Int, allowsString: Bool) -> URL? {
        guard depth < 6 else { return nil }
        if let url = value as? URL { return supported(url) ? url : nil }
        if let components = value as? URLComponents, let url = components.url {
            return supported(url) ? url : nil
        }
        if let string = value as? String {
            guard allowsString, let url = URL(string: string), supported(url) else { return nil }
            return url
        }

        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .optional:
            guard let child = mirror.children.first else { return nil }
            return extract(child.value, depth: depth + 1, allowsString: allowsString)
        case .struct, .enum, .tuple, .class:
            break
        default:
            return nil
        }

        // Prefer explicitly named URL fields to unrelated metadata in the envelope.
        let urlFields: Set<String> = ["url", "webpageurl", "deeplinkurl", "launchurl", "incomingurl", "rawurl", "absoluteurl", "linkurl", "_url"]
        let preferred = mirror.children.filter { child in
            child.label.map { urlFields.contains($0.lowercased()) } ?? false
        }
        let preferredURLs = Set(preferred.compactMap { extract($0.value, depth: depth + 1, allowsString: true) })
        if preferredURLs.count == 1 { return preferredURLs.first }
        if preferredURLs.count > 1 { return nil }

        // Also support an enum's associated URL or a nested typed envelope.
        // Do not parse arbitrary strings such as UUIDs, names or other metadata.
        let candidates = Set(mirror.children.compactMap { child in
            extract(child.value, depth: depth + 1, allowsString: false)
        })
        return candidates.count == 1 ? candidates.first : nil
    }

    private static func supported(_ url: URL) -> Bool {
        if TogetherTicket(scanned: url.absoluteString) != nil { return true }
        if FamilyInvitation.from(url) != nil { return true }
        guard let scheme = url.scheme?.lowercased() else { return false }
        switch scheme {
        case "https": return url.host?.lowercased() == "iumrah.app"
        case "iumrah": return url.host?.lowercased() == "widget"
        case "iumrahapp": return url.host?.lowercased() == "hotel"
        default: return false
        }
    }
}
