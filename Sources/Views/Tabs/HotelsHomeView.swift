import SwiftUI

/// The second tab keeps its original route so existing search and booking
/// links reach the right catalogue. Its public landing page is Packages.
struct HotelsHomeView: View {
    private enum Discovery: Int { case hotels, flights, weekends, transfer, summary, guide, packages, build }

    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var manual: IumrahManualJourneyStore
    @State private var browseTrip = TripDraft()
    @State private var requestedFlightDay: String?
    @State private var requestedSaudiAirport: String?
    @State private var openedManualFlight: LocalJourneyFlight?
    @State private var selectionMessage: String?
    @State private var pendingFlight: LocalJourneyFlight?
    @State private var noticeTask: Task<Void, Never>?
    @State private var noticeRevision = 0
    @State private var flightSearchRevision = 0
    @EnvironmentObject private var storefront: HotelStorefrontStore

    @EnvironmentObject private var journey: JourneyStore
    @StateObject private var packages = IumrahPackageCatalogModel()
    @StateObject private var savedHotelCatalog = NuiteeCatalogModel()
    @State private var mode: Discovery = .packages
    @State private var showFavorites = false
    @State private var configureExpanded = true
    @State private var showOfficialFlights = false
    @State private var showSmart = false
    @State private var smartPreferences: SmartConfiguratorPreferences?
    @State private var pendingPackage: String?
    @State private var hotelCity = "makkah"
    @State private var hotelName = ""
    @State private var hotelCheckin = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @State private var hotelNights = 7
    @State private var hotelRooms = 1
    @State private var hotelAdults = 2
    @State private var hotelChildren = 0
    @State private var childAges: [Int] = []
    @State private var hotelRequest: IumrahHotelTabSearch? = IumrahHotelTabSearch(
        city: "makkah", checkin: Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date(),
        nights: 7, adults: 2)
    @State private var hotelSearchRevision = 0
    @State private var guideRefreshRevision = 0
    @State private var showHotelResults = true
    @State private var searchExpanded = false
    @State private var flightDirection = 0
    @StateObject private var hotelCatalog = NuiteeCatalogModel()
    @StateObject private var flightCatalog = IumrahFlightBrowseModel()
    @State private var appliedHotelName = ""
    @State private var manualQuoteRequired = false
    @State private var familyJourney: JourneyStore?
    @State private var showFamilyJourney = false

    @State private var flightDestination: SaudiArrivalAirport = .jeddah
    @State private var flightDeparture = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @State private var flightReturn = Calendar.current.date(byAdding: .day, value: 21, to: Date()) ?? Date()
    @State private var flightAdults = 2
    @State private var flightCabin: FlightCabinClass = .economy
    @State private var weekendDate = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @State private var weekendNights = 3
    @State private var selectedLegacyPackage: StorefrontFlightPackagePreview?

    private var matchingPairID: String? {
        let other = flightDirection == 0 ? manual.inbound : manual.outbound
        return other?.publishedIsPair == true ? other?.publishedID : nil
    }

    private var activeControl: IumrahDiscoveryAction {
        switch mode {
        case .build: return .build
        case .packages: return .packages
        case .hotels: return .hotels
        case .flights, .weekends: return .flights
        case .transfer: return .transfer
        case .guide: return .guide
        case .summary: return .summary
        }
    }

    private var helpContext: String {
        switch mode {
        case .build: return "discovery.build"
        case .packages: return "discovery.packages"
        case .guide, .summary: return "review.local"
        case .transfer: return "transfer.default"
        case .hotels: return manualQuoteRequired ? "discovery.family" : "discovery.hotels"
        case .weekends: return "discovery.weekends"
        case .flights: return "discovery.flights"
        }
    }

    private func openOfficialConfigurator() {
        noticeTask?.cancel()
        selectionMessage = nil
        pendingPackage = nil
        configureExpanded = true
        mode = .build
    }

    var body: some View {
        ScrollViewReader { proxy in
            catalogue
                .onChange(of: chrome.currentTab) { _, tab in
                    // Restore access to the controls on a handoff from another tab.
                    // A local tap on a visible capsule must never move the page.
                    if tab == .hotels, let next = chrome.requestedHotelsBoard,
                       next != .packages || mode != .packages {
                        proxy.scrollTo("discovery-actions")
                    }
                }
        }
        .sheet(isPresented: $chrome.showsFamilyPackages) {
            FamilySavedPackagesView()
        }
        .navigationDestination(isPresented: $showOfficialFlights) {
            IumrahGuidedFlightSelectionView().toolbar(.hidden, for: .tabBar)
        }
        .navigationDestination(isPresented: $showFavorites) {
            ScrollView {
                NuiteeHotelsCatalogView(refreshSignal: 0, searchOverride: hotelRequest,
                                        model: savedHotelCatalog, favoritesOnly: true)
                    .padding(.horizontal, IumrahDesign.pagePadding)
            }
            .navigationTitle(copy("Избранные отели", "Saved hotels", "Saqlangan mehmonxonalar", "Сақланган меҳмонхоналар"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
        }
        .navigationDestination(isPresented: $showSmart) {
            SmartConfiguratorFlow(initialPreferences: smartPreferences) { showSmart = false }
        }
        .task(id: pendingPackage) {
            guard let id = pendingPackage else { return }
            let preview = await storefront.packagePreview(id: id)
            guard !Task.isCancelled, pendingPackage == id, mode == .packages else { return }
            pendingPackage = nil
            if let preview { selectedLegacyPackage = preview } else { packageUnavailable() }
        }
    }

    private var catalogue: some View {
        IumrahNativeTabPage(.packages, onRefresh: refreshSearch, helpContext: helpContext, header: {
            IumrahDiscoveryControls(selection: activeControl, build: openOfficialConfigurator,
                                     openFavorites: { showFavorites = true })
                .id("discovery-actions")
        }, content: {
            LazyVStack(alignment: .leading, spacing: 0) {
                if mode == .build {
                    IumrahHomeSearchForm(onSearch: { showOfficialFlights = true },
                                         searchExpanded: $configureExpanded)
                        .padding(.horizontal, IumrahDesign.pagePadding)
                        .accessibilityIdentifier("iumrah.packages.official")
                } else if mode == .packages {
                    // A hotel handoff must never start a package load on first appearance.
                    if chrome.requestedHotelsBoard == nil || chrome.requestedHotelsBoard == .packages {
                        FamilyPackageCatalogButton()
                            .padding(.horizontal, IumrahDesign.pagePadding)
                        IumrahPackageCatalog(model: packages, open: openOffer, startSmart: startSmart)
                            .padding(.horizontal, IumrahDesign.pagePadding)
                    }
                } else if mode == .guide {
                    IumrahManualGuideCatalog().id(guideRefreshRevision)
                } else if mode == .transfer {
                    IumrahManualTransferCatalog()
                } else if mode == .summary {
                    IumrahManualPackageView()
                } else {
                    IumrahGraphiteSearchSurface(
                        isExpanded: $searchExpanded,
                        summary: searchSummary,
                        subtitle: searchSubtitle
                    ) {
                        VStack(alignment: .leading, spacing: 8) {
                            switch mode {
                            case .hotels: hotelFields
                            case .flights: flightFields
                            case .weekends: weekendFields
                            case .transfer, .summary, .guide, .packages, .build: EmptyView()
                            }
                            searchAction
                        }
                    }
                    .padding(.horizontal, IumrahDesign.pagePadding)
                    .padding(.bottom, 20)

                    if mode == .hotels && (!manual.routeConfigured || manual.scope == .makkahAndMadinah) {
                        IumrahHotelCitySelector(city: $hotelCity)
                            .padding(.horizontal, IumrahDesign.pagePadding)
                            .padding(.bottom, 16)
                    }
                    if mode == .flights || mode == .weekends {
                        Picker(copy("Направление", "Direction", "Yo‘nalish", "Йўналиш"), selection: $flightDirection) {
                            Text(copy("Туда", "Outbound", "Borish", "Бориш")).tag(0)
                            Text(copy("Обратно", "Return", "Qaytish", "Қайтиш")).tag(1)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, IumrahDesign.pagePadding)
                        .padding(.bottom, 16)
                    }

                    if mode == .hotels && showHotelResults {
                        if manualQuoteRequired { manualHotelQuote }
                        NuiteeHotelsCatalogView(
                            refreshSignal: hotelSearchRevision,
                            initialHotelQuery: appliedHotelName,
                            searchOverride: hotelRequest,
                            showsSearchControls: false, model: hotelCatalog, onManualRoom: manualQuoteRequired ? nil : { room in
                                guard manual.select(room) else { return }
                                showNotice(copy("Отель добавлен в ваш пакет", "Hotel added to your package", "Mehmonxona paketingizga qo‘shildi", "Меҳмонхона пакетингизга қўшилди"))
                                IumrahHaptics.success()
                            }
                        ).padding(.horizontal, IumrahDesign.pagePadding)
                    } else if mode == .hotels {
                        discoveryPrompt(
                            icon: "building.2.crop.circle",
                            title: copy("Ваш отель в Саудовской Аравии", "Find your Saudi stay", "Saudiya mehmonxonangiz", "Саудия меҳмонхонангиз"),
                            detail: copy("Выберите город, даты, состав гостей и нажмите «Найти отели».",
                                         "Choose a city, dates and guests.",
                                         "Shahar, sana va mehmonlarni tanlang.",
                                         "Шаҳар, сана ва меҳмонларни танланг.")
                        )
                    } else {
                        if mode == .flights {
                            IumrahPublishedFlightCarousel(trip: browseTrip, direction: flightDirection,
                                selected: flightDirection == 0 ? manual.outbound : manual.inbound,
                                other: flightDirection == 0 ? manual.inbound : manual.outbound,
                                onSelect: { flight in
                                    _ = addManualFlight(flight)
                                }, onOpen: { openedManualFlight = $0 })
                                .padding(.horizontal, IumrahDesign.pagePadding)
                                .padding(.bottom, 20)
                        }
                        IumrahFlightBrowseCatalog(direction: flightDirection, refreshSignal: flightSearchRevision, model: flightCatalog,
                            tripOverride: browseTrip, requestedDay: requestedFlightDay, requestedSaudiAirport: requestedSaudiAirport,
                            selectedID: pendingFlight?.id ?? (flightDirection == 0 ? manual.outbound?.id : manual.inbound?.id),
                            pairedContextID: matchingPairID,
                            onAdd: { flight in
                                IumrahHaptics.selection()
                                withAnimation(.easeInOut(duration: 0.2)) { pendingFlight = pendingFlight?.id == flight.id ? nil : flight }
                            }, onSelectionContextChange: { pendingFlight = nil }) { flight in
                            openedManualFlight = flight
                        }
                        .padding(.horizontal, IumrahDesign.pagePadding)
                        .tint(Color.primary)
                    }
                }
            }
            .padding(.bottom, 24)
        })
        .background(Color.iumrahPageBackground.ignoresSafeArea(edges: .bottom))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if (mode == .flights || mode == .weekends) && openedManualFlight == nil {
                if pendingFlight != nil || manual.componentCount > 0 { IumrahDiscoveryFooter { flightConfirmationBar } }
            } else if mode == .hotels && manual.componentCount > 0 {
                IumrahDiscoveryFooter {
                    Button(copy("Мой пакет", "My package", "Mening paketim", "Менинг пакетим")) { chrome.openHotels(board: .summary) }
                        .buttonStyle(IumrahPrimaryButtonStyle())
                }
            }
        }
        .overlay(alignment: .top) {
            if let selectionMessage {
                HStack(spacing: 10) {
                    if #available(iOS 18.0, *) {
                        Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
                            .symbolEffect(.bounce, value: noticeRevision)
                    } else { Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green) }
                    Text(selectionMessage).font(.subheadline.weight(.semibold))
                }.padding(14).background(Color.iumrahCardBackground, in: Capsule())
                    .padding(.top, 12).padding(.horizontal, 16)
                    .transition(.move(edge: .top).combined(with: .opacity)).allowsHitTesting(false)
            }
        }
        .navigationDestination(isPresented: $showFamilyJourney) {
            if let familyJourney { IumrahGuidedFlightSelectionView().environmentObject(familyJourney) }
        }
        .navigationDestination(item: $openedManualFlight) { flight in
            IumrahManualFlightDetail(flight: flight, onConfirm: { addManualFlight(flight) }).toolbar(.hidden, for: .tabBar)
        }
        .navigationDestination(item: $selectedLegacyPackage) { package in
            StorefrontUmrahPackageDetailView(preview: package).toolbar(.hidden, for: .tabBar)
        }
        .onAppear {
            applyRequestedBoard()
            applyRequestedHotelSearch(chrome.requestedHotelTabSearch)
            openRequestedPackage(chrome.requestedPackageID)
        }
        .onChange(of: chrome.requestedHotelsBoard) { _, _ in applyRequestedBoard() }
        .onChange(of: chrome.manualBoardRevision) { _, _ in applyRequestedBoard() }
        .onChange(of: manual.scope) { _, scope in
            pendingFlight = nil
            if scope == .makkahOnly {
                flightDestination = .jeddah
                requestedSaudiAirport = "JED"
                if mode == .hotels && hotelCity != "makkah" { hotelCity = "makkah" }
            }
            if scope == .makkahAndMadinah { requestedSaudiAirport = nil }
            browseTrip.scope = scope
        }
        .onChange(of: mode) { _, _ in pendingFlight = nil }
        .onChange(of: flightSearchRevision) { _, _ in pendingFlight = nil }
        .onChange(of: chrome.requestedHotelTabSearch) { _, value in applyRequestedHotelSearch(value) }
        .onChange(of: chrome.requestedPackageID) { _, value in openRequestedPackage(value) }
        .onChange(of: hotelCity) { _, city in
            guard hotelRequest?.city != city else { return }
            let applied = hotelRequest
            if manualQuoteRequired {
                hotelRequest = roomSearch(city: city, checkin: applied?.checkin ?? hotelCheckin, nights: applied?.nights ?? hotelNights)
            } else if let window = manual.expectedWindow(city) {
                hotelCheckin = window.checkIn; hotelNights = window.nights
                hotelAdults = manual.adults
                hotelRequest = IumrahHotelTabSearch(city: city, checkin: window.checkIn, nights: window.nights, adults: manual.firstRoomAdults)
            } else {
                hotelRequest = IumrahHotelTabSearch(city: city,
                    checkin: applied?.checkin ?? hotelCheckin,
                    nights: applied?.nights ?? hotelNights, adults: applied?.adults ?? hotelAdults)
            }
        }
        .onChange(of: hotelChildren) { _, count in
            if count > childAges.count { childAges += Array(repeating: 6, count: count - childAges.count) }
            if count < childAges.count { childAges = Array(childAges.prefix(count)) }
        }
        .onChange(of: flightDirection) { _, _ in
            pendingFlight = nil
            flightDestination = SaudiArrivalAirport(rawValue: flightDirection == 0 ? manual.plannedTrip.outboundDestinationCode : manual.plannedTrip.returnOriginCode) ?? .jeddah
            if requestedFlightDay != nil { requestedSaudiAirport = flightDestination.rawValue; updateRequestedFlightDay(); flightSearchRevision += 1 }
        }
        .onChange(of: flightDeparture) { _, date in
            if flightReturn <= date {
                flightReturn = Calendar.current.date(byAdding: .day, value: 7, to: date) ?? date
            }
        }
    }

    private var searchSummary: String {
        if mode == .hotels {
            let city = NuiteeCity(rawValue: hotelRequest?.city ?? hotelCity)?.title(settings.language) ?? hotelCity
            return appliedHotelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? city : appliedHotelName + " · " + city
        }
        return flightDirection == 0 ? "\(browseTrip.originCode) → \(browseTrip.outboundDestinationCode)" : "\(browseTrip.returnOriginCode) → \(browseTrip.originCode)"
    }

    private var searchSubtitle: String {
        if mode == .hotels {
            let guests = (hotelRequest?.adults ?? hotelAdults) + (hotelRequest?.childrenAges.count ?? hotelChildren)
            return "\((hotelRequest?.checkin ?? hotelCheckin).formatted(date: .abbreviated, time: .omitted)) · \(hotelRequest?.nights ?? hotelNights) " + copy("ночей", "nights", "tun", "тун") + " · \(guests) " + copy("гостей", "guests", "mehmon", "меҳмон")
        }
        return browseTrip.departureDate.formatted(date: .abbreviated, time: .omitted) + " — " + browseTrip.returnDate.formatted(date: .abbreviated, time: .omitted) + " · \(browseTrip.travelerCount) " + copy("пасс.", "travelers", "yo‘lovchi", "йўловчи")
    }

    private var hotelFields: some View {
        VStack(alignment: .leading, spacing: IumrahDiscoveryLayout.formSpacing) {
            VStack(alignment: .leading, spacing: 4) {
                fieldLabel(copy("Название отеля (необязательно)", "Hotel name (optional)", "Mehmonxona nomi", "Меҳмонхона номи"))
                TextField(copy("Например, Hilton", "For example, Hilton", "Masalan, Hilton", "Масалан, Hilton"), text: $hotelName)
                    .textInputAutocapitalization(.words)
                    .iumrahField(.search)
            }
            DatePicker(copy("Заселение", "Check-in", "Kirish", "Кириш"), selection: $hotelCheckin, in: Date()..., displayedComponents: .date).iumrahDiscoveryFormRow()
            Stepper(value: $hotelNights, in: 1...28) {
                Label("\(hotelNights) " + copy("ночей", "nights", "tun", "тун"), systemImage: "moon")
            }.iumrahDiscoveryFormRow()
            Stepper(value: $hotelRooms, in: 1...4) {
                Label("\(hotelRooms) " + copy("номеров", "rooms", "xona", "хона"), systemImage: "door.left.hand.closed")
            }.iumrahDiscoveryFormRow()
            Stepper(value: $hotelAdults, in: 1...12) {
                Label("\(hotelAdults) " + copy("взрослых", "adults", "kattalar", "катталар"), systemImage: "person.2")
            }.iumrahDiscoveryFormRow()
            Stepper(value: $hotelChildren, in: 0...4) {
                Label("\(hotelChildren) " + copy("детей", "children", "bola", "бола"), systemImage: "figure.child")
            }.iumrahDiscoveryFormRow()
            ForEach(childAges.indices, id: \.self) { index in
                Stepper(value: $childAges[index], in: 0...17) {
                    Text(copy("Ребёнок", "Child", "Bola", "Бола") + " \(index + 1): \(childAges[index])")
                        .font(.subheadline)
                }.iumrahDiscoveryFormRow()
            }
            if hotelRooms > 1 || hotelChildren > 0 || hotelAdults > 5 {
                Label(copy("Для семьи покажем цену первого номера. Остальные номера можно выбрать в конфигураторе.",
                           "Multiple rooms or children require a separately verified quote.",
                           "Ko‘p xona yoki bolalar uchun narx alohida tasdiqlanishi kerak.",
                           "Кўп хона ёки болалар учун нарх алоҳида тасдиқланиши керак."), systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var flightFields: some View {
        VStack(alignment: .leading, spacing: IumrahDiscoveryLayout.formSpacing) {
            AirportSelectorButton(airport: $browseTrip.originAirport, fallbackCode: $browseTrip.origin, monochrome: true, compact: true)
                .tint(.primary).iumrahDiscoveryFormRow()
            IumrahManualScopePicker()
            VStack(alignment: .leading, spacing: 4) {
                fieldLabel(flightDirection == 0 ? copy("Аэропорт прилёта", "Arrival airport", "Kelish aeroporti", "Келиш аэропорти") : copy("Аэропорт вылета из Саудии", "Saudi departure airport", "Saudiya jo‘nash aeroporti", "Саудия жўнаш аэропорти"))
                Picker("Arrival", selection: $flightDestination) {
                    Text(copy("Джидда", "Jeddah", "Jidda", "Жидда")).tag(SaudiArrivalAirport.jeddah)
                    if manual.scope == .makkahAndMadinah { Text(copy("Медина", "Madinah", "Madina", "Мадина")).tag(SaudiArrivalAirport.madinah) }
                }
                .pickerStyle(.segmented)
            }
            DatePicker(copy("Туда", "Departure", "Ketish", "Кетиш"), selection: $flightDeparture, in: Date()..., displayedComponents: .date).iumrahDiscoveryFormRow()
            DatePicker(copy("Обратно", "Return", "Qaytish", "Қайтиш"), selection: $flightReturn, in: flightDeparture..., displayedComponents: .date).iumrahDiscoveryFormRow()
            travelerControls
            Picker(copy("Класс", "Cabin", "Klass", "Класс"), selection: $flightCabin) {
                Text(copy("Эконом", "Economy", "Ekonom", "Эконом")).tag(FlightCabinClass.economy)
                Text(copy("Премиум", "Premium", "Premium", "Премиум")).tag(FlightCabinClass.premiumEconomy)
                Text(copy("Бизнес", "Business", "Biznes", "Бизнес")).tag(FlightCabinClass.business)
                Text(copy("Первый", "First", "Birinchi", "Биринчи")).tag(FlightCabinClass.first)
            }
            .pickerStyle(.menu).tint(.primary).iumrahDiscoveryFormRow()
        }
    }

    private var weekendFields: some View {
        VStack(alignment: .leading, spacing: IumrahDiscoveryLayout.formSpacing) {
            AirportSelectorButton(airport: $browseTrip.originAirport, fallbackCode: $browseTrip.origin, monochrome: true, compact: true).iumrahDiscoveryFormRow()
            DatePicker(copy("Дата начала", "Start date", "Boshlanish", "Бошланиш"), selection: $weekendDate, in: Date()..., displayedComponents: .date).iumrahDiscoveryFormRow()
            Stepper(value: $weekendNights, in: 2...4) {
                Label("\(weekendNights) " + copy("ночей", "nights", "tun", "тун"), systemImage: "moon.stars")
            }.iumrahDiscoveryFormRow()
            travelerControls
            Text(copy("Вылет и возвращение будут проверены по наличию рейсов. Цены не гарантированы до подтверждения тарифа.",
                      "Flights and fares are subject to live availability and confirmation.",
                      "Reyslar va narxlar tasdiqlanishi kerak.",
                      "Рейслар ва нархлар тасдиқланиши керак."))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var travelerControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            Stepper(value: $flightAdults, in: 1...6) {
                Label("\(flightAdults) " + copy("взрослых", "adults", "kattalar", "катталар"), systemImage: "person.2")
            }.iumrahDiscoveryFormRow()
            Text(copy("Дети и несколько номеров — в пошаговом режиме.", "Children and multiple rooms: guided mode.", "Bolalar va bir nechta xona — bosqichma-bosqich rejimda.", "Болалар ва бир нечта хона — босқичма-босқич режимда.")).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var searchAction: some View {
        Button(action: search) {
            Text(mode == .hotels
                ? copy("Найти отели", "Search hotels", "Mehmonxona qidirish", "Меҳмонхона қидириш")
                : copy("Найти авиабилеты", "Search flights", "Reyslarni qidirish", "Рейсларни қидириш"))
        }
        .buttonStyle(IumrahPrimaryButtonStyle())
        .accessibilityIdentifier("discovery.search.\(mode.rawValue)")
    }

    // The legacy manual basket supports one adult-only room per city. Families
    // use the same full catalogue and the existing multi-room journey, not a second list.
    private func roomSearch(city: String, checkin: Date, nights: Int) -> IumrahHotelTabSearch {
        let count = max(1, min(hotelAdults, max(hotelRooms, ConfiguratorRepricingPolicy.minimumRooms(hotelAdults))))
        let adults = (hotelAdults + count - 1) / count
        let children = childAges.enumerated().filter { $0.offset % count == 0 }.map(\.element)
        return IumrahHotelTabSearch(city: city, checkin: checkin, nights: nights, adults: adults, childrenAges: children)
    }

    private var manualHotelQuote: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(copy("Цена за первый номер", "Price for the first room", "Birinchi xona narxi", "Биринчи хона нархи")).font(.headline)
            Text(copy("Для всей семьи выберите номера в общем конфигураторе. Цены здесь относятся к составу первого номера.", "Choose rooms for the whole family in the trip builder. Prices here are for the first room.", "Barcha oila uchun xonalarni safar konstruktorida tanlang.", "Барча оила учун хоналарни сафар конструкторида танланг.")).font(.caption).foregroundStyle(.secondary)
            Button {
                let store = JourneyStore()
                var draft = manual.plannedTrip
                draft.adults = hotelAdults
                draft.children = childAges.filter { $0 >= 2 }.count
                draft.infants = childAges.filter { $0 < 2 }.count
                draft.rooms = min(hotelAdults, max(hotelRooms, ConfiguratorRepricingPolicy.minimumRooms(hotelAdults)))
                if !manual.routeConfigured {
                    draft.departureDate = hotelCheckin
                    draft.returnDate = Calendar.current.date(byAdding: .day, value: max(hotelNights, 2), to: hotelCheckin) ?? hotelCheckin
                }
                store.trip = draft
                store.tripSummaryChildAges = childAges
                familyJourney = store
                showFamilyJourney = true
            } label: {
                Text(copy("Настроить путешествие", "Build your trip", "Safarni sozlash", "Сафарни созлаш"))
            }.buttonStyle(IumrahPrimaryButtonStyle())
        }
        .padding(IumrahDesign.cardPadding)
        .iumrahSurface()
        .padding(.horizontal, IumrahDesign.pagePadding)
    }

    private func discoveryPrompt(icon: String, title: String, detail: String) -> some View {
        IumrahDiscoveryStatus(kind: .empty, title: title, detail: detail, symbol: icon)
            .padding(.horizontal, IumrahDesign.pagePadding)
    }

    private func fieldTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 22, weight: .bold))
    }
    private func fieldLabel(_ label: String) -> some View {
        Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
    }

    private func search() {
        IumrahHaptics.selection()
        pendingFlight = nil
        withAnimation(.easeInOut(duration: 0.22)) { searchExpanded = false }
        appliedHotelName = hotelName
        if mode == .hotels {
            manualQuoteRequired = hotelRooms > ConfiguratorRepricingPolicy.minimumRooms(hotelAdults) || hotelChildren > 0 || hotelAdults > 6
            if !manualQuoteRequired { manual.adults = hotelAdults }
            hotelRequest = roomSearch(city: hotelCity, checkin: hotelCheckin, nights: hotelNights)
            showHotelResults = true
            return
        }
        guard mode == .flights || mode == .weekends else { return }
        manual.adults = flightAdults
        manual.routeConfigured = true
        manual.plannedOrigin = browseTrip.originCode
        manual.plannedDeparture = mode == .weekends ? weekendDate : flightDeparture
        manual.plannedReturn = mode == .weekends ? (Calendar.current.date(byAdding: .day, value: weekendNights, to: weekendDate) ?? weekendDate) : flightReturn
        if manual.scope == .makkahOnly { flightDestination = .jeddah }
        if flightDirection == 0 { manual.plannedArrival = flightDestination }
        browseTrip.scope = manual.scope; browseTrip.arrivalAirport = manual.plannedArrival
        manual.cabin = mode == .weekends ? .economy : flightCabin
        browseTrip.adults = manual.adults
        browseTrip.children = 0; browseTrip.infants = 0
        browseTrip.departureDate = mode == .weekends ? weekendDate : flightDeparture
        browseTrip.returnDate = mode == .weekends ? (Calendar.current.date(byAdding: .day, value: weekendNights, to: weekendDate) ?? weekendDate) : flightReturn
        var filters = browseTrip.effectiveFlightFilters; filters.cabinClass = manual.cabin; browseTrip.flightFilters = filters
        requestedSaudiAirport = flightDestination.rawValue
        updateRequestedFlightDay()
        flightSearchRevision += 1
    }

    private func updateRequestedFlightDay() {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        requestedFlightDay = f.string(from: flightDirection == 0 ? browseTrip.departureDate : browseTrip.returnDate)
    }

    @ViewBuilder private var flightConfirmationBar: some View {
        if let flight = pendingFlight {
            Button(copy("Добавить рейс в мой пакет", "Add flight to my package", "Reysni paketimga qo‘shish", "Рейсни пакетимга қўшиш")) { addManualFlight(flight) }
                .buttonStyle(IumrahPrimaryButtonStyle())
        } else if flightDirection == 0 && manual.outbound != nil && manual.inbound == nil {
            Button(copy("Выбрать обратный рейс", "Choose return flight", "Qaytish reysini tanlash", "Қайтиш рейсини танлаш")) {
                IumrahHaptics.selection()
                browseTrip = manual.plannedTrip
                withAnimation { flightDirection = 1; searchExpanded = false }
                requestedSaudiAirport = manual.plannedTrip.returnOriginCode
                updateRequestedFlightDay(); flightSearchRevision += 1
            }.buttonStyle(IumrahPrimaryButtonStyle())
        } else if manual.componentCount > 0 {
            Button(copy("Перейти в мой пакет", "Open my package", "Paketimni ochish", "Пакетимни очиш")) { chrome.openHotels(board: .summary) }
                .buttonStyle(IumrahPrimaryButtonStyle())
        }
    }

    @discardableResult private func addManualFlight(_ flight: LocalJourneyFlight) -> Bool {
        if flight.publishedID != nil {
            let isOutbound = flight.origin == browseTrip.originCode
            if isOutbound, let other = manual.inbound, other.publishedID != nil,
               !IumrahPublishedCarouselCatalog.compatible(flight, other, scope: manual.scope) {
                manual.inbound = nil
            } else if !isOutbound, let other = manual.outbound, other.publishedID != nil,
                      !IumrahPublishedCarouselCatalog.compatible(other, flight, scope: manual.scope) {
                IumrahHaptics.error(); return false
            }
        }
        guard manual.select(flight) else { IumrahHaptics.error(); return false }
        flightDeparture = manual.plannedDeparture; flightReturn = manual.plannedReturn
        browseTrip.departureDate = manual.plannedDeparture; browseTrip.returnDate = manual.plannedReturn
        pendingFlight = nil
        showNotice(copy("Рейс добавлен в ваш пакет", "Flight added to your package", "Reys paketingizga qo‘shildi", "Рейс пакетингизга қўшилди"))
        IumrahHaptics.success()
        return true
    }

    private func showNotice(_ message: String) {
        noticeTask?.cancel()
        withAnimation(.spring(response: 0.3)) { selectionMessage = message }
        noticeTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .milliseconds(120))
                noticeRevision += 1
                try await Task.sleep(for: .seconds(2.2))
            } catch { return }
            withAnimation(.easeOut(duration: 0.2)) { selectionMessage = nil }
        }
    }

    private func refreshSearch() async {
        guard mode != .build else { return }
        searchExpanded = false
        if mode == .packages {
            await packages.load(origin: journey.trip.originCode, force: true)
            return
        }
        if mode == .guide { guideRefreshRevision += 1; return }
        if mode == .flights || mode == .weekends { flightSearchRevision += 1; return }
        guard mode == .hotels else { return }
        if mode == .hotels && showHotelResults {
            if let request = hotelRequest {
                await hotelCatalog.reload(city: request.city == "madinah" ? .madinah : .makkah,
                    checkin: request.checkin,
                    checkout: Calendar.current.date(byAdding: .day, value: request.nights, to: request.checkin) ?? request.checkin,
                    adults: request.adults, childrenAges: request.childrenAges, forceRefresh: true)
            }
        }
    }

    private func applyRequestedBoard() {
        guard let requested = chrome.requestedHotelsBoard else { return }
        noticeTask?.cancel(); selectionMessage = nil; pendingFlight = nil
        if mode != .packages || requested != .packages {
            showFavorites = false
            showOfficialFlights = false
            openedManualFlight = nil
            showFamilyJourney = false
            showSmart = false
            selectedLegacyPackage = nil
        }
        if requested != .packages || chrome.requestedPackageID == nil { pendingPackage = nil }
        switch requested {
        case .packages:
            mode = .packages
            if chrome.requestedPackageID == nil {
                showSmart = false
                selectedLegacyPackage = nil
            }
        case .flights:
            mode = .flights
            if let direction = chrome.requestedManualFlightDirection {
                flightDirection = direction; chrome.requestedManualFlightDirection = nil
                requestedFlightDay = nil; requestedSaudiAirport = nil; flightSearchRevision += 1
            }
            flightAdults = manual.adults; flightCabin = manual.cabin
            flightDeparture = manual.plannedTrip.departureDate; flightReturn = manual.plannedTrip.returnDate
            flightDestination = SaudiArrivalAirport(rawValue: flightDirection == 0 ? manual.plannedTrip.outboundDestinationCode : manual.plannedTrip.returnOriginCode) ?? .jeddah
            browseTrip = manual.plannedTrip
        case .sundayClub: mode = .weekends
        case .transfer: mode = .transfer
        case .guide: mode = .guide
        case .summary: mode = .summary
        default:
            let switchingFromOtherBoard = mode != .hotels
            mode = .hotels
            if let city = (manual.routeConfigured && manual.scope == .makkahOnly ? "makkah" : chrome.requestedManualHotelCity) ?? (switchingFromOtherBoard && (manual.trip != nil || manual.routeConfigured) ? hotelCity : nil) {
                chrome.requestedManualHotelCity = nil
                hotelCity = city; hotelAdults = manual.adults; hotelRooms = manual.roomCount; hotelChildren = 0; childAges = []; manualQuoteRequired = false
                if let window = manual.expectedWindow(city) { hotelCheckin = window.checkIn; hotelNights = window.nights }
                hotelRequest = IumrahHotelTabSearch(city: city, checkin: hotelCheckin, nights: hotelNights, adults: manual.firstRoomAdults)
                showHotelResults = true
            }
        }
        chrome.requestedHotelsBoard = nil
    }

    private func applyRequestedHotelSearch(_ request: IumrahHotelTabSearch?) {
        guard let request else { return }
        mode = .hotels
        hotelCity = request.city == "madinah" && (!manual.routeConfigured || manual.scope == .makkahAndMadinah) ? "madinah" : "makkah"
        hotelCheckin = request.checkin
        hotelNights = request.nights
        hotelAdults = max(1, request.adults)
        hotelRooms = 1
        childAges = request.childrenAges
        hotelChildren = childAges.count
        hotelName = ""
        appliedHotelName = ""
        manualQuoteRequired = request.adults > 6 || hotelChildren > 0
        if !manualQuoteRequired { manual.adults = hotelAdults }
        hotelRequest = roomSearch(city: hotelCity, checkin: request.checkin, nights: request.nights)
        hotelSearchRevision += 1
        showHotelResults = true
        chrome.requestedHotelTabSearch = nil
    }

    private func openRequestedPackage(_ id: String?) {
        guard let id else { return }
        chrome.requestedPackageID = nil
        guard id.range(of: "^\\d{10}$", options: .regularExpression) != nil else {
            packageUnavailable()
            return
        }
        pendingPackage = id
    }

    private func openOffer(_ offer: StorefrontServerPackageSnapshot) {
        guard let preview = storefront.ingestPackageSnapshot(offer) else {
            packageUnavailable()
            return
        }
        selectedLegacyPackage = preview
    }

    private func packageUnavailable() {
        showNotice(copy("Этот пакет больше недоступен", "This package is unavailable",
                        "Bu paket endi mavjud emas", "Бу пакет энди мавжуд эмас"))
    }

    private func startSmart(_ days: Int) {
        guard IumrahDiscoveryPolicy.durations.contains(days) else { return }
        var preferences = SmartConfiguratorPreferences()
        preferences.origin = journey.trip.originCode
        preferences.airport = journey.trip.originAirport
        preferences.duration = days
        preferences.scope = journey.trip.scope
        preferences.firstCity = journey.trip.arrivalAirport
        smartPreferences = preferences
        showSmart = true
    }

    private func copy(_ ru: String, _ en: String, _ uz: String, _ cyrl: String) -> String {
        switch settings.language {
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return cyrl
        default: return en
        }
    }
}

