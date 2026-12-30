import SwiftUI

struct HomeDashboardView: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var journey: JourneyStore
    @ObservedObject private var clientNotifications = ClientNotificationCenter.shared
    @State private var showZiyarats = false
    private struct SmartPresentation: Identifiable {
        let id = UUID()
        let draft: HomeSmartDraft?
        var initialPreferences: SmartConfiguratorPreferences? = nil
    }
    @State private var smartPresentation: SmartPresentation?
    @State private var showFlightsService = false
    @State private var showTransferService = false
    @State private var showAboutProject = false
    @State private var showGuidedFlightSelection = false
    @State private var focusJourneySearchRevision = 0
    @State private var journeySearchExpanded = true
    @StateObject private var publishedSelection = IumrahHomePublishedSelection()
    @State private var publishedSelectionError = false
    @State private var publishedDetail: LocalJourneyFlight?
    @State private var showPublishedHotels = false
    @State private var packageRefreshRevision = 0
    @State private var focusPackagesRevision = 0

    private var activeSession: StoredBookingSession? {
        guard let session = bookings.journeyOperationalSession,
              session.journeyCandidate.status.isActive,
              bookings.journeySessions(accountToken: account.bearerToken).contains(where: { $0.id == session.id }) else { return nil }
        return session
    }

    var body: some View {
        marketingHome
            .task(id: activeSession?.id) {
                // Do not compete with the first app frame. Booking refresh begins only
                // after Home is visibly mounted.
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled else { return }
                guard activeSession != nil else { return }
                await bookings.refreshAll()
            }
            .navigationDestination(isPresented: Binding(get: { smartPresentation != nil }, set: { if !$0 { smartPresentation = nil } })) {
                SmartConfiguratorFlow(resumeDraft: smartPresentation?.draft, initialPreferences: smartPresentation?.initialPreferences) { smartPresentation = nil }
            }
            .navigationDestination(isPresented: $showZiyarats) {
                ZiyaratJourneyView()
                    .environmentObject(settings)
                    .environmentObject(chrome)
            }
            .navigationDestination(isPresented: $showFlightsService) {
                IumrahFlightsView()
            }
            .navigationDestination(isPresented: $showTransferService) {
                IumrahTransferServiceView().toolbar(.hidden, for: .tabBar)
            }
            .navigationDestination(isPresented: $showGuidedFlightSelection) {
                IumrahGuidedFlightSelectionView().toolbar(.hidden, for: .tabBar)
            }
            .navigationDestination(isPresented: $showPublishedHotels) { NuiteeJourneyHotelsView().toolbar(.hidden, for: .tabBar) }
            .navigationDestination(item: $publishedDetail) { flight in
                IumrahHomePublishedFlightDetail(flight: flight, selection: publishedSelection).toolbar(.hidden, for: .tabBar)
            }
            .alert(dashboardCopy.t("Проверьте выбранные рейсы", "Check selected flights", "Tanlangan reyslarni tekshiring", "Танланган рейсларни текширинг"), isPresented: $publishedSelectionError) {
                Button(dashboardCopy.t("Понятно", "OK", "Tushunarli", "Тушунарли"), role: .cancel) { }
            } message: {
                Text(dashboardCopy.t("Проверьте даты, маршрут, класс и наличие опубликованного тарифа. Выберите совместимые рейсы.", "Check dates, route, cabin and published fare. Choose compatible flights.", "Sana, yo‘nalish, klass va tarifni tekshiring. Mos reyslarni tanlang.", "Сана, йўналиш, класс ва тарифни текширинг. Мос рейсларни танланг."))
            }
            .onChange(of: journey.trip) { _, next in publishedSelection.reconcile(next) }
            .onAppear { consumeSidebarActivity() }
            .onChange(of: chrome.sidebarActivityRoute) { _, _ in consumeSidebarActivity() }
            .onChange(of: chrome.currentTab) { _, _ in consumeSidebarActivity() }
            .navigationDestination(isPresented: $showAboutProject) {
                WhyIumrahView(onPrimary: { showAboutProject = false; journeySearchExpanded = true; focusJourneySearchRevision += 1 })
            }

    }

    private var marketingHome: some View {
        GeometryReader { viewport in
            let topInset = viewport.safeAreaInsets.top
            homeFeed(height: viewport.size.height, topInset: topInset)
                .overlay(alignment: .top) {
                    if topInset > 0 {
                        // Keep status items legible over both the story and the scrolling feed.
                        LinearGradient(stops: [
                            .init(color: Color.iumrahPageBackground.opacity(0.88), location: 0),
                            .init(color: Color.iumrahPageBackground.opacity(0.72), location: 0.61),
                            .init(color: .clear, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                        .frame(height: topInset + 8)
                        .offset(y: -topInset)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
        }
    }

    private func homeFeed(height: CGFloat, topInset: CGFloat) -> some View {
        ScrollViewReader { scrollProxy in
            IumrahRootScrollingPage(onRefresh: {
                packageRefreshRevision &+= 1
                await IumrahAllPublishedFlightStore.shared.load(force: true)
                await bookings.refreshAll()
                await clientNotifications.refresh(accountToken: account.bearerToken)
            }, helpContext: "home.default", scrollingRefresh: true,
               showsNavigationControls: false, fullBleedHeader: true, header: {
                HomeVideoCarousel(viewportHeight: height, topInset: topInset)
                IumrahHomeHeaderActions(
                    onHomeSelect: { journeySearchExpanded = true; focusJourneySearchRevision &+= 1 },
                    onFlightsSelect: openOfficialFlights,
                    onPackagesSelect: { focusPackagesRevision &+= 1 })
            }, content: {
                LazyVStack(spacing: IumrahDiscoveryLayout.sectionSpacing) {
                    IumrahHomeSearchForm(onSearch: { publishedSelection.clear(); showGuidedFlightSelection = true }, searchExpanded: $journeySearchExpanded, flightsSelected: publishedSelection.canContinue(journey.trip), onContinue: continuePublishedFlights)
                        .id("journey-search")
                    IumrahFamilyEntryCard()
                    HomeAvailablePackagesSection(refreshRevision: packageRefreshRevision, changeOrigin: {
                        journeySearchExpanded = true; focusJourneySearchRevision &+= 1
                    }, startSmart: startSmartForDuration).id("discovery-packages")
                    publishedFlightSection
                    IumrahHomeSectionHeader(title: IumrahServiceLabels.smart(settings.language), symbol: "sparkles")
                    IumrahHomeStorefrontShelf { SmartConfiguratorHomeCard(onOpen: startNewSmart) }
                    if let session = activeSession { activeBookingCard(session) }
                    if !clientNotifications.homeNotifications.isEmpty {
                        SystemNotificationsCarouselView(
                            notifications: Array(clientNotifications.homeNotifications.prefix(5)),
                            onOpen: { openSystemNotification($0) },
                            onDismiss: { dismissSystemNotification($0) }
                        )
                    }
                    dashboardPlanningSection.modifier(IumrahDashboardEntryMotion())
                    dashboardServicesSection.modifier(IumrahDashboardEntryMotion())
                    NavigationLink { IumrahAirportBoardScreen(initialAirport: journey.trip.originCode, initialDirection: .departure) } label: { Label(IumrahNavigationCopy.airport(settings.language), systemImage: "list.bullet.rectangle") }.buttonStyle(IumrahSecondaryButtonStyle())
                    HomeDestinationsSection()
                    homeIncludedServicesSection
                    HomeWhyAndPreferencesSection(showsWhy: false)
                    HomeRecentActivitySection(resumeSmart: { draft in
                        smartPresentation = SmartPresentation(draft: draft)
                    }, repeatFlight: { trip in
                        publishedSelection.clear()
                        journey.resetAfterTripChange()
                        journey.clearStagedUmrahFlights()
                        journey.trip = trip
                        journey.trip.saudiArrivalDate = nil
                        journey.packageFlightPath = .publishedDirect
                        showGuidedFlightSelection = true
                    }).id("home-recent-activity")
                    WhyIumrahCarousel(onPrimary: { focusJourneySearchRevision += 1; journeySearchExpanded = true })
                    IumrahHomeBrandFooter()
                        .padding(.horizontal, -IumrahDesign.pagePadding)
                }
                .padding(.horizontal, IumrahDesign.pagePadding)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            })
            .coordinateSpace(name: HomeVideoCarousel.feedSpace)
            .background(Color.iumrahPageBackground.ignoresSafeArea(edges: .bottom))
            .onAppear { consumeHeaderBuildRequest(); if chrome.homeActivityRequested { chrome.homeActivityRequested = false; scrollProxy.scrollTo("home-recent-activity", anchor: .top) } }
            .onChange(of: chrome.homeActivityRequested) { _, requested in
                guard requested else { return }; chrome.homeActivityRequested = false
                withAnimation(.easeInOut(duration: 0.28)) { scrollProxy.scrollTo("home-recent-activity", anchor: .top) }
            }
            .onChange(of: chrome.shouldOpenUmrahPlan) { _, _ in consumeHeaderBuildRequest() }
            .onChange(of: focusPackagesRevision) { _, _ in
                withAnimation(.easeInOut(duration: 0.28)) { scrollProxy.scrollTo("discovery-packages", anchor: .top) }
            }
            .onChange(of: focusJourneySearchRevision) { _, _ in
                withAnimation(.easeInOut(duration: 0.28)) {
                    scrollProxy.scrollTo("journey-search", anchor: .top)
                }
            }
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea(edges: .bottom))
    }


    private var dashboardCopy: IumrahDashboardCopy { .init(language: settings.language) }
    private var dashboardPlanningSection: some View {
        let c = dashboardCopy
        let category = c.t("Планирование", "Planning", "Rejalashtirish", "Режалаштириш")
        return VStack(alignment: .leading, spacing: 14) {
            IumrahHomeSectionHeader(title: c.t("Организуйте свою умру", "Plan your Umrah", "Umrangizni rejalashtiring", "Умрангизни режалаштиринг"), symbol: "calendar")
            IumrahHomeStorefrontShelf {
                Button {
                    journeySearchExpanded = true
                    focusJourneySearchRevision += 1
                } label: {
                    IumrahHomeStorefrontCard(image: "MakkahBackground", eyebrow: category, title: c.t("Ваша умра. Ваш выбор.", "Your Umrah. Your choice.", "Umrangiz. Tanlovingiz.", "Умрангиз. Танловингиз."), subtitle: c.t("Соберите индивидуальное путешествие для своей семьи.", "Build a private journey for your family.", "Oilangiz uchun individual safar tuzing.", "Оилангиз учун индивидуал сафар тузинг."))
                }.buttonStyle(IumrahDashboardPressStyle())
                    .accessibilityIdentifier("iumrah.home.planner.official")
                Button { chrome.openHotels(board: .flights) } label: {
                    IumrahHomeStorefrontCard(image: "IumrahConfiguratorHero", eyebrow: category, title: c.t("Ручной подбор", "Manual planner", "Qo‘lda tanlash", "Қўлда танлаш"), subtitle: c.t("Полная свобода выбора рейсов, отелей и услуг.", "Full control of flights, hotels and services.", "Reyslar, mehmonxonalar va xizmatlarni erkin tanlang.", "Рейслар, меҳмонхоналар ва хизматларни эркин танланг."))
                }.buttonStyle(IumrahDashboardPressStyle())
                    .accessibilityIdentifier("iumrah.home.planner.manual")
            }
        }.accessibilityIdentifier("iumrah.home.dashboard.planners")
    }

    private var dashboardServicesSection: some View {
        let c = dashboardCopy
        return VStack(alignment: .leading, spacing: 14) {
            IumrahHomeSectionHeader(title: c.t("Всё для вашего путешествия", "Everything for your journey", "Safaringiz uchun hamma narsa", "Сафарингиз учун ҳамма нарса"), symbol: "suitcase")
            IumrahHomeStorefrontShelf {
                Button { chrome.openHotels(board: .flights) } label: { storefrontService(.flights) }
                    .buttonStyle(IumrahDashboardPressStyle())
                Button { chrome.openHotels(board: .hotels) } label: { storefrontService(.hotels, image: "IumrahHotelsShowcaseHero") }
                    .buttonStyle(IumrahDashboardPressStyle())
                Button { chrome.openHotels(board: .transfer) } label: { storefrontService(.transfer) }
                    .buttonStyle(IumrahDashboardPressStyle())
                Button { chrome.openHotels(board: .guide) } label: { storefrontService(.guide, image: "IumrahCareTeamHero") }
                    .buttonStyle(IumrahDashboardPressStyle())
                Button { showZiyarats = true } label: { storefrontService(.ziyarat) }
                    .buttonStyle(IumrahDashboardPressStyle())
                NavigationLink { ESIMView() } label: {
                    IumrahHomeStorefrontCard(image: "IumrahESIMHomeCard", eyebrow: c.t("Связь", "Connectivity", "Aloqa", "Алоқа"), title: c.t("Мобильный интернет", "Mobile internet", "Mobil internet", "Мобил интернет"), subtitle: c.t("Оставайтесь на связи во время путешествия.", "Stay connected throughout your journey.", "Safar davomida aloqada qoling.", "Сафар давомида алоқада қолинг."))
                }.buttonStyle(IumrahDashboardPressStyle())
                NavigationLink { IumrahServicesView(initialService: .visa) } label: { storefrontService(.visa) }
                    .buttonStyle(IumrahDashboardPressStyle())
                NavigationLink { IumrahServicesView(initialService: .haramain) } label: { storefrontService(.haramain) }
                    .buttonStyle(IumrahDashboardPressStyle())
            }
        }.accessibilityIdentifier("iumrah.home.dashboard.services")
    }

    private func storefrontService(_ kind: IumrahServiceKind, image: String? = nil) -> some View {
        let copy = IumrahServicesCopy.content(kind, language: settings.language)
        return IumrahHomeStorefrontCard(image: image ?? kind.imageName, eyebrow: copy.category, title: copy.name, subtitle: copy.short, symbol: kind.icon)
            .accessibilityIdentifier("iumrah.home.service.\(kind.rawValue)")
    }
    // The list stays factual: each selected package defines its actual included
    // services. This block shows the service categories, not a fixed promise.
    private var homeIncludedServicesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            IumrahHomeSectionHeader(
                title: IumrahFlightCopy.text(settings.language,
                    "Что входит в пакет?", "What's in your package?",
                    "Paketda nimalar bor?", "Пакетда нималар бор?")
            )
            VStack(alignment: .leading, spacing: 13) {
                Text(IumrahFlightCopy.text(settings.language,
                    "Выбирайте услуги самостоятельно — итоговый состав и стоимость видны перед бронированием.",
                    "Choose your services. See the final inclusions and prices before booking.",
                    "Xizmatlarni o‘zingiz tanlang. Tarkib va narx bron qilishdan oldin ko‘rsatiladi.",
                    "Хизматларни ўзингиз танланг. Таркиб ва нарх брон қилишдан олдин кўрсатилади."))
                    .font(.subheadline).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach([IumrahServiceKind.visa, .flights, .hotels, .transfer, .guide, .ziyarat], id: \.self) { kind in
                            NavigationLink {
                                IumrahServicesView(initialService: kind)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: kind.icon)
                                        .font(.system(size: 17, weight: .medium))
                                        .frame(width: 25)
                                    Text(homeServiceName(kind))
                                        .font(.system(size: 13, weight: .semibold, design: .default))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .foregroundStyle(.primary)
                                .frame(minHeight: 54, alignment: .leading)
                                .padding(.horizontal, 10)
                                .background(Color.iumrahRaisedBackground,
                                            in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                NavigationLink {
                    IumrahServicesView()
                } label: {
                    Text(IumrahServicesCopy.seeAll(settings.language))
                }
                .buttonStyle(IumrahSecondaryButtonStyle())
            }
            .iumrahCard()
        }
        .accessibilityIdentifier("iumrah.home.package.inclusions")
    }

    private func homeServiceName(_ service: IumrahServiceKind) -> String {
        switch service {
        case .visa: return IumrahFlightCopy.text(settings.language, "Виза", "Visa", "Viza", "Виза")
        case .flights: return IumrahFlightCopy.text(settings.language, "Авиабилеты", "Flights", "Aviachiptalar", "Авиачипталар")
        case .hotels: return IumrahFlightCopy.text(settings.language, "Отели", "Hotels", "Mehmonxonalar", "Меҳмонхоналар")
        case .transfer: return IumrahFlightCopy.text(settings.language, "Трансфер", "Transfer", "Transfer", "Трансфер")
        case .guide: return IumrahFlightCopy.text(settings.language, "Личный гид", "Private guide", "Shaxsiy gid", "Шахсий гид")
        case .ziyarat: return IumrahFlightCopy.text(settings.language, "Зияраты", "Ziyarats", "Ziyoratlar", "Зиёратлар")
        default: return "iumrah"
        }
    }

    private var publishedFlightSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            IumrahAllPublishedFlightBoard(selection: publishedSelection, horizontal: true, direction: 0, onAllFlights: openOfficialFlights, onOpen: { publishedDetail = $0 })
            IumrahAllPublishedFlightBoard(selection: publishedSelection, horizontal: true, direction: 1, onAllFlights: openOfficialFlights, onOpen: { publishedDetail = $0 })
            if publishedSelection.canContinue(journey.trip) {
                Button(action: continuePublishedFlights) {
                    HStack(spacing: 10) {
                        Text(dashboardCopy.t("Продолжить к отелям", "Continue to hotels", "Mehmonxonalarga o‘tish", "Меҳмонхоналарга ўтиш"))
                            .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.85)
                    }
                }.buttonStyle(IumrahPrimaryButtonStyle())
                .accessibilityIdentifier("iumrah.home.continueToHotels")
            }
        }
    }

    private func openOfficialFlights() {
        // Keep Home's independent selection until the user edits the actual trip.
        // Use the same first step as the existing search, not a second catalogue page.
        journeySearchExpanded = false
        showGuidedFlightSelection = true
    }

    private func continuePublishedFlights() {
        guard publishedSelection.commit(journey) else { IumrahHaptics.error(); publishedSelectionError = true; return }
        showPublishedHotels = true
    }

    private func consumeSidebarActivity() {
        guard chrome.currentTab == .home, let route = chrome.sidebarActivityRoute else { return }
        chrome.sidebarActivityRoute = nil
        // Re-read the current owner-scoped snapshot; a stale route must not cross accounts.
        let activity = HomePersonalizationStore.shared.snapshot(owner: HomePersonalizationStore.owner(account))
        switch route {
        case .smart(let draft):
            guard activity.smart == draft else { return }
            smartPresentation = SmartPresentation(draft: draft)
        case .flight(let trip):
            guard activity.flightSearch == trip else { return }
            publishedSelection.clear()
            journey.resetAfterTripChange()
            journey.clearStagedUmrahFlights()
            journey.trip = trip
            journey.trip.saudiArrivalDate = nil
            journey.packageFlightPath = .publishedDirect
            showGuidedFlightSelection = true
        }
    }

    private func startNewSmart() {
        smartPresentation = SmartPresentation(draft: nil)
    }

    private func startSmartForDuration(_ duration: Int) {
        guard IumrahDiscoveryPolicy.durations.contains(duration) else { return }
        var preferences = SmartConfiguratorPreferences()
        preferences.origin = journey.trip.originCode
        preferences.airport = journey.trip.originAirport
        preferences.duration = duration
        preferences.scope = journey.trip.scope
        preferences.firstCity = journey.trip.arrivalAirport
        // Party and child ages are confirmed by the existing wizard; never infer ages.
        smartPresentation = SmartPresentation(draft: nil, initialPreferences: preferences)
    }

    private func consumeHeaderBuildRequest() {
        guard chrome.shouldOpenUmrahPlan, chrome.currentTab == .home else { return }
        chrome.shouldOpenUmrahPlan = false
        withAnimation(.easeInOut(duration: 0.28)) { journeySearchExpanded = true }
        focusJourneySearchRevision += 1
    }

    private func dismissSystemNotification(_ notification: ClientSystemNotification) {
        IumrahHaptics.selection()
        clientNotifications.dismissFromHome(notification)
    }

    private func openSystemNotification(_ notification: ClientSystemNotification) {
        IumrahHaptics.selection()
        Task { await clientNotifications.markOpened(notification, accountToken: account.bearerToken) }
        switch notification.destination {
        case "hotels": chrome.navigate(to: .hotels)
        case "bookings": chrome.navigate(to: .booking)
        case "care", "chat":
            if let id = notification.destinationBookingID {
                guard bookings.canUseCareChat(for: id) else { return }
                chrome.openChat(bookingID: bookings.careChatKey(for: id))
            } else { chrome.navigate(to: .care) }
        case "account": chrome.navigate(to: .account)
        case "prayer": chrome.openPrayerNotificationsDestination()
        case "flights", "documents", "route":
            guard let id = notification.destinationBookingID, bookings.canOpenBookingFromPush(id: id), bookings.selectJourneyBooking(id: id) else { return }
            if notification.destination == "flights" { chrome.openJourneyContext(.flights, bookingID: id) }
            else if notification.destination == "documents" { chrome.openJourneyContext(.documents, bookingID: id) }
            else { chrome.navigate(to: .booking) }
        case "booking":
            if let bookingID = notification.destinationBookingID, bookings.canOpenBookingFromPush(id: bookingID) {
                chrome.openBooking(id: bookingID)
            }
        default: chrome.navigate(to: .home)
        }
    }

    private func activeBookingCard(_ session: StoredBookingSession) -> some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(alignment: .center) {
                Label(L10n.text("home_hero_kicker", settings.language), systemImage: "moon.stars.fill")
                    .font(.caption.weight(.bold))
                    .tracking(0.7)
                    .foregroundStyle(Color.iumrahMuted)

                Spacer()

                IumrahIconBadge(
                    systemName: statusIcon(session.effectiveStatus),
                    role: IumrahBookingStatusVisual.role(for: session.effectiveStatus),
                    size: 36,
                    symbolSize: 15,
                    shape: .circle
                )
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.status(session.effectiveStatus, settings.language))
                    .font(IumrahType.display)

                    .foregroundStyle(Color.iumrahInk)

                if let travelerName = session.travelerName, !travelerName.isEmpty {
                    Text(travelerName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.iumrahMuted)
                }
            }

            Rectangle()
                .fill(Color.iumrahLine)
                .frame(height: 1)

            VStack(spacing: 12) {
                journeySummaryRow(
                    icon: "airplane",
                    title: L10n.text("route_label", settings.language),
                    value: "\(session.booking.route.originCode) → \(session.booking.route.outboundDestination)"
                )
                journeySummaryRow(
                    icon: "calendar",
                    title: L10n.text("detail_dates", settings.language),
                    value: "\(L10n.date(session.booking.input.startDate, settings.language)) – \(L10n.date(session.booking.input.endDate, settings.language))"
                )
                if !session.booking.hotelNames.makkah.isEmpty {
                    journeySummaryRow(
                        icon: "building.2.fill",
                        title: L10n.text("detail_hotel", settings.language),
                        value: session.booking.hotelNames.makkah
                    )
                }
            }

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.text("final_price", settings.language))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.iumrahMuted)
                    Text(money(session.booking.perPilgrimUsd))
                        .font(IumrahType.sectionTitle)
                        .foregroundStyle(Color.iumrahInk)
                }
                Spacer()
                if let pilgrimID = session.displayPilgrimID {
                    Text("ID \(pilgrimID)")
                        .font(.caption2.monospaced().weight(.semibold))
                        .foregroundStyle(Color.iumrahMuted)
                }
            }

            Button(L10n.text("open_booking", settings.language)) {
                chrome.openBooking(id: session.id)
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
        }
        .iumrahCard()
    }

    private func journeySummaryRow(icon: String, title: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IumrahIconBadge(systemName: icon, size: 34, symbolSize: 14, shape: .circle)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(Color.iumrahMuted)
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.iumrahInk)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
    }

    private enum HomeESIMCopyKey { case left, ready, assigned, activate, open, packageOnly, details }

    private func money(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.locale = Locale(identifier: settings.language.localeIdentifier)
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: amount)) ?? "$\(Int(amount.rounded()))"
    }
}

private struct IumrahHomeSearchForm: View {
    let onSearch: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var journey: JourneyStore
    @Binding var searchExpanded: Bool
    var flightsSelected: Bool
    var onContinue: () -> Void
    @State private var showingCalendar = false
    @State private var showingPassengers = false

    private func tr(_ ru: String, _ en: String, _ uz: String, _ uzCyrl: String) -> String {
        IumrahServiceLabels.text(settings.language, ru, en, uz, uzCyrl)
    }

    private var isValidSearch: Bool {
        journey.trip.canContinue &&
        journey.trip.departureDate >= Calendar.current.startOfDay(for: Date()) &&
        journey.trip.infants <= journey.trip.adults
    }

    var body: some View {
        IumrahGraphiteSearchSurface(isExpanded: $searchExpanded,
            summary: IumrahNavigationCopy.text(settings.language, "Параметры поездки", "Trip details",
                "Safar ma’lumotlari", "Сафар маълумотлари", "تفاصيل الرحلة", "Seyahat bilgileri", "Detail perjalanan", "Butiran perjalanan"),
            subtitle: tripSummary) {
            searchFields
        }
        .sheet(isPresented: $showingCalendar) {
            FlightDateCalendarView(
                trip: journey.trip,
                initialDeparture: journey.trip.departureDate,
                initialReturn: journey.trip.returnDate,
                publishedOnly: true,
                flexibilityDays: $journey.flightSearchFlexDays
            ) { selection in
                journey.resetAfterTripChange()
                journey.clearStagedUmrahFlights()
                journey.trip.departureDate = selection.departure
                journey.trip.returnDate = selection.returnDate
                journey.trip.flightTripType = .roundTrip
                journey.trip.flexibility = .exact
                // The calendar recommends dates, not tickets. The flight pair
                // must still be chosen explicitly in the next stage.
                journey.packageFlightPath = .publishedDirect
            }
            .environmentObject(settings)
            .modifier(IumrahJourneySheetStyle())
        }
        .sheet(isPresented: $showingPassengers) {
            IumrahHomeJourneyPassengersSheet(language: settings.language,
                                              initialAdults: journey.trip.adults,
                                              initialChildren: journey.trip.children,
                                              initialInfants: journey.trip.infants,
                                              initialCabin: journey.trip.effectiveFlightFilters.cabinClass) { adults, children, infants, cabin in
                guard (adults, children, infants, cabin) != (journey.trip.adults, journey.trip.children,
                                                           journey.trip.infants, journey.trip.effectiveFlightFilters.cabinClass) else { return }
                journey.resetAfterTripChange()
                journey.clearStagedUmrahFlights()
                journey.trip.adults = adults
                journey.trip.children = children
                journey.trip.infants = infants
                var filters = journey.trip.effectiveFlightFilters
                filters.cabinClass = cabin
                journey.trip.flightFilters = filters
            }
            .modifier(IumrahJourneySheetStyle())
        }
    }

    private var tripSummary: String {
        let format = Date.FormatStyle.dateTime.day().month(.abbreviated)
            .locale(Locale(identifier: settings.language.localeIdentifier))
        let dates = journey.trip.departureDate.formatted(format) + " – " + journey.trip.returnDate.formatted(format)
        return [journey.trip.originCode, dates, passengerSummary].joined(separator: " · ")
    }

    private var searchFields: some View {
        VStack(alignment: .leading, spacing: IumrahDiscoveryLayout.formSpacing) {
            VStack(alignment: .leading, spacing: 5) {
                AirportSelectorButton(airport: $journey.trip.originAirport,
                                      fallbackCode: $journey.trip.origin,
                                      cornerRadius: IumrahFoundation.Radius.control,
                                      monochrome: true, compact: true)
                    .iumrahDiscoveryFormRow()
            }

            VStack(alignment: .leading, spacing: 3) {
                fieldCaption(tr("Маршрут умры", "Your Umrah route", "Umra yo‘nalishi", "Умра йўналиши"))
                IumrahPillSelector(options: [
                    .init(.makkahOnly, tr("Только Мекка", "Makkah only", "Faqat Makka", "Фақат Макка")),
                    .init(.makkahAndMadinah, tr("Мекка + Медина", "Makkah + Madinah", "Makka + Madina", "Макка + Мадина"))
                ], selection: journey.trip.scope, onSelect: changeRoute, height: IumrahFoundation.Size.minimumTapTarget)
            }

            if journey.trip.scope == .makkahAndMadinah {
                fieldCaption(tr("Первый аэропорт прилёта", "First arrival airport", "Birinchi kelish aeroporti", "Биринчи келиш аэропорти"))
                IumrahPillSelector(options: [
                    .init(SaudiArrivalAirport.jeddah, tr("Джидда", "Jeddah", "Jidda", "Жидда")),
                    .init(SaudiArrivalAirport.madinah, tr("Медина", "Madinah", "Madina", "Мадина"))
                ], selection: journey.trip.arrivalAirport, onSelect: { airport in
                    guard journey.trip.arrivalAirport != airport else { return }
                    journey.resetAfterTripChange()
                    journey.clearStagedUmrahFlights()
                    journey.trip.arrivalAirport = airport
                    journey.trip.selectedReturnAirport = nil
                }, height: IumrahFoundation.Size.minimumTapTarget)
            }
            Button { showingCalendar = true } label: {
                let dateLayout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                dateLayout {
                    dateColumn(title: tr("Вылет", "Departure", "Uchish", "Учиш"), date: journey.trip.departureDate)
                    Image(systemName: typeSize.isAccessibilitySize ? "arrow.down" : "arrow.forward")
                        .foregroundStyle(Color.iumrahMuted)
                    dateColumn(title: tr("Обратно", "Return", "Qaytish", "Қайтиш"), date: journey.trip.returnDate)
                    Spacer(minLength: 0)
                    Image(systemName: "calendar")
                        .foregroundStyle(Color.iumrahInk)
                }
                .iumrahDiscoveryFormRow()

            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Выбрать даты поездки", "Choose travel dates", "Safar sanalarini tanlash", "Сафар саналарини танлаш"))

            Button { showingPassengers = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "person.2")
                        .foregroundStyle(Color.iumrahInk)
                    VStack(alignment: .leading, spacing: 3) {
                        fieldCaption(tr("Паломники", "Travelers", "Ziyoratchilar", "Зиёратчилар"))
                        Text(passengerSummary + " · " + cabinTitle(journey.trip.effectiveFlightFilters.cabinClass))
                            .font(IumrahType.cardTitle)
                            .foregroundStyle(Color.iumrahInk)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward")
                        .foregroundStyle(Color.iumrahMuted)
                }
                .iumrahDiscoveryFormRow()

            }
            .buttonStyle(.plain)

            Button(action: { if flightsSelected { onContinue() } else { searchExpanded = false; findFlights() } }) {
                Text(flightsSelected ? tr("Продолжить к отелям", "Continue to hotels", "Mehmonxonalarga o‘tish", "Меҳмонхоналарга ўтиш") : tr("Найти авиабилеты", "Find flights", "Reyslarni topish", "Рейсларни топиш"))
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(!isValidSearch)


        }

    }

    private func cabinTitle(_ cabin: FlightCabinClass) -> String {
        switch cabin {
        case .economy: return tr("Эконом", "Economy", "Ekonom", "Эконом")
        case .premiumEconomy: return tr("Премиум-эконом", "Premium economy", "Premium ekonom", "Премиум эконом")
        case .business: return tr("Бизнес", "Business", "Biznes", "Бизнес")
        case .first: return tr("Первый", "First", "Birinchi klass", "Биринчи класс")
        }
    }

    private func changeRoute(_ scope: JourneyScope) {
        guard journey.trip.scope != scope else { return }
        journey.resetAfterTripChange()
        journey.clearStagedUmrahFlights()
        journey.trip.scope = scope
        if scope == .makkahOnly {
            journey.trip.arrivalAirport = .jeddah
            journey.trip.selectedReturnAirport = .jeddah
        } else {
            journey.trip.selectedReturnAirport = nil
        }
    }

    private func dateColumn(title: String, date: Date) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldCaption(title)
            Text(date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: settings.language.localeIdentifier))))
                .font(IumrahType.bold(16, relativeTo: .headline))
                .foregroundStyle(Color.iumrahInk)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func fieldCaption(_ text: String) -> some View {
        Text(text)
            .font(IumrahType.regular(12, relativeTo: .caption))
            .foregroundStyle(Color.iumrahMuted)
    }

    private var passengerSummary: String {
        let count = journey.trip.travelerCount
        return IumrahNavigationCopy.text(settings.language, "\(count) чел.", count == 1 ? "1 traveler" : "\(count) travelers", "\(count) kishi", "\(count) киши", "عدد المسافرين \(count)", "\(count) yolcu", "\(count) penumpang", "\(count) penumpang")
    }

    private func findFlights() {
        guard isValidSearch else { IumrahHaptics.error(); return }
        // A new search invalidates the previous booking draft and staged fares.
        // We preserve the route, dates, party and hotel scope the traveler chose.
        journey.resetAfterTripChange()
        journey.clearStagedUmrahFlights()
        journey.trip.flightTripType = .roundTrip
        journey.trip.flexibility = .exact
        journey.packageFlightPath = .publishedDirect
        onSearch()
    }
}

private struct IumrahHomeJourneyPassengersSheet: View {
    @Environment(\.dismiss) private var dismiss
    let language: AppSettingsStore.Language
    let onSave: (Int, Int, Int, FlightCabinClass) -> Void
    @State private var adults: Int
    @State private var children: Int
    @State private var infants: Int
    @State private var cabin: FlightCabinClass

    init(language: AppSettingsStore.Language, initialAdults: Int, initialChildren: Int,
         initialInfants: Int, initialCabin: FlightCabinClass,
         onSave: @escaping (Int, Int, Int, FlightCabinClass) -> Void) {
        self.language = language
        self.onSave = onSave
        _adults = State(initialValue: initialAdults)
        _children = State(initialValue: initialChildren)
        _infants = State(initialValue: initialInfants)
        _cabin = State(initialValue: initialCabin)
    }

    private func tr(_ ru: String, _ en: String, _ uz: String, _ uzCyrl: String) -> String {
        switch language {
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return uzCyrl
        default: return en
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 15) {
                    IumrahPageHelpCard("home.passengers")
                    passengerRow(
                    title: tr("Взрослые", "Adults", "Kattalar", "Катталар"),
                    subtitle: tr("12 лет и старше", "Ages 12+", "12 yosh va yuqori", "12 ёшдан катта"),
                    value: adults, canDecrease: adults > max(1, infants), canIncrease: total < 9,
                    decrease: { adults -= 1 }, increase: { adults += 1 }
                )
                passengerRow(
                    title: tr("Дети", "Children", "Bolalar", "Болалар"),
                    subtitle: tr("2–11 лет", "Ages 2–11", "2–11 yosh", "2–11 ёш"),
                    value: children, canDecrease: children > 0, canIncrease: total < 9,
                    decrease: { children -= 1 }, increase: { children += 1 }
                )
                passengerRow(
                    title: tr("Младенцы", "Infants", "Chaqaloqlar", "Чақалоқлар"),
                    subtitle: tr("До 2 лет, не более одного на взрослого", "Under 2, at most one per adult",
                                 "2 yoshgacha, har kattaga bir nafar", "2 ёшгача, ҳар каттага бир нафар"),
                    value: infants, canDecrease: infants > 0, canIncrease: total < 9 && infants < adults,
                    decrease: { infants -= 1 }, increase: { infants += 1 }
                )
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("Класс перелёта", "Cabin class", "Parvoz klassi", "Парвоз класси"))
                        .font(IumrahType.bold(16, relativeTo: .headline))
                    Picker(tr("Класс перелёта", "Cabin class", "Parvoz klassi", "Парвоз класси"), selection: $cabin) {
                        Text(tr("Эконом", "Economy", "Ekonom", "Эконом")).tag(FlightCabinClass.economy)
                        Text(tr("Премиум", "Premium", "Premium", "Премиум")).tag(FlightCabinClass.premiumEconomy)
                        Text(tr("Бизнес", "Business", "Biznes", "Бизнес")).tag(FlightCabinClass.business)
                        Text(tr("Первый", "First", "Birinchi", "Биринчи")).tag(FlightCabinClass.first)
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                }
                .padding(16)
                .iumrahSurface()
                Text(tr("Максимум 9 путешественников в одном поиске.",
                        "Maximum 9 travelers per search.",
                        "Bir qidiruvda ko‘pi bilan 9 nafar yo‘lovchi.",
                        "Бир қидирувда кўпи билан 9 нафар йўловчи."))
                    .font(IumrahType.secondary)
                    .foregroundStyle(.secondary)
                }
                .padding(IumrahDesign.cardPadding)
            }
            .background(Color.iumrahPageBackground)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                    onSave(adults, children, infants, cabin)
                    dismiss()
                } label: {
                    Text(tr("Готово", "Done", "Tayyor", "Тайёр"))
                        .frame(maxWidth: .infinity)
                        .frame(height: IumrahDesign.controlHeight)
                }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.vertical, 12)
                .background(Color.iumrahPageBackground)
            }
            .navigationTitle(tr("Паломники", "Travelers", "Ziyoratchilar", "Зиёратчилар"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Закрыть", "Close", "Yopish", "Ёпиш")) { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private var total: Int { adults + children + infants }

    private func passengerRow(title: String, subtitle: String, value: Int,
                              canDecrease: Bool, canIncrease: Bool,
                              decrease: @escaping () -> Void, increase: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(IumrahType.bold(16, relativeTo: .headline))
                Text(subtitle).font(IumrahType.regular(12, relativeTo: .caption))
                    .foregroundStyle(Color.iumrahMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button(action: decrease) {
                Image(systemName: "minus")
                    .frame(width: 46, height: 46)
                    .background(Color.iumrahRaisedBackground, in: Circle())
            }
            .disabled(!canDecrease)
            .accessibilityLabel(tr("Уменьшить", "Decrease", "Kamaytirish", "Камайтириш") + " " + title)
            Text(String(value))
                .font(IumrahType.bold(17, relativeTo: .headline))
                .monospacedDigit()
                .frame(width: 30)
            Button(action: increase) {
                Image(systemName: "plus")
                    .frame(width: 46, height: 46)
                    .background(Color.iumrahRaisedBackground, in: Circle())
            }
            .disabled(!canIncrease)
            .accessibilityLabel(tr("Увеличить", "Increase", "Ko‘paytirish", "Кўпайтириш") + " " + title)
        }
        .buttonStyle(.plain)
        .padding(15)
        .iumrahSurface()
    }
}
