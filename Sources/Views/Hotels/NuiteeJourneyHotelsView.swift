import SwiftUI

/// Package selection uses the same Nuitee detail/rate UI as the Hotels tab.
struct NuiteeJourneyHotelsView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var journey: JourneyStore
    var transferAlreadySelected = false
    var smartCity: String? = nil
    var smartConfirm: (() -> Void)? = nil
    var reviewEditing = false
    var familyFlow = false

    init(transferAlreadySelected: Bool = false, smartCity: String? = nil, smartChildAges: [Int] = [], reviewEditing: Bool = false, familyFlow: Bool = false, smartConfirm: (() -> Void)? = nil) {
        self.transferAlreadySelected = transferAlreadySelected
        self.smartCity = smartCity
        self.smartConfirm = smartConfirm
        self.reviewEditing = reviewEditing
        self.familyFlow = familyFlow
        _city = State(initialValue: smartCity ?? "makkah")
        _ages = State(initialValue: smartChildAges)
    }
    @State private var showFinalAfterHotels = false
    @State private var city = "makkah"
    @State private var roomIndex = 0
    @State private var stars = 0
    @State private var hotelQuery = ""
    @State private var favorites: Set<String> = []
    @StateObject private var catalog = NuiteeCatalogModel()
    @State private var opened: NuiteeHotel?
    @State private var showTransfer = false
    @State private var advanceAfterRoomSelection = false
    @State private var selectedMeals = HotelMealChoices()
    @State private var ages: [Int] = []

    private var window: TripStayWindow {
        let windows = TripStayPlanner.windows(for: journey.trip)
        return city == "madinah" ? (windows.madinah ?? windows.makkah) : windows.makkah
    }
    private var key: String { "\(city):\(roomIndex)" }
    private var roomAdults: Int {
        ConfiguratorRepricingPolicy.adultsInRoom(journey.trip.adults, rooms: journey.trip.rooms, index: roomIndex)
    }
    private var roomChildren: [Int] { ages.enumerated().filter { $0.offset % max(1, journey.trip.rooms) == roomIndex }.map(\.element) }
    private var ready: Bool { journey.trip.rooms >= ConfiguratorRepricingPolicy.minimumRooms(journey.trip.adults) && journey.trip.rooms <= journey.trip.adults && ages.count == journey.trip.children + journey.trip.infants && !ages.contains(-1) && roomAdults > 0 && window.checkOut > window.checkIn }
    private var catalogCity: NuiteeCity { city == "madinah" ? .madinah : .makkah }
    private var catalogMatches: Bool {
        catalog.matches(city: catalogCity, checkin: window.checkIn, checkout: window.checkOut,
                        adults: max(1, roomAdults), childrenAges: roomChildren, stars: stars, query: "", favorites: nil)
    }
    private var filtered: [NuiteeHotel] { ready && catalogMatches ? catalog.visibleHotels(stars: stars, query: hotelQuery) : [] }
    private var loading: Bool { ready && (catalog.busy || !catalogMatches) }
    private var error: String? { catalogMatches ? catalog.errorMessage ?? catalog.rateError : nil }
    private var sandbox: Bool { catalog.sandbox }
    private var searchID: String { "\(city):\(roomAdults):\(roomChildren):\(ready):\(window.checkIn):\(window.checkOut)" }

    private var hotelSummary: some View {
        let guestLabel = NuiteeCopy.text("чел.", "kishi", "guests", settings.language)
        let roomLabel = NuiteeCopy.text("ном.", "xona", "rooms", settings.language)
        let adultLabel = NuiteeCopy.text("взр.", "kattalar", "adults", settings.language)
        let childLabel = NuiteeCopy.text("дет.", "bolalar", "children", settings.language)
        let dateFormat = Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: settings.language.localeIdentifier))
        let dates = window.checkIn.formatted(dateFormat) + " – " + window.checkOut.formatted(dateFormat)
        return IumrahJourneyHeader {
            IumrahJourneyDisclosureCard(
                title: NuiteeCopy.text("Отели и номера", "Mehmonxonalar va xonalar", "Hotels and rooms", settings.language),
                total: "\(journey.trip.travelerCount) \(guestLabel) · \(journey.trip.rooms) \(roomLabel)",
                subtitle: "\(dates) · \(roomAdults) \(adultLabel) · \(roomChildren.count) \(childLabel)",
                priceCaption: NuiteeCopy.text("Состав поездки", "Safar tarkibi", "Travel party", settings.language)
            ) {
                if smartCity == nil {
                    if !reviewEditing {
                        let maximum = max(1, journey.trip.adults)
                        let minimum = min(maximum, ConfiguratorRepricingPolicy.minimumRooms(journey.trip.adults))
                        Stepper(NuiteeCopy.text("Номера", "Xonalar", "Rooms", settings.language) + " · \(journey.trip.rooms)",
                            value: $journey.trip.rooms, in: minimum...maximum)
                    }
                    ForEach(ages.indices, id: \.self) { index in
                        Picker(NuiteeCopy.text("Возраст ребёнка", "Bolaning yoshi", "Child age", settings.language) + " \(index + 1)", selection: $ages[index]) {
                            Text(NuiteeCopy.text("Укажите возраст", "Yoshni tanlang", "Select age", settings.language)).tag(-1)
                            ForEach(0...17, id: \.self) { Text("\($0)").tag($0) }
                        }
                    }
                } else {
                    Text(catalogCity.title(settings.language)).font(.headline)
                }
            }
        }
    }

    var body: some View {
        let results = filtered
        let stay = window
        let adults = roomAdults
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(spacing: 18) {
                hotelSummary
                .id("hotels-top")
                Group {
                    IumrahPageHelpCard(!ready ? "hotels.child_ages" : journey.localRoomsComplete ? "hotels.complete" : journey.trip.rooms > 1 ? "hotels.multiple_rooms" : city == "madinah" ? "hotels.madinah" : "hotels.makkah")
                    if smartCity == nil && journey.trip.scope == .makkahAndMadinah {
                        IumrahPillSelector<String>(
                            options: NuiteeCity.allCases.map { .init($0.rawValue, $0.title(settings.language)) },
                            selection: city, onSelect: { city = $0 }
                        )
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(NuiteeCopy.text("Город", "Shahar", "City", settings.language))
                    }
                    if journey.trip.rooms > 1 {
                        let room = NuiteeCopy.text("Номер", "Xona", "Room", settings.language)
                        IumrahPillSelector<Int>(
                            options: (0..<journey.trip.rooms).map { .init($0, "\(room) \($0 + 1)") },
                            selection: roomIndex, onSelect: { roomIndex = $0 }
                        )
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(room)
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField(NuiteeCopy.text("Название отеля", "Mehmonxona nomi", "Hotel name", settings.language), text: $hotelQuery)
                            .autocorrectionDisabled()
                        if !hotelQuery.isEmpty { Button { hotelQuery = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain) }
                    }.iumrahFieldSurface(.search)
                    IumrahHotelStarsSelector(stars: $stars)
                    if window.checkOut <= window.checkIn {
                        Text(NuiteeCopy.text("Измените даты поездки: для каждого города нужна минимум одна ночь.", "Safar sanalarini o‘zgartiring: har bir shahar uchun kamida bir tun kerak.", "Change trip dates: each city requires at least one night.", settings.language)).font(.footnote)
                    } else if journey.trip.adults < ConfiguratorRepricingPolicy.minimumRooms(journey.trip.adults) {
                        Text(IumrahFlightCopy.text(settings.language, "Для размещения этой семьи обратитесь в поддержку: в каждом номере должен быть взрослый.", "Contact support for this family arrangement: each room needs an adult.", "Bu oila uchun yordam xizmatiga murojaat qiling: har bir xonada katta kishi bo‘lishi kerak.", "Бу оила учун ёрдам хизматига мурожаат қилинг: ҳар бир хонада катта киши бўлиши керак.")).font(.footnote)
                    } else if !ready { Text(NuiteeCopy.text("Раскройте карточку сверху и укажите возраст детей для точного тарифа.", "Aniq narxni olish uchun yuqoridagi kartani ochib, bolalar yoshini kiriting.", "Open the card above and enter the children’s ages for an exact rate.", settings.language)).font(.footnote) }
                    if let selection = journey.localJourneyRooms[key] {
                        Label(selection.hotel.name + " · " + IumrahHotelRoomTitle.display(rate: selection.rate.roomName, fallback: NuiteeCopy.text("Номер", "Xona", "Room", settings.language)), systemImage: "checkmark.circle.fill")
                            .font(.subheadline).foregroundStyle(Color.iumrahJourneyGreen)
                        Text(selection.requiresRateRefresh == true ? NuiteeCopy.text("Тариф уточняется", "Narx aniqlanmoqda", "Rate pending", settings.language) : NuiteeHotelService.usd(selection.rate.price) + " · " + NuiteeCopy.text("за номер, весь срок", "butun muddat uchun xona narxi", "per room, entire stay", settings.language)).font(.caption)
                    }
                    if loading && results.isEmpty { IumrahDiscoveryStatus(kind: .loading, title: NuiteeCopy.text("Загружаем отели", "Mehmonxonalar yuklanmoqda", "Loading hotels", settings.language)) }

                    if error != nil && !loading && !catalog.pricesLoading { IumrahDiscoveryStatus(kind: .failed, title: NuiteeCopy.text("Не удалось проверить наличие", "Mavjudlikni tekshirib bo‘lmadi", "Could not check availability", settings.language), symbol: "wifi.exclamationmark") }
                    if !results.isEmpty {
                        Text(IumrahFlightCopy.text(settings.language, "Показано \(results.count) отелей", "Showing \(results.count) hotels", "\(results.count) ta mehmonxona ko‘rsatildi", "\(results.count) та меҳмонхона кўрсатилди"))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    ForEach(results) { hotel in
                        NuiteeHotelListingCard(hotel: hotel, nights: stay.nights, adults: adults, childrenCount: roomChildren.count, sandbox: sandbox,
                            favorite: favorites.contains(hotel.id), onOpen: { if ready { opened = hotel } }, onFavorite: {
                                if favorites.contains(hotel.id) { favorites.remove(hotel.id) } else { favorites.insert(hotel.id) }
                            })
                            .task(id: searchID + "|" + hotel.id) {
                                await catalog.requestVisiblePrice(hotelID: hotel.id, city: catalogCity, checkin: window.checkIn, checkout: window.checkOut, adults: roomAdults, childrenAges: roomChildren)
                            }

                    }
                    if ready && !loading && results.isEmpty && error == nil && catalog.nextOffset == nil { IumrahDiscoveryStatus(kind: .empty, title: NuiteeCopy.text("Нет подходящих отелей", "Mos mehmonxonalar yo‘q", "No matching hotels", settings.language), detail: NuiteeCopy.text("Попробуйте изменить фильтры.", "Filtrlarni o‘zgartiring.", "Try different filters.", settings.language), symbol: "building.2", actionTitle: NuiteeCopy.text("Сбросить фильтры", "Filtrlarni tozalash", "Reset filters", settings.language), action: { stars = 0; hotelQuery = "" }) }
                    if ready && !loading && error != nil && !catalog.pricesLoading {
                        Button(NuiteeCopy.text("Повторить", "Qayta urinish", "Retry", settings.language)) {
                            Task {
                                if catalog.errorMessage != nil { await load(forceRefresh: true) }
                                else { await catalog.retryMissingPrices(city: catalogCity, checkin: window.checkIn, checkout: window.checkOut, adults: max(1, roomAdults), childrenAges: roomChildren) }
                            }
                        }.buttonStyle(IumrahSecondaryButtonStyle())
                    }
                }.padding(.horizontal, IumrahDesign.pagePadding)
            }.padding(.bottom, 24)
        }
        .onChange(of: key) { _, _ in hotelQuery = ""; proxy.scrollTo("hotels-top", anchor: .top) }
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea(edges: .bottom))
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .modifier(IumrahJourneyRefresh {
            await load(forceRefresh: true)
        })
        .task(id: searchID) { guard !showTransfer, !showFinalAfterHotels else { return }; await load() }
        .onAppear {
            let minimum = ConfiguratorRepricingPolicy.minimumRooms(journey.trip.adults)
            if journey.trip.rooms < minimum, minimum <= journey.trip.adults { journey.trip.rooms = minimum }
            if smartCity == nil && ages.count != journey.trip.children + journey.trip.infants {
                let saved = journey.tripSummaryChildAges
                ages = saved.count == journey.trip.children + journey.trip.infants ? saved : Array(repeating: -1, count: journey.trip.children + journey.trip.infants)
            }
        }
        .onChange(of: journey.trip.rooms) { _, _ in
            guard !showTransfer, !showFinalAfterHotels else { return }
            invalidateRooms()
        }
        .onChange(of: ages) { _, value in
            guard smartCity == nil, !showTransfer, !showFinalAfterHotels else { return }
            if journey.tripSummaryChildAges != value {
                journey.tripSummaryChildAges = value
                if !journey.localJourneyRooms.isEmpty && !value.contains(where: { $0 < 0 }) { journey.applyTripSummaryGuests(journey.trip, ages: value); Task { await journey.repricePendingJourneyRooms(language: settings.language.hotelContentCode) } }
            }
        }
        .navigationDestination(item: $opened) { hotel in
            NuiteeHotelDetailView(hotel: hotel, checkin: window.checkIn, nights: window.nights,
                adults: roomAdults, sandbox: sandbox, childrenAges: roomChildren, cataloguePriceForStay: true, onSelectRate: { rate in
                    guard rate.isUsable else { return }
                    // A canonical booking has one hotel per city; changing it resets that city's room choices.
                    journey.localJourneyRooms = journey.localJourneyRooms.filter { $0.value.city != city || $0.value.hotel.id == hotel.id }
                    journey.localJourneyRooms[key] = LocalJourneyRoom(id: key, city: city, hotel: hotel, rate: rate,
                        checkin: window.checkIn, checkout: window.checkOut, adults: roomAdults, childrenAges: roomChildren, meals: selectedMeals)
                    if let tier = journey.localPackageTier { journey.trip.packageTier = tier }
                    if !transferAlreadySelected { journey.transferSelectionConfirmed = false }
                    journey.invalidateLocalJourneyQuote()
                    advanceAfterRoomSelection = true
                }, onSelectMeals: { selectedMeals = $0 }, onRatesLoaded: { start, end, guests, rates in
                    catalog.acceptDetailRates(hotelID: hotel.id, city: city, checkin: start, checkout: end, adults: guests, childrenAges: roomChildren, rates: rates)
                })
                .onDisappear {
                    guard advanceAfterRoomSelection else { return }
                    advanceAfterRoomSelection = false
                    advanceToNextSelection()
                }
        }
        .navigationDestination(isPresented: $showTransfer) { AnyView(TransferSelectionView(familyFlow: familyFlow)) }
        .navigationDestination(isPresented: $showFinalAfterHotels) { AnyView(OfficialJourneyGuideStep(familyFlow: familyFlow)) }
        .safeAreaInset(edge: .bottom) {
            if ready && reviewRoomsComplete {
                IumrahDiscoveryFooter {
                Button(smartCity != nil ? IumrahFlightCopy.text(settings.language, "Подтвердить отель", "Confirm hotel", "Mehmonxonani tasdiqlash", "Меҳмонхонани тасдиқлаш") : transferAlreadySelected ? IumrahFlightCopy.text(settings.language, "Выбрать гида", "Choose guide", "Gidni tanlash", "Гидни танлаш") : IumrahFlightCopy.text(settings.language, "Выбрать трансфер", "Choose transfer", "Transferni tanlash", "Трансферни танлаш")) { finishRooms() }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                }
            }
        }
    }

    private func advanceToNextSelection() {
        // Advance only after the detail view has popped. Never mutate its city/date bindings mid-dismissal.
        let cities = smartCity.map { [$0] } ?? (journey.trip.scope == .makkahAndMadinah ? ["makkah", "madinah"] : ["makkah"])
        let orderedCities = [city] + cities.filter { $0 != city }
        for nextCity in orderedCities {
            if let nextRoom = (0..<journey.trip.rooms).first(where: { journey.localJourneyRooms["\(nextCity):\($0)"] == nil || journey.localJourneyRooms["\(nextCity):\($0)"]?.requiresRateRefresh == true }) {
                city = nextCity
                roomIndex = nextRoom
                stars = 0
                return
            }
        }
        // Keep the completed selection visible; only the explicit CTA advances.
    }

    private var reviewRoomsComplete: Bool {
        if let smartCity { return (0..<journey.trip.rooms).allSatisfy { journey.localJourneyRooms["\(smartCity):\($0)"] != nil && journey.localJourneyRooms["\(smartCity):\($0)"]?.requiresRateRefresh != true } }
        return journey.localRoomsComplete
    }

    private func finishRooms() {
        journey.invalidateLocalJourneyQuote()
        if let smartConfirm { smartConfirm(); return }
        if transferAlreadySelected { journey.confirmTransferSelection(); showFinalAfterHotels = true }
        else { showTransfer = true }
    }

    private func invalidateRooms() {
        roomIndex = 0
        journey.applyTripSummaryGuests(journey.trip, ages: ages)
        if ready { Task { await journey.repricePendingJourneyRooms(language: settings.language.hotelContentCode) } }
    }
    @MainActor private func load(forceRefresh: Bool = false) async {
        guard ready else { return }
        let trace = IumrahPerformanceTrace.begin("Journey hotel load")
        defer { IumrahPerformanceTrace.end("Journey hotel load", trace) }
        await catalog.reload(city: catalogCity, checkin: window.checkIn, checkout: window.checkOut,
                             adults: max(1, roomAdults), childrenAges: roomChildren, stars: stars, forceRefresh: forceRefresh, language: settings.language.hotelContentCode)
    }
    @MainActor private func loadMore() async {
        guard ready else { return }
        await catalog.loadMore(city: catalogCity, checkin: window.checkIn, checkout: window.checkOut,
                               adults: max(1, roomAdults), childrenAges: roomChildren, stars: stars)
    }
}
