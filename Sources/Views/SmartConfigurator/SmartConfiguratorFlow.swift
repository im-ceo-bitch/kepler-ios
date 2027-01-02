import SwiftUI

/// One flow for first launch and the Home Smart card. A private journey is
/// deliberately isolated from any partially assembled manual configurator.
struct SmartConfiguratorFlow: View {
    @Environment(\.iumrahTabIsActive) private var activeTab
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @StateObject private var store = SmartConfiguratorStore()
    @State private var step: Step = .welcome
    @State private var airportPicker = false
    @State private var showReview = false
    @State private var reviewJourney: JourneyStore?
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var chrome: AppChromeStore
    @State private var runID = 0
    @State private var startedRunID = 0
    #if IUMRAH_AI_PILOT
    @State private var preferencesVersion: UInt64 = 0
    #endif
    @State private var showEditor = false
    @State private var editJourney: JourneyStore?
    @State private var editKind: SmartConfiguratorStore.EditKind = .flights
    @State private var editRevision = 0
    @State private var pendingEdit: JourneyStore?
    @State private var pendingKind: SmartConfiguratorStore.EditKind = .flights
    @State private var replacementRequest: String?
    @State private var replacementRevision = 0
    @State private var historyInitialized = false
    @State private var historyOwner: String?
    @State private var suppressHistory = false
    var firstLaunch: Bool = false
    var resumeDraft: HomeSmartDraft? = nil
    var initialPreferences: SmartConfiguratorPreferences? = nil
    let onExit: () -> Void

    private enum Step: Int, CaseIterable {
        case welcome, origin, month, duration, route, firstCity, party, category, assembly
        var symbol: String? {
            switch self {
            case .welcome, .assembly: return nil
            case .origin: return "airplane.departure"
            case .month: return "calendar"
            case .duration: return "clock"
            case .route: return "map.fill"
            case .firstCity: return "airplane.arrival"
            case .party: return "person.2.fill"
            case .category: return "star.fill"
            }
        }
    }
    private var steps: [Step] { Step.allCases.filter { $0 != .firstCity || store.preferences.scope == .makkahAndMadinah } }
    private var canContinue: Bool {
        switch step {
        case .duration: return SmartConfiguratorPreferences.allowedDays.contains(store.preferences.duration)
        case .origin: return !["JED", "MED"].contains(store.preferences.origin) && store.preferences.origin.count == 3
        case .party: return store.preferences.childAges.allSatisfy { (0..<12).contains($0) } && store.preferences.infants <= store.preferences.adults && store.preferences.adults + store.preferences.childAges.count <= 6
        case .assembly: return store.reviewReady
        default: return true
        }
    }
    private func t(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        IumrahFlightCopy.text(settings.language, ru, en, uz, cy)
    }
    private var title: String {
        switch step {
        case .welcome: return t("Ваша Умра. Ваш выбор.", "Your Umrah. Your choice.", "Sizning Umrangiz. Sizning tanlovingiz.", "Сизнинг Умрангиз. Сизнинг танловингиз.")
        case .origin: return t("Город вылета", "Departure city", "Uchish shahri", "Учиш шаҳри")
        case .month: return t("Когда поедем?", "When shall we travel?", "Qachon boramiz?", "Қачон борамиз?")
        case .duration: return t("Длительность поездки", "Trip duration", "Safar davomiyligi", "Сафар давомийлиги")
        case .route: return t("Маршрут поездки", "Journey route", "Safar yo‘nalishi", "Сафар йўналиши")
        case .firstCity: return t("Первый город", "First city", "Birinchi shahar", "Биринчи шаҳар")
        case .party: return t("Кто едет на Умру?", "Who is traveling with you?", "Umraga necha kishi boradi?", "Умрага неча киши боради?")
        case .category: return t("Уровень комфорта", "Comfort level", "Qulaylik darajasi", "Қулайлик даражаси")
        case .assembly:
            if store.error != nil { return t("Поиск приостановлен", "Search paused", "Qidiruv to‘xtatildi", "Қидирув тўхтатилди") }
            return store.result == nil ? t("Собираем вашу Умру", "Building your Umrah", "Umrangizni tayyorlayapmiz", "Умрангизни тайёрлаяпмиз") : t("Ваша Умра собрана", "Your Umrah is ready", "Umrangiz tayyor", "Умрангиз тайёр")
        }
    }
    private var subtitle: String {
        switch step {
        case .welcome: return t("Расскажите о своих планах. Мы подберём рейсы, отели и услуги в едином пакете.", "Tell us your plans. We'll find flights, hotels and services in one package.", "Rejalaringizni ayting. Reyslar, mehmonxonalar va xizmatlarni bitta paketda topamiz.", "Режаларингизни айтинг. Рейслар, меҳмонхоналар ва хизматларни битта пакетда топамиз.")
        case .origin: return t("Подберём вылет и возвращение в этот город.", "We will match departure and return to this city.", "Shu shahardan borish va qaytish reyslarini topamiz.", "Шу шаҳардан бориш ва қайтиш рейсларини топамиз.")
        case .month: return t("Точные даты подберём автоматически. Вылет — в выбранном месяце.", "We'll find the dates automatically. Departure stays within your chosen month.", "Aniq sanalarni avtomatik topamiz. Uchish tanlangan oyda bo‘ladi.", "Аниқ саналарни автоматик топамиз. Учиш танланган ойда бўлади.")
        case .duration: return t("При необходимости расширим поиск на 3–4 дня.", "We may adjust the duration by 3–4 days to find flights.", "Zarur bo‘lsa, qidiruvni 3–4 kunga kengaytiramiz.", "Зарур бўлса, қидирувни 3–4 кунга кенгайтирамиз.")
        case .route: return t("Выберите маршрут вашей поездки.", "Choose your journey route.", "Safaringiz yo‘nalishini tanlang.", "Сафарингиз йўналишини танланг.")
        case .firstCity: return t("В Мекку — через Джидду. В Медину — через аэропорт Медины.", "Makkah via Jeddah, Madinah via Madinah airport.", "Makkaga Jidda, Madinaga Madina aeroporti orqali.", "Маккага Жидда, Мадинага Мадина аэропорти орқали.")
        case .party: return t("Возраст детей нужен для корректного тарифа.", "Children's ages help determine the right fare.", "To‘g‘ri tarif uchun bolalarning yoshi kerak.", "Тўғри тариф учун болаларнинг ёши керак.")
        case .category: return t("Выберите категорию отелей для вашей поездки.", "Choose the hotel category for your trip.", "Safaringiz uchun mehmonxona toifasini tanlang.", "Сафарингиз учун меҳмонхона тоифасини танланг.")
        case .assembly:
            if store.error != nil { return t("Ваши ответы остались в анкете.", "Your answers are still in the form.", "Javoblaringiz anketada qoldi.", "Жавобларингиз анкетада қолди.") }
            return store.result == nil ? t("Проверяем компоненты и рассчитываем стоимость на сервере.", "Checking components and calculating the server price.", "Qismlarni tekshirib, serverda narxni hisoblayapmiz.", "Қисмларни текшириб, серверда нархни ҳисоблаяпмиз.") : t("Проверьте все детали перед бронированием.", "Review every detail before booking.", "Bron qilishdan oldin barcha tafsilotlarni tekshiring.", "Брон қилишдан олдин барча тафсилотларни текширинг.")
        }
    }

    var body: some View {
        Group {
            if firstLaunch { NavigationStack { AnyView(activeContent) } }
            else { AnyView(activeContent) }
        }
        .statusBarHidden(false)
        .environment(\.smartBookingDone, {
            suppressHistory = true
            HomePersonalizationStore.shared.saveSmart(nil, owner: historyOwner)
            onExit()
        })
        .task {
            guard !historyInitialized else { return }
            historyOwner = HomePersonalizationStore.owner(account)
            if let resumeDraft, HomePersonalizationStore.shared.enabled {
                store.preferences = resumeDraft.preferences
                let resumed = Step(rawValue: resumeDraft.step) ?? .origin
                step = steps.contains(resumed) ? resumed : .route
                if !SmartConfiguratorPreferences.allowedDays.contains(store.preferences.duration),
                   step.rawValue >= Step.duration.rawValue { step = .duration }
                // A previously assembled package must get a fresh quote.
                if step == .assembly { runID += 1 }
            } else if let initialPreferences {
                // Explicit discovery selection works even when activity history is disabled.
                store.preferences = initialPreferences
                step = .month
            }
            historyInitialized = true
        }
        .onChange(of: step) { _, _ in saveActivity() }
        .onChange(of: store.preferences) { previous, current in
            if step == .month, previous.month != current.month { store.clear() }
            #if IUMRAH_AI_PILOT
            preferencesVersion &+= 1
            #endif
            saveActivity()
        }
        .onChange(of: store.result != nil) { _, _ in saveActivity() }
        .task(id: store.retryAt) { await store.waitForRetryWindow() }
        .onChange(of: store.reviewReady) { _, ready in
            if ready, step == .assembly, !showReview { openReview() }
        }
        .onChange(of: activeTab) { _, active in
            if !active { airportPicker = false }
        }
        .sheet(isPresented: $airportPicker) {
            AirportPickerView(selection: $store.preferences.airport, fallbackCode: $store.preferences.origin)
                .environmentObject(settings)
        }
        .task(id: replacementRevision) {
            guard let city = replacementRequest, replacementRevision > 0 else { return }
            await store.replaceHotel(city: city)
            replacementRequest = nil
        }
        .task(id: editRevision) {
            guard editRevision > 0, let candidate = pendingEdit else { return }
            await store.applyEdit(candidate, kind: pendingKind)
            pendingEdit = nil
        }
        .task(id: runID) {
            // SwiftUI recreates this task on a tab return. Only a new user
            // request or an explicit draft restore may consume another quota.
            guard runID > startedRunID, step == .assembly, store.result == nil, !Task.isCancelled else { return }
            startedRunID = runID
            await store.assemble()
        }
    }
    private var activeContent: AnyView {
        if showReview, let journey = reviewJourney {
            let review = FinalPackageView(onBack: {
                showReview = false; reviewJourney = nil; store.syncReview(); previous()
            }).environmentObject(journey).environmentObject(settings).environmentObject(bookings)
                .environmentObject(chrome).environmentObject(account)
            #if IUMRAH_AI_PILOT
            return AnyView(review.environment(\.smartDiscussionEnabled, !firstLaunch))
            #else
            return AnyView(review)
            #endif
        }
        return AnyView(flowContent)
    }
    private func openReview() {
        guard store.reviewReady, let journey = store.result else { return }
        // Retain the same store, never push a second instance of the final screen.
        reviewJourney = journey; showReview = true
    }
    private var flowContent: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                topBar
                ScrollViewReader { scroll in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: IumrahDiscoveryLayout.resultSpacing) {
                            AnyView(step == .assembly ? AnyView(assemblyHeader) : AnyView(orbitHeader(width: proxy.size.width, height: proxy.size.height)))
                                .id("smart-top")
                            stepContent
                        }
                        .padding(.horizontal, IumrahDesign.pagePadding)
                        .padding(.top, 12)
                        .padding(.bottom, 16)
                        .frame(maxWidth: IumrahDiscoveryLayout.readableWidth)
                        .frame(maxWidth: .infinity)
                    }
                    .defaultScrollAnchor(.top)
                    .onChange(of: step) { _, _ in scroll.scrollTo("smart-top", anchor: .top) }
                }
                footer
            }
        }
        .background(Color.iumrahPageBackground)
        .statusBarHidden(false)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .navigationDestination(isPresented: $showEditor) {
            if let candidate = editJourney {
                Group {
                    switch editKind {
                    case .flights:
                        IumrahGuidedFlightSelectionView(smartConfirm: { commitEditor(candidate) })
                    case .hotel(let city):
                        NuiteeJourneyHotelsView(transferAlreadySelected: true, smartCity: city, smartChildAges: store.preferences.childAges, smartConfirm: { commitEditor(candidate) })
                    case .transfer:
                        smartTransferPicker(candidate)
                    }
                }.environmentObject(candidate)
            }
        }

    }
    private var topBar: some View {
        HStack(spacing: 12) {
            if step == .welcome {
                Menu {
                    ForEach(AppSettingsStore.Language.allCases) { language in
                        Button { settings.language = language } label: { Text(language.title) }
                    }
                } label: { stepIcon("globe", size: 44, interactive: true) }
                .accessibilityLabel(t("Язык", "Language", "Til", "Тил"))
            } else {
                Button { if step == .welcome { onExit() } else { previous() } } label: {
                    stepIcon("chevron.backward", size: 44, interactive: true)
                }
                .buttonStyle(.plain).disabled(store.busy || store.replacingCity != nil || pendingEdit != nil)
                .accessibilityLabel(t("Назад", "Back", "Orqaga", "Орқага"))
            }
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                Text(IumrahServiceLabels.smart(settings.language)).font(.headline)
                Text(t("Персональная поездка", "Personal journey", "Shaxsiy safar", "Шахсий сафар"))
                    .font(.caption).foregroundStyle(Color.iumrahMuted)
            }
            Spacer(minLength: 0)
            Button { onExit() } label: { stepIcon("xmark", size: 44, interactive: true) }
                .buttonStyle(.plain)
                .accessibilityLabel(t("Закрыть", "Close", "Yopish", "Ёпиш"))
        }
        .padding(.horizontal, IumrahDesign.pagePadding).padding(.vertical, 8)
        .foregroundStyle(Color.iumrahInk)
        .background(Color.iumrahPageBackground)
    }

    private var stepProgress: some View {
        IumrahFoundationCompactSteps(total: steps.count, current: (steps.firstIndex(of: step) ?? 0) + 1, language: settings.language)
    }

    private func stepIcon(_ symbol: String, size: CGFloat = 48, interactive: Bool = false) -> some View {
        Image(systemName: symbol).font(.system(size: size * 0.40, weight: .semibold))
            .frame(width: size, height: size)
            .modifier(SmartDiscoveryIconSurface(interactive: interactive))
            .accessibilityHidden(true)
    }

    private var orbitSymbol: String? {
        if step != .assembly { return step.symbol }
        if store.result != nil { return "checkmark.seal.fill" }
        switch store.progress {
        case .flights: return "airplane"
        case .hotels: return "building.2.fill"
        case .transfer: return "car.side.fill"
        case .price: return "checkmark.seal"
        case .ready: return nil
        }
    }

    private var assemblyHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(.title2, design: .default).weight(.bold))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            if store.busy { ProgressView(value: Double(store.progress.rawValue), total: Double(SmartConfiguratorStore.Progress.ready.rawValue)).tint(.primary) }
        }.iumrahCard()
    }
    private func orbitHeader(width: CGFloat, height: CGFloat) -> some View {
        // Diameter is constrained by BOTH dimensions; the ring never consumes half a phone.
        let side = min(148, max(76, height * 0.22), max(76, width * 0.36))
        return HStack(alignment: .center, spacing: 14) {
            IumrahOrbitV5(services: store.result.map { IumrahOrbitV5Service.selectedForJourney($0) } ?? IumrahOrbitV5Service.showcase,
                          diameter: side, rotationDuration: 22, revealDuration: 4.5,
                          logo: Image("HeaderWordmarkLight"), logoWidthFraction: 0.38,
                          accessibilityTitle: IumrahServiceLabels.smart(settings.language), pinnedSymbol: step == .assembly ? nil : orbitSymbol,
                          mergeToCenter: false, pinRevealDuration: 1.2)
                .frame(width: side, height: side)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(.title2, design: .default).weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var stepContent: AnyView {
        switch step {
        case .welcome:
            return AnyView(VStack(alignment: .leading, spacing: 16) {
                welcomeFeature("airplane", t("Рейсы по вашим датам", "Flights for your dates", "Sanangizga mos reyslar", "Санангизга мос рейслар"))
                welcomeFeature("building.2.fill", t("Отели с доступными номерами", "Hotels with available rooms", "Bo‘sh xonali mehmonxonalar", "Бўш хонали меҳмонхоналар"))
                welcomeFeature("checkmark.seal", t("Один пакет и единая стоимость", "One package, one total", "Bitta paket va umumiy narx", "Битта пакет ва умумий нарх"))
            }.iumrahCard())
        case .origin: return AnyView(originContent)
        case .month: return AnyView(monthContent)
        case .duration: return AnyView(durationContent)
        case .route: return AnyView(routeContent)
        case .firstCity: return AnyView(firstCityContent)
        case .party: return AnyView(partyContent)
        case .category: return AnyView(categoryContent)
        case .assembly: return AnyView(assemblyContent)
        }
    }
    private var originContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { airportPicker = true } label: {
                HStack {
                    stepIcon("airplane.departure", interactive: true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.preferences.airport?.city ?? FlightReferenceCatalog.airport(store.preferences.origin)?.city ?? store.preferences.origin).font(.title2.bold())
                        Text(store.preferences.origin).font(.subheadline.monospaced()).foregroundStyle(.secondary)
                    }
                    Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: IumrahDesign.compactRadius, style: .continuous))
            }.buttonStyle(.plain)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 8) {
                ForEach(["TAS", "SKD", "FEG", "NMA", "BHK", "UGC", "KSQ", "TMJ", "AZN"], id: \.self) { code in
                    choice(title: FlightReferenceCatalog.airport(code)?.city ?? code, subtitle: code, selected: store.preferences.origin == code) {
                        store.preferences.origin = code; store.preferences.airport = nil
                    }
                }
            }
        }
    }
    private var monthContent: some View {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .month, for: Date())?.start ?? Date()
        let months = (0..<12).compactMap { calendar.date(byAdding: .month, value: $0, to: start) }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 8) {
            ForEach(months, id: \.self) { month in
                choice(title: month.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: settings.language.localeIdentifier))).capitalized,
                       subtitle: month.formatted(.dateTime.year()),
                       selected: calendar.isDate(month, equalTo: store.preferences.month, toGranularity: .month)) {
                    store.preferences.month = month
                }
            }
        }
    }
    private var durationContent: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 10) {
            ForEach(SmartConfiguratorPreferences.allowedDays, id: \.self) { days in
                choice(title: "\(days)", subtitle: t(days == 3 ? "дня" : "дней", "days", "kun", "кун"), selected: store.preferences.duration == days) { store.preferences.duration = days }
            }
        }
    }
    private var routeContent: some View {
        VStack(spacing: 14) {
            choice(title: JourneyScope.makkahOnly.title(settings.language), subtitle: "JED → JED", selected: store.preferences.scope == .makkahOnly) { store.preferences.scope = .makkahOnly }
            choice(title: JourneyScope.makkahAndMadinah.title(settings.language), subtitle: "JED ↔ MED", selected: store.preferences.scope == .makkahAndMadinah) { store.preferences.scope = .makkahAndMadinah }
        }
    }
    private var firstCityContent: some View {
        HStack(spacing: 12) {
            choice(title: t("Мекка", "Makkah", "Makka", "Макка"), subtitle: "JED", selected: store.preferences.firstCity == .jeddah) { store.preferences.firstCity = .jeddah }
            choice(title: t("Медина", "Madinah", "Madina", "Мадина"), subtitle: "MED", selected: store.preferences.firstCity == .madinah) { store.preferences.firstCity = .madinah }
        }
    }
    private var partyContent: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("Взрослые", "Adults", "Kattalar", "Катталар")).font(.headline)
                    Text(t("От 12 лет", "Ages 12+", "12 yoshdan", "12 ёшдан")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                counter(value: store.preferences.adults, canMinus: store.preferences.adults > 1,
                        canPlus: store.preferences.adults + store.preferences.childAges.count < 6,
                        label: t("Взрослые", "Adults", "Kattalar", "Катталар"),
                        minus: { store.preferences.adults -= 1 }, plus: { store.preferences.adults += 1 })
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("Дети", "Children", "Bolalar", "Болалар")).font(.headline)
                    Text(t("До 12 лет", "Under 12", "12 yoshgacha", "12 ёшгача")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                counter(value: store.preferences.childAges.count, canMinus: !store.preferences.childAges.isEmpty,
                        canPlus: store.preferences.adults + store.preferences.childAges.count < 6,
                        label: t("Дети", "Children", "Bolalar", "Болалар"),
                        minus: { store.preferences.childAges.removeLast() }, plus: { store.preferences.childAges.append(-1) })
            }
            ForEach(store.preferences.childAges.indices, id: \.self) { i in
                Divider()
                HStack {
                    Text(t("Возраст ребёнка", "Child age", "Bolaning yoshi", "Боланинг ёши") + " \(i + 1)").font(.subheadline)
                    Spacer()
                    Picker(t("Возраст ребёнка", "Child age", "Bolaning yoshi", "Боланинг ёши"), selection: Binding(get: { store.preferences.childAges.indices.contains(i) ? store.preferences.childAges[i] : 0 }, set: { age in if store.preferences.childAges.indices.contains(i) { store.preferences.childAges[i] = age } })) {
                        Text(t("Укажите возраст", "Select age", "Yoshini tanlang", "Ёшини танланг")).tag(-1)
                        ForEach(0..<12, id: \.self) { age in
                            Text(age == 0 ? t("До 1 года", "Under 1", "1 yoshgacha", "1 ёшгача") : "\(age) " + t("г.", "yr", "yosh", "ёш")).tag(age)
                        }
                    }.pickerStyle(.menu).tint(.primary)
                }
            }
            if store.preferences.childAges.contains(-1) {
                Text(t("Укажите возраст каждого ребёнка.", "Select each child’s age.", "Har bir bolaning yoshini tanlang.", "Ҳар бир боланинг ёшини танланг.")).font(.footnote).foregroundStyle(.secondary)
            } else if !canContinue { Text(t("На каждого младенца нужен взрослый.", "Each infant needs an adult.", "Har bir chaqaloqqa katta hamroh kerak.", "Ҳар бир чақалоққа катта ҳамроҳ керак.")).font(.footnote).foregroundStyle(.red) }
        }.iumrahCard().tint(.primary)
    }
    private func counter(value: Int, canMinus: Bool, canPlus: Bool, label: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Button { minus(); IumrahHaptics.selection() } label: {
                Image(systemName: "minus").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
            }.disabled(!canMinus).opacity(canMinus ? 1 : 0.3).accessibilityLabel(label + " −")
            Text("\(value)").font(.headline.monospacedDigit()).frame(minWidth: 24)
            Button { plus(); IumrahHaptics.selection() } label: {
                Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
            }.disabled(!canPlus).opacity(canPlus ? 1 : 0.3).accessibilityLabel(label + " +")
        }.buttonStyle(.plain).background(Color.iumrahRaisedBackground, in: Capsule())
    }
    private var categoryContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 10) {
                ForEach(PackageTier.allCases) { tier in
                    choice(title: tier.title(settings.language), subtitle: tier.selectableHotelStars.sorted().map(String.init).joined(separator: "–") + " ★", selected: store.preferences.tier == tier) {
                        store.preferences.tier = tier
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(store.preferences.tier.title(settings.language)).font(.title3.bold())
                Text(store.preferences.tier.subtitle(settings.language)).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Label(t("Категория отелей", "Hotel category", "Mehmonxona toifasi", "Меҳмонхона тоифаси") + " · " + store.preferences.tier.selectableHotelStars.sorted().map(String.init).joined(separator: " / ") + " ★", systemImage: "building.2.fill")
                    .font(.subheadline.weight(.medium))
            }.iumrahCard()
            #if IUMRAH_AI_PILOT
            discussPreferences
            #endif
        }
    }
    #if IUMRAH_AI_PILOT
    @ViewBuilder private var discussPreferences: some View {
        if !firstLaunch {
            IumrahAIConfiguratorAction {
                guard historyOwner == HomePersonalizationStore.owner(account) else { return nil }
                return SmartDiscussion.preferences(store.preferences, version: preferencesVersion)
            }
        }
    }
    #endif
    private var assemblyContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            progressRow(.flights, title: t("Авиабилеты", "Flights", "Aviachiptalar", "Авиа чипталар"), symbol: "airplane")
            ForEach(Array(store.flightPreview.enumerated()), id: \.offset) { _, flight in
                flightCard(flight)
                    .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : 12)))
            }
            if store.result != nil {
                editButton(t("Изменить рейсы туда и обратно", "Change outbound and return flights", "Borish va qaytish reyslarini o‘zgartirish", "Бориш ва қайтиш рейсларини ўзгартириш"), kind: .flights)
            }
            if store.hotelsChangedWithFlights {
                Label(t("На новые даты подобраны другие номера или отели. Проверьте их перед бронированием.", "New rooms or hotels were selected for the new dates. Review them before booking.", "Yangi sanalarga boshqa xonalar yoki mehmonxonalar tanlandi. Bron qilishdan oldin tekshiring.", "Янги саналарга бошқа хоналар ёки меҳмонхоналар танланди. Брон қилишдан олдин текширинг."), systemImage: "info.circle")
                    .font(.subheadline).foregroundStyle(.secondary).padding(12)
            }
            progressRow(.hotels, title: t("Отели и номера", "Hotels and rooms", "Mehmonxonalar va xonalar", "Меҳмонхоналар ва хоналар"), symbol: "building.2.fill")
            ForEach(store.roomCities, id: \.self) { city in
                AnyView(hotelGroup(city))
            }
            if let city = store.hotelSearchCity, store.busy {
                Label(t("Подбираем варианты проживания", "Finding stay options", "Yashash variantlarini tanlaymiz", "Яшаш вариантларини танлаймиз") + " · " + cityTitle(city), systemImage: "magnifyingglass")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if let replacementError = store.replacementError {
                Text(errorText(replacementError, replacing: true)).font(.footnote).foregroundStyle(.secondary)
            }
            progressRow(.transfer, title: t("Маршрут и трансфер", "Route and transfer", "Yo‘nalish va transfer", "Йўналиш ва трансфер"), symbol: "car.side.fill")
            if let vehicle = store.result?.selectedTransferVehicle ?? TransferVehicleKind.allCases.first(where: { $0.modelName == store.transferPreview }) {
                transferCard(vehicle)
                if store.result != nil { editButton(t("Изменить трансфер", "Change transfer", "Transferni o‘zgartirish", "Трансферни ўзгартириш"), kind: .transfer) }
            } else if let name = store.transferPreview {
                welcomeFeature("car.side.fill", name)
            }
            if store.busy && store.result != nil {
                Label(t("Обновляем стоимость пакета…", "Updating package price…", "Paket narxi yangilanmoqda…", "Пакет нархи янгиланмоқда…"), systemImage: "arrow.triangle.2.circlepath")
                    .font(.subheadline).foregroundStyle(.secondary)
                ProgressView().frame(maxWidth: .infinity)
            }
            progressRow(.price, title: t("Стоимость пакета", "Package price", "Paket narxi", "Пакет нархи"), symbol: "checkmark.seal")
            if let journey = store.result, let quote = journey.quote {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(journey.trip.originCode) → \(journey.trip.outboundDestinationCode) · \(journey.trip.returnOriginCode) → \(journey.trip.originCode)").font(.headline)
                    Text(journey.trip.departureDate.formatted(date: .abbreviated, time: .omitted) + " — " + journey.trip.returnDate.formatted(date: .abbreviated, time: .omitted)).font(.subheadline)
                    Text(store.connecting ? t("Есть пересадка", "Includes a connection", "Ulanish reysi bor", "Уланиш рейси бор") : t("Прямые рейсы", "Nonstop flights", "To‘g‘ridan-to‘g‘ri reyslar", "Тўғридан-тўғри рейслар")).font(.subheadline.weight(.semibold))
                    Text(IumrahPackageDisplayPrices.money(quote.totalPackagePrice, currency: quote.currency, language: settings.language)).font(.largeTitle.bold())
                    Text(t("За всех путешественников", "Total for all travelers", "Barcha sayohatchilar uchun jami", "Барча саёҳатчилар учун жами")).font(.caption).foregroundStyle(.secondary)
                    Text(IumrahPackageDisplayPrices.money(quote.pricePerPerson, currency: quote.currency, language: settings.language) + " · " + t("на одного паломника", "per pilgrim", "bir ziyoratchi uchun", "бир зиёратчи учун"))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Text(t("Наличие и стоимость проверим после заявки, до оплаты.", "Availability and final price will be confirmed manually before payment.", "Mavjudlik va yakuniy narx to‘lovdan oldin tasdiqlanadi.", "Мавжудлик ва якуний нарх тўловдан олдин тасдиқланади.")).font(.caption).foregroundStyle(.secondary)
                }.iumrahCard()
            }
            if let error = store.error {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t("Не удалось собрать пакет", "We couldn't build a package", "Paketni tayyorlab bo‘lmadi", "Пакетни тайёрлаб бўлмади")).font(.headline)
                    if error.contains("NUITEE_RATE_LIMIT") || error.contains("SMART_HOTEL") || error.contains("SMART_ROOM") {
                        Text(errorText(error)).font(.subheadline).foregroundStyle(.secondary)
                    } else if error.contains("CORE_CUTOVER_PENDING") {
                        Text(t("Сервер бронирований ещё не готов. Попробуйте позже.", "The booking server is not ready yet. Try again later.", "Bronlash serveri hali tayyor emas. Keyinroq urinib ko‘ring.", "Бронлаш сервери ҳали тайёр эмас. Кейинроқ уриниб кўринг.")).font(.subheadline).foregroundStyle(.secondary)
                    } else if error.contains("SMART_AVIASALES_PARTY_FARE_UNAVAILABLE") {
                        Text(t("Не удалось подтвердить тарифы для всей семьи. Попробуйте другой месяц или длительность.", "We could not verify fares for the whole family. Try another month or duration.", "Oilaviy safar uchun tariflarni tasdiqlab bo‘lmadi. Boshqa oy yoki muddatni tanlang.", "Оилавий сафар учун тарифларни тасдиқлаб бўлмади. Бошқа ой ёки муддатни танланг.")).font(.subheadline).foregroundStyle(.secondary)
                    } else { Text(errorText(error)).font(.subheadline).foregroundStyle(.secondary) }
                    Button(t("Изменить параметры", "Edit preferences", "Parametrlarni o‘zgartirish", "Параметрларни ўзгартириш")) { move(error.contains("INVALID_SMART_DURATION") ? .duration : .month); store.clear() }.buttonStyle(IumrahSecondaryButtonStyle())
                }.iumrahCard()
                #if IUMRAH_AI_PILOT
                discussPreferences
                #endif
            }
        }
    }
    private func welcomeFeature(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 12) { stepIcon(symbol, size: 44); Text(title).font(.subheadline.weight(.medium)); Spacer(minLength: 0) }
    }
    private func cityTitle(_ city: String) -> String {
        city == "madinah" ? t("Медина", "Madinah", "Madina", "Мадина") : t("Мекка", "Makkah", "Makka", "Макка")
    }
    private func flightCard(_ flight: FlightOffer) -> some View {
        TripSummaryFlightOverview(offer: flight,
            outbound: store.flightPreview.first { $0.direction == .outbound },
            inbound: store.flightPreview.first { $0.direction == .inbound },
            travelers: store.preferences.adults + store.preferences.childAges.count, language: settings.language,
            title: flight.direction == .outbound ? t("Рейс туда", "Outbound", "Borish reysi", "Бориш рейси") : t("Обратный рейс", "Return", "Qaytish reysi", "Қайтиш рейси"))
            .iumrahCard()
    }
    @ViewBuilder private func hotelGroup(_ city: String) -> some View {
        let rooms = store.roomPreview.filter { $0.city == city }
        if !rooms.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                TripSummaryHotelOverview(rooms: rooms, language: settings.language, confirmedTotal: store.hotelTotal(city: city))
                if store.reviewReady { editButton(t("Изменить отель и номера", "Change hotel and rooms", "Mehmonxona va xonalarni o‘zgartirish", "Меҳмонхона ва хоналарни ўзгартириш"), kind: .hotel(city)) }
            }.iumrahCard()
        }
    }
    private func openEditor(_ kind: SmartConfiguratorStore.EditKind) {
        guard pendingEdit == nil, let candidate = store.makeEditJourney() else { return }
        editJourney = candidate
        editKind = kind
        showEditor = true
    }

    private func commitEditor(_ candidate: JourneyStore) {
        guard pendingEdit == nil else { return }
        pendingKind = editKind
        pendingEdit = candidate
        showEditor = false
        editRevision += 1
    }

    private func editButton(_ label: String, kind: SmartConfiguratorStore.EditKind) -> some View {
        Button { openEditor(kind) } label: {
            HStack { Text(label); Spacer(); Image(systemName: "chevron.right") }
                .font(.subheadline.weight(.semibold)).padding(14)
                .frame(minHeight: 44)
                .background(Color.iumrahRaisedBackground, in: Capsule())
        }.buttonStyle(.plain).disabled(store.busy || pendingEdit != nil)
    }

    private func transferCard(_ vehicle: TransferVehicleKind) -> some View {
        TripSummaryVehicleOverview(vehicle: vehicle, language: settings.language)
            .iumrahCard()
    }

    private func smartTransferPicker(_ candidate: JourneyStore) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                IumrahJourneyHeader {
                    Text(t("Выберите автомобиль", "Choose a vehicle", "Avtomobilni tanlang", "Автомобилни танланг"))
                        .font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(TransferVehicleKind.allCases) { vehicle in
                    Button {
                        candidate.chooseTransferVehicle(vehicle)
                        commitEditor(candidate)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            transferCard(vehicle)
                            if candidate.selectedTransferVehicle == vehicle {
                                Label(t("Текущий автомобиль", "Current vehicle", "Joriy avtomobil", "Жорий автомобил"), systemImage: "checkmark.circle.fill")
                                    .font(.caption.weight(.semibold)).padding(.horizontal, 16)
                            }
                            if vehicle.passengerCapacity < candidate.trip.travelerCount {
                                Text(t("Недостаточно мест", "Not enough seats", "Joy yetarli emas", "Жой етарли эмас"))
                                    .font(.caption).padding(.horizontal, 16)
                            }
                        }
                    }.buttonStyle(.plain).disabled(vehicle.passengerCapacity < candidate.trip.travelerCount)
                    .padding(.horizontal, 18)
                }
            }.padding(.bottom, 24)
        }.background(Color.iumrahPageBackground)
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
    }

    private func errorText(_ error: String, replacing: Bool = false) -> String {
        if error == "SMART_RETRY_READY" {
            return t("Пауза закончилась. Можно повторить поиск.", "You can retry your search now.", "Endi qidiruvni takrorlash mumkin.", "Энди қидирувни такрорлаш мумкин.")
        }
        if error.contains("NUITEE_RATE_LIMIT") {
            if let deadline = store.retryAt, store.retryPaused {
                let when = deadline.formatted(.dateTime.day().month().hour().minute().second().locale(Locale(identifier: settings.language.localeIdentifier)))
                return t("Сервис отелей ограничил запросы. Повторить поиск можно после ", "The hotel service has limited requests. Retry after ", "Mehmonxona xizmati so‘rovlarni chekladi. Qayta qidirish vaqti — ", "Меҳмонхона хизмати сўровларни чеклади. Қайта қидириш вақти — ") + when
            }
            let hint = t("Сервис отелей временно ограничил запросы. Попробуйте позже.", "The hotel service has paused new requests. Try again later.", "Mehmonxona so‘rovlari vaqtincha cheklangan. Keyinroq urinib ko‘ring.", "Меҳмонхона сўровлари вақтинча чекланган. Кейинроқ уриниб кўринг.")
            return hint
        }
        if replacing { return t("Не удалось подтвердить изменение и новую стоимость. Предыдущий пакет сохранён.", "Could not confirm the change and new price. Your previous package is unchanged.", "O‘zgarish va yangi narxni tasdiqlab bo‘lmadi. Oldingi paket saqlandi.", "Ўзгариш ва янги нархни тасдиқлаб бўлмади. Олдинги пакет сақланди.") }
        if error.contains("SMART_HOTEL_NETWORK") { return t("Сервис тарифов временно не отвечает. Повторите поиск.", "Hotel rates are temporarily unavailable. Retry the search.", "Tarif xizmati vaqtincha ishlamayapti. Qayta urinib ko‘ring.", "Тариф хизмати вақтинча ишламаяпти. Қайта уриниб кўринг.") }
        if error.contains("SMART_ROOM") || error.contains("SMART_HOTEL") { return t("Не найден подходящий номер с доступным тарифом. Измените месяц или категорию.", "No suitable room with an available rate was found. Change the month or category.", "Mos tarifli xona topilmadi. Oy yoki toifani o‘zgartiring.", "Мос тарифли хона топилмади. Ой ёки тоифани ўзгартиринг.") }
        if error == "SMART_NO_MATCHING_FLIGHTS" { return t("Подходящих рейсов нет. Попробуйте другой месяц или срок поездки.", "No matching flights. Try another month or trip length.", "Mos reys topilmadi. Boshqa oy yoki muddatni tanlang.", "Мос рейс топилмади. Бошқа ой ёки муддатни танланг.") }
        if error == "SMART_NETWORK" { return t("Не удалось связаться с сервером. Проверьте подключение и повторите поиск.", "Could not reach the server. Check your connection and retry.", "Serverga ulanib bo‘lmadi. Ulanishni tekshirib, qayta urinib ko‘ring.", "Серверга уланиб бўлмади. Уланишни текшириб, қайта уриниб кўринг.") }
        if error == "INVALID_SMART_DURATION" { return t("Выберите доступную длительность поездки.", "Choose an available trip length.", "Mavjud muddatni tanlang.", "Мавжуд муддатни танланг.") }
        return t("Сейчас не удалось проверить все условия. Повторите поиск позже или обратитесь в поддержку.", "We could not verify all details. Retry later or contact support.", "Barcha shartlarni tekshirib bo‘lmadi. Keyinroq urinib ko‘ring yoki yordam so‘rang.", "Барча шартларни текшириб бўлмади. Кейинроқ уриниб кўринг ёки ёрдам сўранг.")
    }
    private func progressRow(_ progress: SmartConfiguratorStore.Progress, title: String, symbol: String) -> some View {
        let done = store.progress.rawValue > progress.rawValue
        return Group { if store.progress.rawValue >= progress.rawValue { HStack(spacing: 12) {
            stepIcon(symbol, size: 46)
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(done || store.progress == progress ? .primary : .secondary)
            Spacer()
            if done { Image(systemName: "checkmark.circle.fill") }
            else if store.busy && store.progress == progress { ProgressView() }
            else { Image(systemName: "circle").foregroundStyle(.tertiary) }
        }.accessibilityElement(children: .combine).transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : 8))) } }
    }
    private func choice(title: String, subtitle: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button { action(); IumrahHaptics.selection() } label: {
            IumrahDiscoveryChoiceLabel(title: title, subtitle: subtitle, selected: selected)
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
    private var footerTitle: String {
        switch step {
        case .welcome: return t("Начать", "Get started", "Boshlash", "Бошлаш")
        case .category: return t("Собрать мою Умру", "Build my Umrah", "Umramni tayyorlash", "Умрамни тайёрлаш")
        case .assembly:
            if store.busy || store.replacingCity != nil || pendingEdit != nil { return t("Собираем поездку…", "Building your trip…", "Safarni tayyorlayapmiz…", "Сафарни тайёрлаяпмиз…") }
            if store.reviewReady { return t("Посмотреть пакет", "Review package", "Paketni ko‘rish", "Пакетни кўриш") }
            return t("Повторить поиск", "Retry search", "Qayta qidirish", "Қайта қидириш")
        default: return t("Продолжить", "Continue", "Davom etish", "Давом этиш")
        }
    }
    private var footer: some View {
        IumrahDiscoveryFooter {
        VStack(spacing: IumrahFoundation.Space.sm) {
            if step == .assembly, store.reviewReady, let journey = store.result, let quote = journey.quote {
                HStack {
                    Text(t("Итого за всех", "Total", "Jami", "Жами")).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text(IumrahPackageDisplayPrices.money(quote.totalPackagePrice, currency: quote.currency, language: settings.language)).font(.title3.bold()).monospacedDigit()
                }
                HStack {
                    Text(t("На одного паломника", "Per pilgrim", "Bir ziyoratchi uchun", "Бир зиёратчи учун")).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text(IumrahPackageDisplayPrices.money(quote.pricePerPerson, currency: quote.currency, language: settings.language)).font(.subheadline.weight(.semibold)).monospacedDigit()
                }
            }
            stepProgress
            Button {
                if step == .assembly {
                    if store.reviewReady { openReview() }
                    else if !store.busy { store.clear(); runID += 1 }
                }
                else { next() }
            } label: {
                Text(footerTitle)

            }.buttonStyle(IumrahPrimaryButtonStyle()).disabled(step == .assembly ? (store.busy || store.replacingCity != nil || (store.retryPaused && !store.reviewReady) || pendingEdit != nil) : !canContinue)
             .opacity((step == .assembly ? (store.busy || store.replacingCity != nil || (store.retryPaused && !store.reviewReady) || pendingEdit != nil) : !canContinue) ? 0.45 : 1)
        }
        }
    }
    private func saveActivity() {
        guard historyInitialized, !suppressHistory, step != .welcome,
              historyOwner == HomePersonalizationStore.owner(account) else { return }
        HomePersonalizationStore.shared.saveSmart(.init(preferences: store.preferences, step: step.rawValue,
            wasAssembled: store.reusableReview), owner: historyOwner)
    }
    private func move(_ value: Step) {
        step = value
        IumrahHaptics.selection()
    }
    private func next() {
        guard let index = steps.firstIndex(of: step), index+1 < steps.count else { return }
        let next = steps[index+1]
        if next == .assembly {
            guard SmartConfiguratorPreferences.allowedDays.contains(store.preferences.duration) else {
                move(.duration)
                return
            }
            if store.reusableReview {
                move(.assembly)
                openReview()
                return
            }
            store.clear()
            runID += 1
        }
        move(next)
    }
    private func previous() {
        guard !store.busy, store.replacingCity == nil, let index = steps.firstIndex(of: step), index > 0 else { return }
        move(steps[index-1])
    }
}

/// Optional dismissal hook used only by the Smart modal after a real booking.
private struct SmartBookingDoneKey: EnvironmentKey { static let defaultValue: (() -> Void)? = nil }
extension EnvironmentValues {
    var smartBookingDone: (() -> Void)? {
        get { self[SmartBookingDoneKey.self] }
        set { self[SmartBookingDoneKey.self] = newValue }
    }
}

struct SmartConfiguratorHomeCard: View {
    @EnvironmentObject private var settings: AppSettingsStore
    let onOpen: () -> Void
    init(onOpen: @escaping () -> Void) { self.onOpen = onOpen }
    var body: some View {
        Button(action: onOpen) {
            IumrahHomeOrbitCard(title: IumrahServiceLabels.smart(settings.language))
        }.buttonStyle(.plain).accessibilityIdentifier("iumrah.smart.home")
    }
}


private struct SmartDiscoveryIconSurface: ViewModifier {
    let interactive: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if interactive { content.background(Color.iumrahRaisedBackground, in: Circle()).contentShape(Circle()) }
        else { content.background(Color.iumrahRaisedBackground, in: Circle()) }
    }
}
