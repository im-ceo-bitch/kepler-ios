import SwiftUI
import Foundation

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("iumrah.hasCompletedOnboarding.cinematic.v4") private var hasCompletedOnboarding = false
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
    private var visibleTabs: [AppTab] { IumrahAdaptivePages.tabs(actualPhase) }

    init(chrome: AppChromeStore, launchLink: URL? = nil) {
        self.chrome = chrome
        self.launchLink = launchLink
    }

    // The current app shell hands off IumrahLaunchLink?, not URL?. Keep the
    // legacy URL initializer for other callers and normalize the envelope here.
    init<LaunchLink>(chrome: AppChromeStore, launchLink: LaunchLink?) {
        self.init(chrome: chrome, launchLink: RootLaunchURLAdapter.resolve(launchLink))
    }

    var body: some View {
        journeyHost
            .preferredColorScheme(settings.appearance.colorScheme)
            .environment(\.layoutDirection, settings.language.isRightToLeft ? .rightToLeft : .leftToRight)
            .environmentObject(settings)
            .environmentObject(chrome)
            .environmentObject(journey)
            .environmentObject(manualJourney)
            .environmentObject(bookings)
            .environmentObject(account)
            .environmentObject(hotelStorefront)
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
            .onChange(of: launchLink) { _, next in
                if next == nil { lastHandledLaunchLink = nil }
                handlePendingLaunchLink()
            }
            .onChange(of: chrome.currentTab) { _, next in
                if legacyDestination == nil && chrome.requestedTab == nil && visibleTabs.contains(next) { lastActualTab = next }
                let screen = telemetryName(for: next)
                Task { await IumrahIntelligence.shared.screenChanged(to: screen) }
            }
            .onChange(of: chrome.requestedTab) { _, newValue in
                guard let newValue else { return }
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
                    await IumrahIntelligence.shared.screenChanged(to: telemetryName(for: chrome.currentTab))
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
            .onOpenURL { url in
                handleDeepLink(url)
            }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                guard let url = activity.webpageURL else { return }
                handleDeepLink(url)
            }
            .onChange(of: scenePhase) { _, phase in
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
                chrome.requestedContextBookingID = nil
                legacyDestination = nil; legacyReturnTab = .home; lastActualTab = .home; chrome.currentTab = .home
            }
            .fullScreenCover(item: $legacyDestination, onDismiss: {
                chrome.currentTab = IumrahAdaptivePages.normalized(legacyReturnTab, phase: actualPhase)
                lastActualTab = chrome.currentTab
                // A consumed legacy route must not reopen when navigating normally.
                chrome.requestedBookingID = nil
                chrome.requestedChatBookingID = nil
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
                        legacyTabScreen(for: route.tab)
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
                            legacyTabScreen(for: route.tab)
                        }
                    }
                }
                .environmentObject(settings).environmentObject(chrome).environmentObject(bookings)
                .environmentObject(account).environmentObject(journey).environmentObject(manualJourney)
                .environmentObject(hotelStorefront)
                .environment(\.iumrahNavigationChromeStyle, .sidebar)
                .environment(\.iumrahRootNavigationSuppressed, false)
                .background(Color.iumrahPageBackground.ignoresSafeArea())
                .onChange(of: account.bearerToken) { _, _ in legacyDestination = nil }
            }
            .onChange(of: chrome.bookingRouteRevision) { _, _ in
                if let id = chrome.requestedBookingID,
                   bookings.journeySessions(accountToken: account.bearerToken).contains(where: { $0.id == id }) {
                    bookings.selectJourneyBooking(id: id)
                }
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
            chrome.openHotels(board: .flights)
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
        guard hasCompletedOnboarding else { return }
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
                chrome.navigate(to: .account)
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
                chrome.openPackage(id: components[2])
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

        chrome.openHotel(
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
        await push.ensureAuthorizationForClientNotifications()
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
            if let id = chrome.requestedBookingID, bookings.booking(id: id) == nil { chrome.requestedBookingID = nil }
            if let key = chrome.requestedChatBookingID, !bookings.canUseCareChat(for: key) { chrome.requestedChatBookingID = nil }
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
        guard hasCompletedOnboarding, handledPushRevision != push.openRevision, let event = push.lastOpenedEvent else { return }
        // An actual incoming notification never routes inside a demo context.
        bookings.returnToActualJourney()
        if event.type == "family_event" {
            handledPushRevision = push.openRevision
            if account.isAuthenticated { familyFromPush = true }
            return
        }
        if event.type.hasPrefix("chat_") {
            guard let key = bookings.careChatKey(for: event) else { return }
            handledPushRevision = push.openRevision
            chrome.openChat(bookingID: key)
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
        case "hotels": chrome.navigate(to: .hotels)
        case "bookings": chrome.navigate(to: .booking)
        case "care", "chat":
            if let bookingID, bookings.canUseCareChat(for: bookingID) { chrome.openChat(bookingID: bookings.careChatKey(for: bookingID)) }
            else if bookingID == nil { chrome.navigate(to: .care) }
        case "account": chrome.navigate(to: .account)
        case "prayer": chrome.openPrayerNotificationsDestination()
        case "flights", "documents", "route":
            guard let bookingID, bookings.canOpenBookingFromPush(id: bookingID), bookings.selectJourneyBooking(id: bookingID) else { return }
            chrome.closeNotifications()
            if destination == "flights" { chrome.openJourneyContext(.flights, bookingID: bookingID) }
            else if destination == "documents" { chrome.openJourneyContext(.documents, bookingID: bookingID) }
            else { chrome.navigate(to: .booking) }
        case "booking":
            if let bookingID, bookings.canOpenBookingFromPush(id: bookingID) { chrome.openBooking(id: bookingID) }
            else { chrome.navigate(to: .booking) }
        default: chrome.navigate(to: .home)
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
        hasCompletedOnboarding ? telemetryName(for: chrome.currentTab) : "onboarding"
    }

    private func telemetryName(for tab: AppTab) -> String {
        switch tab {
        case .home: return "home"
        case .hotels: return "hotels"
        case .booking: return "bookings"
        case .care: return "care"
        case .account: return "account"
        case .flights: return "flights"
        case .documents: return "documents"
        }
    }

    private var rootContent: some View {
        Group {
            if hasCompletedOnboarding {
                IumrahAdaptiveAppShell {
                    if let phase = bookings.journeySnapshot(accountToken: account.bearerToken)?.previewPhase {
                        IumrahJourneyPreviewView(phase: phase, openMenu: { chrome.openSidebar() }, returnToActual: { bookings.returnToActualJourney() })
                            .id(phase)
                    } else {
                        tabs
                    }
                } detail: { tab in
                    if let phase = bookings.journeySnapshot(accountToken: account.bearerToken)?.previewPhase {
                        IumrahJourneyPreviewView(phase: phase, openMenu: nil, returnToActual: { bookings.returnToActualJourney() })
                            .id(phase)
                    } else {
                        tabs
                    }
                }
                .environment(\.iumrahRootNavigationSuppressed, legacyDestination != nil)
                .transition(.opacity.combined(with: .scale(scale: 0.985)))
            } else {
                SmartConfiguratorFlow(firstLaunch: true) {
                    withAnimation(.easeInOut(duration: 0.34)) {
                        hasCompletedOnboarding = true
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 1.015)))
            }
        }
        .animation(.easeInOut(duration: 0.28), value: hasCompletedOnboarding)
    }

    private var adaptiveTabSelection: Binding<AppTab> {
        Binding(get: { IumrahAdaptivePages.normalized(chrome.currentTab, phase: actualPhase) }, set: { tab in
            guard legacyDestination == nil, visibleTabs.contains(tab) else { return }
            chrome.currentTab = tab; lastActualTab = tab
        })
    }

    private func handleAdaptiveRequest(_ tab: AppTab) {
        chrome.closeSidebar()
        // Existing deep links, account and new-trip operations keep their
        // original destination. A hidden tab never gets inserted as a sixth tab.
        let explicitHome = tab == .home && (chrome.shouldOpenUmrahPlan || chrome.homeActivityRequested || chrome.sidebarActivityRoute != nil)
        let explicitBooking = tab == .booking && (chrome.requestedBookingID != nil || chrome.shouldStartTripBuilder || chrome.shouldStartFlightFirstBuilder)
        let explicitCare = tab == .care && chrome.requestedChatBookingID != nil
        let explicitHotel = tab == .hotels && (chrome.requestedHotelID != nil || chrome.requestedHotelsBoard != nil || chrome.requestedHotelTabSearch != nil || chrome.requestedPackageID != nil)
        if IumrahAdaptivePages.usesLegacyDestination(tab, phase: actualPhase, explicit: explicitHome || explicitBooking || explicitCare || explicitHotel) {
            openLegacyPage(tab)
        } else {
            if legacyDestination != nil { legacyDestination = nil; legacyReturnTab = tab }
            chrome.currentTab = IumrahAdaptivePages.normalized(tab, phase: actualPhase)
            lastActualTab = chrome.currentTab
        }
    }

    private func openLegacyPage(_ tab: AppTab) {
        guard adaptiveSnapshot?.presentation.isPreview != true else { return }
        if tab == .account, let route = legacyDestination, route.tab == .flights || route.tab == .documents {
            closeContextAndSelect(.account)
            return
        }
        if legacyDestination == nil {
            legacyReturnTab = IumrahAdaptivePages.normalized(lastActualTab, phase: actualPhase)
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
        // Keep five identities stable across phases. Reset private navigation when
        // the account's selected booking changes; the selected tab is retained.
        .id(IumrahAdaptiveRootIdentity(bookingID: adaptiveSnapshot?.actualBookingID, owner: account.iumrahID))
    }

    @ViewBuilder
    private func selectedTabScreen(for tab: AppTab) -> some View {
        if actualPhase == .discovery || tab == .account {
            legacyTabScreen(for: tab)
        } else if let phase = actualPhase, let id = adaptiveSnapshot?.operationalBookingID,
                  let page = IumrahAdaptivePages.definition(phase, tab) {
            tabScreen(for: tab) { IumrahAdaptivePageView(page: page, bookingID: id, openLegacy: openLegacyPage) }
        } else {
            switch tab {
            case .booking, .care, .account, .hotels: legacyTabScreen(for: tab)
            default:
                tabScreen(for: tab) {
                    IumrahRootScrollingPage(onRefresh: { await retryJourneyState() }, scrollingRefresh: true) {
                        EmptyView()
                    } content: {
                        VStack(spacing: 16) {
                            Text("Данные поездки ещё не подтверждены. Проверьте соединение или выберите доступное бронирование из меню.")
                                .font(.body).foregroundStyle(Color.iumrahMuted)
                            Button("Обновить состояние") { Task { await retryJourneyState() } }.buttonStyle(IumrahPrimaryButtonStyle())
                            Button("Связаться с поддержкой") { chrome.navigate(to: .care) }.buttonStyle(IumrahSecondaryButtonStyle())
                        }.padding(.horizontal, IumrahDesign.pagePadding)
                    }
                }
            }
        }
    }

    private func retryJourneyState() async {
        await bookings.refreshJourneyStatuses(restoringAccount: true)
    }

    @ViewBuilder
    private func legacyTabScreen(for tab: AppTab) -> some View {
        switch tab {
        case .home: tabScreen(for: .home) { HomeDashboardView() }
        case .hotels: tabScreen(for: .hotels) { HotelsHomeView() }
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

private struct IumrahLegacyPageRoute: Identifiable {
    let id = UUID()
    let tab: AppTab
    let bookingID: String?
}
private struct IumrahAdaptiveRootIdentity: Hashable {
    let bookingID: String?
    let owner: String?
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
        guard let scheme = url.scheme?.lowercased() else { return false }
        switch scheme {
        case "https": return url.host?.lowercased() == "iumrah.app"
        case "iumrah": return url.host?.lowercased() == "widget"
        case "iumrahapp": return url.host?.lowercased() == "hotel"
        default: return false
        }
    }
}
