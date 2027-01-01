import SwiftUI

/// This view model lives in the second tab. The data source only returns
/// published snapshots. A retry never launches a client-side package scan.
@MainActor
final class IumrahPackageCatalogModel: ObservableObject {
    @Published private(set) var loadedOrigin: String?
    @Published var requestedDuration: Int?
    @Published private(set) var failed = false
    @Published private(set) var incomplete = false
    @Published private var rankedPackages: [Int: [StorefrontServerPackageSnapshot]] = [:]
    private var requestID: UUID?
    private var pendingOrigin: String?

    var items: [StorefrontServerPackageSnapshot] { rankedPackages[requestedDuration ?? 0] ?? [] }

    func load(origin: String, force: Bool = false) async {
        guard !Task.isCancelled else { return }
        if !force && loadedOrigin == origin {
            // A task for a previous airport must not overwrite an already loaded origin.
            if pendingOrigin != origin { requestID = nil; pendingOrigin = nil }
            return
        }
        let id = UUID()
        requestID = id
        pendingOrigin = origin
        defer {
            if requestID == id {
                requestID = nil
                pendingOrigin = nil
            }
        }
        let result = await HomePublicContentCache.shared.packages(origin: origin, force: force)
        guard !Task.isCancelled, requestID == id else { return }
        let zone = FlightReferenceCatalog.timeZone(for: origin) ?? .current
        let now = Date()
        let source = result.failed && loadedOrigin == origin ? (rankedPackages[0] ?? []) : result.values
        let sorted = await Self.rankPackages(source, origin: origin, zone: zone, now: now)
        guard !Task.isCancelled, requestID == id else { return }
        rankedPackages = sorted
        failed = result.failed
        incomplete = result.incomplete
        loadedOrigin = origin
    }

    private nonisolated static func rankPackages(_ packages: [StorefrontServerPackageSnapshot], origin: String, zone: TimeZone, now: Date) async -> [Int: [StorefrontServerPackageSnapshot]] {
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
            (days, IumrahDiscoveryPolicy.ranked(eligible, duration: days == 0 ? nil : days, limit: eligible.count).compactMap { byID[$0.id] })
        })
    }
}

struct IumrahPackageCatalog: View {
    @EnvironmentObject private var journey: JourneyStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.iumrahTabIsActive) private var activeTab
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showsAirportPicker = false
    @ObservedObject var model: IumrahPackageCatalogModel
    let open: (StorefrontServerPackageSnapshot) -> Void
    let startSmart: (Int) -> Void

    private var c: IumrahDashboardCopy { .init(language: settings.language) }
    private var origin: String { journey.trip.originCode }
    private var originZone: TimeZone { FlightReferenceCatalog.timeZone(for: origin) ?? .current }
    private var originTitle: String { journey.trip.originAirport?.city ?? FlightReferenceCatalog.airport(origin)?.city ?? origin }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            IumrahHomeSectionHeader(title: IumrahNavigationCopy.packages(settings.language), symbol: "shippingbox")
            originControl
            durationFilter
            if model.loadedOrigin != origin {
                IumrahDiscoveryStatus(kind: .loading, title: c.t("Загружаем предложения", "Loading offers", "Takliflar yuklanmoqda", "Таклифлар юкланмоқда"), detail: originTitle)
            } else {
                let items = model.items
                if !items.isEmpty {
                    IumrahHomeStorefrontShelf {
                        ForEach(items) { item in
                            Button {
                                guard model.loadedOrigin == origin, let departure = IumrahDiscoveryPolicy.timestamp(item.outbound.departureAt), departure > Date() else {
                                    retry(); return
                                }
                                open(item)
                            } label: { packageCard(item) }.buttonStyle(.plain)
                        }
                    }
                }
                if model.failed || (model.incomplete && !items.isEmpty) {
                    IumrahDiscoveryStatus(kind: .failed, title: model.failed ? c.t("Не удалось загрузить предложения", "Could not load offers", "Takliflar yuklanmadi", "Таклифлар юкланмади") : c.t("Часть предложений пока недоступна", "Some offers are unavailable", "Ayrim takliflar mavjud emas", "Айрим таклифлар мавжуд эмас"),
                        symbol: "wifi.exclamationmark", actionTitle: c.t("Обновить предложения", "Refresh offers", "Takliflarni yangilash", "Таклифларни янгилаш"), action: retry)
                } else if items.isEmpty {
                    IumrahDiscoveryStatus(kind: .empty, title: c.t("Нет опубликованных пакетов", "No published packages", "E’lon qilingan paketlar yo‘q", "Эълон қилинган пакетлар йўқ"), detail: c.t("Соберите поездку по своим датам и составу семьи.", "Build a trip for your dates and family.", "Oilangiz va sanalaringiz uchun safar tuzing.", "Оилангиз ва саналарингиз учун сафар тузинг."))
                }
                Button(model.requestedDuration.map { c.t("Собрать умру на \(durationTitle($0))", "Build Umrah · \(durationTitle($0))", "Umrani tuzish · \(durationTitle($0))", "Умрани тузиш · \(durationTitle($0))") } ?? c.t("Собрать индивидуальную умру", "Build your Umrah", "Umrangizni tuzing", "Умрангизни тузинг")) {
                    startSmart(model.requestedDuration ?? 7)
                }.buttonStyle(IumrahPrimaryButtonStyle())
            }
        }
        .accessibilityIdentifier("iumrah.discovery.packages")
        .sheet(isPresented: $showsAirportPicker) {
            AirportPickerView(selection: $journey.trip.originAirport, fallbackCode: $journey.trip.origin)
                .modifier(IumrahJourneySheetStyle())
        }
        .onChange(of: origin) { _, _ in
            journey.resetAfterTripChange()
            journey.clearStagedUmrahFlights()
        }
        .task(id: activeTab ? origin : nil) {
            guard activeTab else { return }
            await model.load(origin: origin)
        }
    }

    private func retry() {
        let code = origin
        Task { await model.load(origin: code, force: true) }
    }

    private var originControl: some View {
        Button { showsAirportPicker = true } label: {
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
        VStack(alignment: .leading, spacing: 6) {
            let label = c.t("Длительность в днях", "Duration in days", "Davomiyligi, kun", "Давомийлиги, кун")
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            let picker = Picker(label, selection: $model.requestedDuration) {
                Text(c.t("Все", "All", "Barchasi", "Барчаси")).tag(nil as Int?)
                ForEach(IumrahDiscoveryPolicy.durations, id: \.self) { days in
                    Text(String(days)).tag(Optional(days)).accessibilityLabel(durationTitle(days))
                }
            }.labelsHidden()
            if typeSize.isAccessibilitySize {
                picker.pickerStyle(.menu)
            } else {
                picker.pickerStyle(.segmented)
            }
        }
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
}
