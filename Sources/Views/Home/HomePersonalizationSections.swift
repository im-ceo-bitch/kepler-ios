import SwiftUI

/// These additive Home sections use the current app's navigation, supplier models
/// and Rewards dashboard. No price, membership tier or offer is synthesized.
private struct HomeSectionCopy {
    let language: AppSettingsStore.Language
    func t(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        IumrahServiceLabels.text(language, ru, en, uz, cy)
    }
    func month(_ value: Date) -> String {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return formatter.string(from: value)
    }
    func date(_ value: Date) -> String {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.dateStyle = .medium; formatter.timeStyle = .none
        return formatter.string(from: value)
    }
}

private struct HomeSmallCard<Content: View>: View {
    let symbol: String
    let label: String
    var color: Color = .blue
    let content: Content
    init(symbol: String, label: String, color: Color = .blue, @ViewBuilder content: () -> Content) {
        self.symbol = symbol; self.label = label; self.color = color; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(color).frame(width: 42, height: 42)
                    .iumrahGlass(in: Circle(), allowsStaticGlass: true)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(2)
            content
            Spacer(minLength: 0)
        }
        .padding(15).frame(width: 220, height: 184, alignment: .topLeading)
        .foregroundStyle(.primary)
        .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Color.primary.opacity(0.06)) }
        .contentShape(RoundedRectangle(cornerRadius: 22))
    }
}

struct HomeRecentActivitySection: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var bookings: BookingStore
    @ObservedObject private var history = HomePersonalizationStore.shared
    let resumeSmart: (HomeSmartDraft) -> Void
    let repeatFlight: (TripDraft) -> Void
    private var c: HomeSectionCopy { .init(language: settings.language) }
    private var activity: HomeActivitySnapshot { history.snapshot(owner: HomePersonalizationStore.owner(account)) }
    private var active: StoredBookingSession? {
        guard account.isAuthenticated else { return nil }
        guard let session = bookings.journeyOperationalSession, session.journeyCandidate.status.isActive,
              bookings.journeySessions(accountToken: account.bearerToken).contains(where: { $0.id == session.id }) else { return nil }
        return session
    }
    var body: some View {
        let data = activity
        if data.smart != nil || data.flightSearch != nil || !data.hotels.isEmpty || active != nil {
            VStack(alignment: .leading, spacing: 12) {
                IumrahHomeSectionHeader(title: c.t("Недавние действия", "Recent activity", "So‘nggi harakatlar", "Сўнгги ҳаракатлар"), symbol: "clock.arrow.circlepath")
                IumrahHomeStorefrontShelf {
                    if let booking = active {
                        Button { chrome.openBooking(id: booking.id) } label: {
                            IumrahHomeStorefrontCard(image: "GiftCardJourney", eyebrow: c.t("Ваша поездка", "Your journey", "Safaringiz", "Сафарингиз"), title: "\(booking.booking.input.originCode) → \(booking.booking.input.arrivalAirportCode)", subtitle: L10n.status(booking.effectiveStatus, settings.language) + " · " + booking.displayBookingNumber, compact: true, symbol: "suitcase")
                        }.buttonStyle(.plain)
                    }
                    if let draft = data.smart {
                        Button { resumeSmart(draft) } label: {
                            IumrahHomeStorefrontCard(image: "IumrahConfiguratorHero", eyebrow: c.t("Продолжить сборку", "Resume planning", "Tuzishni davom ettirish", "Тузишни давом эттириш"), title: IumrahServiceLabels.smart(settings.language), subtitle: c.month(draft.preferences.month) + " · " + String(draft.preferences.duration) + " " + c.t("дн.", "days", "kun", "кун"), compact: true, symbol: "sparkles")
                        }.buttonStyle(.plain)
                    }
                    if let trip = data.flightSearch {
                        Button { repeatFlight(trip) } label: {
                            IumrahHomeStorefrontCard(image: "IumrahFlightsHomeCard", eyebrow: c.t("Недавний поиск", "Recent search", "So‘nggi qidiruv", "Сўнгги қидирув"), title: "\(trip.originCode) → \(trip.outboundDestinationCode)", subtitle: c.date(trip.departureDate), compact: true, symbol: "airplane")
                        }.buttonStyle(.plain)
                    }
                    ForEach(data.hotels.prefix(4)) { visit in
                        NavigationLink { HomeRecentHotelDestination(visit: visit) } label: {
                            IumrahHomeEditorialCard(eyebrow: c.t("Просмотренный отель", "Viewed hotel", "Ko‘rilgan mehmonxona", "Кўрилган меҳмонхона"), title: visit.hotel.name, subtitle: String(repeating: "★", count: max(0, visit.hotel.roundedStars)), compact: true, symbol: "bed.double") {
                                HotelCachedImage(rawURL: visit.hotel.coverImageURL, thumbnailPixelDimension: 420)
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }.accessibilityIdentifier("iumrah.home.recent")
        }
    }
}

struct HomeRecentHotelDestination: View {
    let visit: HomeHotelVisit
    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let checkin = max(visit.checkin, Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today)
        NuiteeHotelDetailView(hotel: visit.hotel, checkin: checkin, nights: max(1, visit.nights), adults: max(1, visit.adults), sandbox: visit.sandbox)
    }
}

struct HomeDestinationsSection: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    private var c: HomeSectionCopy { .init(language: settings.language) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            IumrahHomeSectionHeader(title: c.t("Ваше следующее путешествие", "Your next journey", "Keyingi safaringiz", "Кейинги сафарингиз"), symbol: "mappin.and.ellipse")
            IumrahHomeStorefrontShelf {
                city("makkah", image: "MakkahBackground", title: c.t("Мекка", "Makkah", "Makka", "Макка"), subtitle: c.t("Совершите Умру", "Perform Umrah", "Umra ziyorati", "Умра зиёрати"))
                city("madinah", image: "ZiyaratQuba1", title: c.t("Медина", "Madinah", "Madina", "Мадина"), subtitle: c.t("Город Пророка ﷺ", "City of the Prophet ﷺ", "Payg‘ambarimiz ﷺ shahri", "Пайғамбаримиз ﷺ шаҳри"))
                NavigationLink { JourneyTravelInfoScreen(initialPage: .prayer) } label: {
                    IumrahHomeStorefrontCard(image: "MakkahBackground", eyebrow: "Ваше поклонение", title: "Время молитв", subtitle: "Расписание в Мекке и Медине", compact: true)
                }.buttonStyle(.plain)
                NavigationLink { JourneyTravelInfoScreen(initialPage: .weather) } label: {
                    IumrahHomeStorefrontCard(image: "ZiyaratQuba1", eyebrow: "Подготовка", title: "Погода", subtitle: "Прогноз для Мекки и Медины", compact: true)
                }.buttonStyle(.plain)
            }
        }
    }
    private func city(_ city: String, image: String, title: String, subtitle: String) -> some View {
        Button {
            let day = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
            chrome.findHotels(.init(city: city, checkin: day, nights: 7, adults: 2))
        } label: {
            IumrahHomeStorefrontCard(image: image, eyebrow: c.t("Направления", "Destinations", "Yo‘nalishlar", "Йўналишлар"), title: title, subtitle: subtitle)
                .accessibilityIdentifier("iumrah.home.destination.\(city)")
        }.buttonStyle(.plain).foregroundStyle(.primary)
    }
}

struct HomeRewardsOffersSection: View {
    var showsRewards = true
    var showsOffers = true
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.iumrahTabIsActive) private var activeTab
    @State private var dashboard: IumrahFriendsDashboard?
    @State private var owner: String?
    @State private var loadedAt: Date?
    private var c: HomeSectionCopy { .init(language: settings.language) }
    private var live: IumrahFriendsDashboard? { account.isAuthenticated && owner == account.bearerToken ? dashboard : nil }
    private var tier: String? {
        guard let tier = live?.tier, ["member", "plus", "elite"].contains(tier.lowercased()) else { return nil }
        return tier.capitalized
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsRewards || showsOffers {
                IumrahHomeSectionHeader(title: c.t("Бонусы и привилегии", "Benefits and offers", "Bonuslar va imtiyozlar", "Бонуслар ва имтиёзлар"), symbol: "gift")
                IumrahHomeStorefrontShelf {
                    if showsRewards {
                        if account.isAuthenticated {
                            NavigationLink { IumrahRewardsVisualPage(language: settings.language) } label: { tierCard }.buttonStyle(.plain)
                            NavigationLink { IumrahFriendsVisualPage(language: settings.language) } label: { referralCard }.buttonStyle(.plain)
                        } else {
                            Button { chrome.navigate(to: .account) } label: { tierCard }.buttonStyle(.plain)
                            Button { chrome.navigate(to: .account) } label: { referralCard }.buttonStyle(.plain)
                        }
                    }
                    if showsOffers {
                        if live?.invitation != nil {
                            NavigationLink { IumrahFriendsVisualPage(language: settings.language) } label: { offerCard }.buttonStyle(.plain)
                        } else if account.isAuthenticated {
                            NavigationLink { IumrahRewardsVisualPage(language: settings.language) } label: { offerCard }.buttonStyle(.plain)
                        } else {
                            Button { chrome.navigate(to: .account) } label: { offerCard }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .task(id: "\(account.iumrahID ?? "guest")-\(activeTab)") {
            guard activeTab else { return }
            await load()
        }
    }
    private var tierCard: some View {
        IumrahHomeOrbitCard(title: c.t("Ваши привилегии", "Your benefits", "Imtiyozlaringiz", "Имтиёзларингиз"), services: [.init(id: "star", symbol: "star.fill"), .init(id: "gift", symbol: "gift.fill"), .init(id: "crown", symbol: "crown.fill")])
    }
    private var referralCard: some View {
        IumrahHomeOrbitCard(title: c.t("Пригласите друга", "Invite a friend", "Do‘stingizni taklif qiling", "Дўстингизни таклиф қилинг"), centerText: "$100", services: [.init(id: "friends", symbol: "person.2.fill"), .init(id: "gift", symbol: "gift.fill")])
            .accessibilityHint(c.t("Бонус при выполнении условий программы", "Reward subject to program terms", "Bonus dastur shartlariga muvofiq", "Бонус дастур шартларига мувофиқ"))
    }
    private var offerCard: some View {
        IumrahHomeOrbitCard(title: c.t("Специальные предложения", "Special offers", "Maxsus takliflar", "Махсус таклифлар"), services: [.init(id: "tag", symbol: "tag.fill"), .init(id: "percent", symbol: "percent"), .init(id: "gift", symbol: "gift.fill")])
    }
    @MainActor private func load() async {
        guard account.isAuthenticated, let token = account.bearerToken else { dashboard = nil; owner = nil; return }
        if owner != token { dashboard = nil; loadedAt = nil; owner = token }
        if let loadedAt, Date().timeIntervalSince(loadedAt) < 60 { return }
        do {
            let response = try await account.rewardsDashboard()
            guard !Task.isCancelled, account.isAuthenticated, account.bearerToken == token else { return }
            dashboard = response; loadedAt = Date()
        } catch {
            guard !Task.isCancelled, account.bearerToken == token else { return }
            dashboard = nil; loadedAt = Date()
        }
    }
}

/// Offers are real server snapshots; missing durations open the actual Smart flow.
struct HomeAvailablePackagesSection: View {
    @EnvironmentObject private var journey: JourneyStore
    @EnvironmentObject private var settings: AppSettingsStore
    private var c: HomeSectionCopy { .init(language: settings.language) }
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.iumrahTabIsActive) private var activeTab
    @State private var rankedPackages: [Int: [StorefrontServerPackageSnapshot]] = [:]
    @State private var loadedOrigin: String?
    @State private var requestedDuration: Int? = nil
    @State private var isLoading = false
    @State private var failed = false
    @State private var incomplete = false
    @State private var retryRevision = 0
    @State private var requestID = UUID()
    var refreshRevision = 0
    let changeOrigin: () -> Void
    let startSmart: (Int) -> Void

    init(refreshRevision: Int = 0, changeOrigin: @escaping () -> Void, startSmart: @escaping (Int) -> Void) {
        self.refreshRevision = refreshRevision; self.changeOrigin = changeOrigin; self.startSmart = startSmart
    }
    private var origin: String { journey.trip.originCode }
    private var originZone: TimeZone { FlightReferenceCatalog.timeZone(for: origin) ?? .current }
    private var originTitle: String { journey.trip.originAirport?.city ?? FlightReferenceCatalog.airport(origin)?.city ?? origin }
    private var visiblePackages: [StorefrontServerPackageSnapshot] {
        guard loadedOrigin == origin else { return [] }
        return rankedPackages[requestedDuration ?? 0] ?? []
    }
    private func rankPackages(_ packages: [StorefrontServerPackageSnapshot], origin: String, zone: TimeZone, now: Date) -> [Int: [StorefrontServerPackageSnapshot]] {
        var byID: [String: StorefrontServerPackageSnapshot] = [:]
        var eligible: [IumrahDiscoveryPolicy.Offer] = []
        for item in packages {
            let offer = IumrahDiscoveryPolicy.Offer(id: item.id, origin: item.originCode,
                outboundOrigin: item.outbound.origin, inboundDestination: item.inbound.destination,
                startDay: String(item.startDate.prefix(10)), endDay: String(item.endDate.prefix(10)),
                days: item.totalDays, status: item.status, currency: item.currency,
                price: item.pricePerPerson, direct: item.outbound.stops == 0 && item.inbound.stops == 0)
            guard IumrahDiscoveryPolicy.eligible(offer, origin: origin, now: now, timeZone: zone),
                  ["JED", "MED"].contains(item.outbound.destination.uppercased()),
                  ["JED", "MED"].contains(item.inbound.origin.uppercased()),
                  let departure = IumrahDiscoveryPolicy.timestamp(item.outbound.departureAt), departure > now,
                  let inbound = IumrahDiscoveryPolicy.timestamp(item.inbound.departureAt), inbound > departure,
                  byID[item.id] == nil else { continue }
            byID[item.id] = item
            eligible.append(offer)
        }
        return Dictionary(uniqueKeysWithValues: ([0] + IumrahDiscoveryPolicy.durations).map { days in
            (days, IumrahDiscoveryPolicy.ranked(eligible, duration: days == 0 ? nil : days).compactMap { byID[$0.id] })
        })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            IumrahHomeSectionHeader(title: c.t("Ваша индивидуальная умра", "Your independent Umrah", "Individual umrangiz", "Индивидуал умрангиз"), subtitle: c.t("Прямые рейсы и готовые пакеты на ближайшие 60 дней.", "Direct flights and packages for the next 60 days.", "Keyingi 60 kun uchun to‘g‘ri reyslar va paketlar.", "Кейинги 60 кун учун тўғри рейслар ва пакетлар."))
            originControl
            durationFilter
            if isLoading || loadedOrigin != origin {
                IumrahDiscoveryStatus(kind: .loading, title: c.t("Загружаем предложения", "Loading offers", "Takliflar yuklanmoqda", "Таклифлар юкланмоқда"), detail: originTitle)
            } else {
                let items = visiblePackages
                if !items.isEmpty {
                    IumrahHomeStorefrontShelf {
                        ForEach(items) { item in
                            Button {
                                guard loadedOrigin == origin, let departure = IumrahDiscoveryPolicy.timestamp(item.outbound.departureAt), departure > Date() else {
                                    retryRevision &+= 1; return
                                }
                                chrome.openPackage(id: item.id)
                            } label: { packageCard(item) }.buttonStyle(.plain)
                        }
                    }
                }
                if failed || incomplete {
                    IumrahDiscoveryStatus(kind: .failed, title: failed ? c.t("Не удалось загрузить предложения", "Could not load offers", "Takliflar yuklanmadi", "Таклифлар юкланмади") : c.t("Часть предложений пока недоступна", "Some offers are unavailable", "Ayrim takliflar mavjud emas", "Айрим таклифлар мавжуд эмас"),
                        symbol: "wifi.exclamationmark", actionTitle: c.t("Обновить предложения", "Refresh offers", "Takliflarni yangilash", "Таклифларни янгилаш"), action: { retryRevision &+= 1 })
                } else if items.isEmpty {
                    IumrahDiscoveryStatus(kind: .empty, title: c.t("Нет опубликованных пакетов", "No published packages", "E’lon qilingan paketlar yo‘q", "Эълон қилинган пакетлар йўқ"), detail: c.t("Соберите поездку по своим датам и составу семьи.", "Build a trip for your dates and family.", "Oilangiz va sanalaringiz uchun safar tuzing.", "Оилангиз ва саналарингиз учун сафар тузинг."))
                }
                Button(requestedDuration.map { c.t("Собрать умру на \(durationTitle($0))", "Build Umrah · \(durationTitle($0))", "Umrani tuzish · \(durationTitle($0))", "Умрани тузиш · \(durationTitle($0))") } ?? c.t("Собрать индивидуальную умру", "Build your Umrah", "Umrangizni tuzing", "Умрангизни тузинг")) {
                    startSmart(requestedDuration ?? 7)
                }.buttonStyle(IumrahPrimaryButtonStyle())
            }
        }
        .accessibilityIdentifier("iumrah.discovery.packages")
        .task(id: "\(origin)-\(activeTab)-\(refreshRevision)-\(retryRevision)") {
            guard activeTab else { return }
            await load(force: refreshRevision > 0 || retryRevision > 0)
        }
    }
    private var originControl: some View {
        Button(action: changeOrigin) {
            HStack(alignment: .center, spacing: IumrahFoundation.Space.sm) {
                Image(systemName: "airplane.departure").font(.title3).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                    Text(c.t("Город вылета", "Departure city", "Jo‘nash shahri", "Жўнаш шаҳри")).font(.caption).foregroundStyle(.secondary)
                    Text("\(originTitle) · \(origin)").font(IumrahType.cardTitle)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
            }.foregroundStyle(Color.primary).frame(minHeight: 44).iumrahLiveInformationCard()
        }.buttonStyle(.plain)
    }
    private func durationTitle(_ days: Int) -> String {
        c.t(IumrahDiscoveryPolicy.durationTitle(days), "\(days) days", "\(days) kun", "\(days) кун")
    }
    private var durationFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filter(nil, title: c.t("Все", "All", "Barchasi", "Барчаси"))
                ForEach(IumrahDiscoveryPolicy.durations, id: \.self) { days in
                    filter(days, title: durationTitle(days))
                }
            }.padding(.vertical, 3)
        }
    }
    private func filter(_ days: Int?, title: String) -> some View {
        Button { requestedDuration = days } label: {
            IumrahDiscoveryFilterLabel(title: title, selected: requestedDuration == days)
        }.buttonStyle(.plain).accessibilityAddTraits(requestedDuration == days ? .isSelected : [])
    }
    private func packageCard(_ item: StorefrontServerPackageSnapshot) -> some View {
        let format = DateFormatter(); format.locale = Locale(identifier: settings.language.localeIdentifier); format.timeZone = originZone; format.dateFormat = "d MMM"
        let start = IumrahDiscoveryPolicy.date(String(item.startDate.prefix(10)), timeZone: originZone).map { format.string(from: $0) } ?? String(item.startDate.prefix(10))
        let end = IumrahDiscoveryPolicy.date(String(item.endDate.prefix(10)), timeZone: originZone).map { format.string(from: $0) } ?? String(item.endDate.prefix(10))
        let dates = start + " — " + end
        let price = item.pricePerPerson?.formatted(.currency(code: "USD").locale(Locale(identifier: settings.language.localeIdentifier))) ?? ""
        let party = item.configuration.map { config in c.t(" · \(config.adults + config.children + config.infants) чел. в расчёте", " · \(config.adults + config.children + config.infants) guests quoted", " · \(config.adults + config.children + config.infants) kishi hisobda", " · \(config.adults + config.children + config.infants) киши ҳисобда") } ?? c.t(" · базовый расчёт", " · base quote", " · asosiy hisob", " · асосий ҳисоб")
        let estimate = item.isEstimated ? c.t("Ориентир: ", "Estimate: ", "Taxmin: ", "Тахмин: ") : ""
        return IumrahHomeEditorialCard(eyebrow: dates, title: c.t("Умра на \(durationTitle(item.totalDays))", "Umrah · \(durationTitle(item.totalDays))", "Umra · \(durationTitle(item.totalDays))", "Умра · \(durationTitle(item.totalDays))"),
            subtitle: estimate + price + c.t(" / чел.", " / person", " / kishi", " / киши") + party + c.t(" · требует проверки", " · subject to confirmation", " · tasdiqlash kerak", " · тасдиқлаш керак")) {
            if !item.imageUrl.isEmpty { HotelCachedImage(rawURL: item.imageUrl, thumbnailPixelDimension: 600) }
            else { Image("MakkahBackground").resizable().scaledToFill() }
        }
    }
    @MainActor private func load(force: Bool) async {
        let code = origin, id = UUID()
        requestID = id
        isLoading = true
        if loadedOrigin != code { rankedPackages = [:]; loadedOrigin = nil }
        defer { if requestID == id { isLoading = false } }
        let result = await HomePublicContentCache.shared.packages(origin: code, force: force)
        guard !Task.isCancelled, requestID == id, origin == code else { return }
        rankedPackages = rankPackages(result.values, origin: code, zone: originZone, now: Date()); loadedOrigin = code
        failed = result.failed; incomplete = result.incomplete
    }
}

struct HomeRecommendedHotelsSection: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var chrome: AppChromeStore
    @ObservedObject private var history = HomePersonalizationStore.shared
    @Environment(\.iumrahTabIsActive) private var activeTab
    @State private var recommendations: [HomeHotelVisit] = []
    @State private var loadedKey: String?
    private var c: HomeSectionCopy { .init(language: settings.language) }
    private var recent: HomeHotelVisit? { history.snapshot(owner: HomePersonalizationStore.owner(account)).hotels.first }
    private var city: String { recent?.hotel.city.lowercased() == "madinah" ? "madinah" : "makkah" }
    private var key: String { (HomePersonalizationStore.owner(account) ?? "unknown") + "-" + city + "-" + (recent?.id ?? "default") }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            IumrahHomeSectionHeader(title: c.t("Рекомендуемые отели", "Recommended hotels", "Tavsiya etilgan mehmonxonalar", "Тавсия этилган меҳмонхоналар"))
            if loadedKey == key && !recommendations.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(recommendations) { visit in
                            NavigationLink { HomeRecentHotelDestination(visit: visit) } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HotelCachedImage(rawURL: visit.hotel.coverImageURL, thumbnailPixelDimension: 420).frame(height: 110).clipped().clipShape(RoundedRectangle(cornerRadius: 13))
                                    Text(visit.hotel.name).font(.subheadline.bold()).lineLimit(2)
                                    Text(String(repeating: "★", count: visit.hotel.roundedStars)).font(.caption).foregroundStyle(.secondary)
                                    if let rating = visit.hotel.rating { Text(rating.formatted(.number.precision(.fractionLength(1)))).font(.caption.bold()) }
                                    Spacer(minLength: 0)
                                }.padding(10).frame(width: 205, height: 202, alignment: .topLeading).foregroundStyle(.primary)
                                    .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 22))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            Button {
                let date = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
                chrome.findHotels(.init(city: city, checkin: date, nights: 7, adults: 2))
            } label: {
                HStack { Text(c.t("Посмотреть все отели", "View all hotels", "Barcha mehmonxonalar", "Барча меҳмонхоналар")).font(.subheadline.weight(.semibold)); Spacer(); Image(systemName: "chevron.right") }
                    .padding(16).foregroundStyle(.primary).background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 18))
            }.buttonStyle(.plain)
        }
        .task(id: "\(key)-\(activeTab)") { if activeTab { await loadCached() } }
    }
    @MainActor private func loadCached() async {
        let requestKey = key
        guard loadedKey != requestKey else { return }
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        let date = max(recent?.checkin ?? Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date(), tomorrow)
        let nights = recent?.nights ?? 7; let adults = recent?.adults ?? 2; let city = city
        let source = await HomePublicContentCache.shared.hotels(city: city, checkin: date, nights: nights, adults: adults)
        guard !Task.isCancelled, requestKey == key else { return }
        let hotels = (source?.hotels ?? []).filter { $0.id != recent?.id && $0.coverImageURL != nil }.sorted { ($0.rating ?? 0) > ($1.rating ?? 0) }
        recommendations = Array(hotels.prefix(4)).map { hotel in
            var clean = hotel; clean.minimumRate = nil; clean.rateStatus = nil
            return .init(hotel: clean, checkin: date, nights: nights, adults: adults, sandbox: source?.sandbox ?? true)
        }
        loadedKey = requestKey
    }
}

struct HomeWhyAndPreferencesSection: View {
    var showsWhy = true
    var showsPreferences = true
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @ObservedObject private var history = HomePersonalizationStore.shared
    @State private var expanded = false
    private var c: HomeSectionCopy { .init(language: settings.language) }
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if showsWhy {
            VStack(alignment: .leading, spacing: 12) {
                IumrahHomeSectionHeader(title: c.t("Почему iumrah?", "Why iumrah?", "Nega iumrah?", "Нега iumrah?"))
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        feature("person.2.fill", c.t("С семьёй, без группы", "With family, not a group", "Oila bilan, guruhsiz", "Оила билан, гуруҳсиз"), c.t("Путешествуйте в удобном темпе", "Travel at your own pace", "O‘zingizga qulay sur’atda", "Ўзингизга қулай суръатда"))
                        feature("shippingbox.fill", c.t("Единый пакет", "One package", "Bitta paket", "Битта пакет"), c.t("Рейсы, отели и услуги вместе", "Flights, hotels and services together", "Reys, mehmonxona va xizmatlar birga", "Рейс, меҳмонхона ва хизматлар бирга"))
                        feature("heart.fill", c.t("Персональная поддержка", "Personal support", "Shaxsiy yordam", "Шахсий ёрдам"), c.t("Сопровождение вашей поездки", "Support throughout your journey", "Safaringiz davomida yordam", "Сафарингиз давомида ёрдам"))
                        feature("slider.horizontal.3", c.t("Свобода выбора", "Freedom to choose", "Tanlash erkinligi", "Танлаш эркинлиги"), c.t("Уровень комфорта и маршрут на ваш выбор", "Your comfort level and route", "Qulaylik va yo‘nalishni tanlang", "Қулайлик ва йўналишни танланг"))
                    }
                }
            }
            }
            if showsPreferences {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(c.t("Персональные рекомендации", "Personal recommendations", "Shaxsiy tavsiyalar", "Шахсий тавсиялар"), isOn: Binding(get: { history.enabled }, set: { history.setEnabled($0) }))
                    Text(c.t("Недавние действия хранятся на этом устройстве. Отключение очищает историю рекомендаций, но не удаляет бронирования.", "Recent activity stays on this device. Turning it off clears recommendation history, not bookings.", "Tarix shu qurilmada saqlanadi. O‘chirish bronlarni emas, tavsiyalar tarixini tozalaydi.", "Тарих шу қурилмада сақланади. Ўчириш бронларни эмас, тавсиялар тарихини тозалайди.")).font(.caption).foregroundStyle(.secondary)
                    Button(c.t("Очистить недавние действия", "Clear recent activity", "So‘nggi harakatlarni tozalash", "Сўнгги ҳаракатларни тозалаш")) { history.clear(owner: HomePersonalizationStore.owner(account)) }.buttonStyle(IumrahSecondaryButtonStyle())
                }.padding(.top, 12)
            } label: {
                Label(c.t("Управление рекомендациями", "Manage recommendations", "Tavsiyalarni boshqarish", "Тавсияларни бошқариш"), systemImage: "slider.horizontal.3").font(.subheadline.weight(.semibold))
            }.tint(.primary).padding(16).background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: IumrahHomeCardGeometry.radius))
            }
        }
    }
    private func feature(_ icon: String, _ title: String, _ desc: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.title2).frame(width: 46, height: 46).iumrahGlass(in: Circle(), allowsStaticGlass: true)
            Text(title).font(.headline)
            Text(desc).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }.padding(15).frame(width: 190, height: 168, alignment: .topLeading).background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 22))
    }
}
