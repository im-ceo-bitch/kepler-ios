import SwiftUI
import MapKit
import CoreLocation

enum NuiteeCopy {
    static func text(_ ru: String, _ uz: String, _ en: String, _ lang: AppSettingsStore.Language) -> String {
        switch lang {
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return cyrillic(uz)
        default: return en
        }
    }
    private static func cyrillic(_ text: String) -> String {
        let normalized = text.replacingOccurrences(of: "[‘’ʻʼ`]", with: "'", options: .regularExpression)
        let table = ["a":"а","b":"б","d":"д","e":"е","f":"ф","g":"г","h":"ҳ","i":"и","j":"ж","k":"к","l":"л","m":"м","n":"н","o":"о","p":"п","q":"қ","r":"р","s":"с","t":"т","u":"у","v":"в","x":"х","y":"й","z":"з","sh":"ш","ch":"ч","yo":"ё","yu":"ю","ya":"я","o'":"ў","g'":"ғ","'":"ъ"]
        guard let regex = try? NSRegularExpression(pattern: "o'|g'|sh|ch|yo|yu|ya|[a-z']", options: .caseInsensitive) else { return text }
        let result = NSMutableString(string: normalized)
        for match in regex.matches(in: normalized, range: NSRange(normalized.startIndex..., in: normalized)).reversed() {
            let token = (normalized as NSString).substring(with: match.range)
            let translated = table[token.lowercased()] ?? token
            result.replaceCharacters(in: match.range, with: token.first?.isUppercase == true ? translated.uppercased() : translated)
        }
        return result as String
    }

}

enum NuiteeCity: String, CaseIterable {
    case makkah, madinah
    func title(_ lang: AppSettingsStore.Language) -> String {
        L10n.city(rawValue, lang)
    }
}

struct IumrahHotelCitySelector: View {
    @Binding var city: String
    @EnvironmentObject private var settings: AppSettingsStore

    var body: some View {
        let label = IumrahNavigationCopy.text(settings.language, "Город", "City", "Shahar", "Шаҳар",
                                               "المدينة", "Şehir", "Kota", "Bandar")
        Picker(label, selection: $city) {
            ForEach(NuiteeCity.allCases, id: \.self) { option in
                Text(option.title(settings.language)).tag(option.rawValue)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("iumrah.hotels.city")
    }
}

struct IumrahHotelStarsSelector: View {
    @Binding var stars: Int
    @EnvironmentObject private var settings: AppSettingsStore

    var body: some View {
        let all = IumrahNavigationCopy.text(settings.language, "Все", "All", "Bari", "Бари",
                                             "الكل", "Tümü", "Semua", "Semua")
        let label = IumrahNavigationCopy.text(settings.language, "Звёзды", "Stars", "Yulduzlar", "Юлдузлар",
                                                "النجوم", "Yıldızlar", "Bintang", "Bintang")
        Picker(label, selection: $stars) {
            Text(all).tag(0)
            ForEach(1...5, id: \.self) { count in
                Text("\(count)★").tag(count)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("iumrah.hotels.stars")
    }
}

@MainActor
final class NuiteeCatalogModel: ObservableObject {
    @Published var hotels: [NuiteeHotel] = []
    @Published var sandbox = true
    @Published var catalogStale = false
    @Published var rateError: String?
    @Published var busy = false
    @Published var errorMessage: String?
    private let service = NuiteeHotelService()
    private var generation = UUID()

    @Published private(set) var nextOffset: Int?
    private var activeKey = ""
    private var hasLoadedPage = false

    // Metadata is city-scoped; prices are bound to stay dates and occupancy.
    private var catalogues: [String: (Date, NuiteeHotelListEnvelope)] = [:]

    private var priceCache: [String: (Date, [String: NuiteeHotelService.PriceRow])] = [:]
    private var priceKey = ""
    @Published private(set) var pricesLoading = false


    // Search identity is only dates, city and occupancy. Visual filters never own network work.
    private var work: Task<Void, Never>?
    private var visiblePriceIDs: [String] = []
    private var queuedPriceIDs: [String] = []
    private var rateLanguage = "en"

    func visibleHotels(stars: Int, query: String = "", favorites: Set<String>? = nil) -> [NuiteeHotel] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows = hotels.filter { row in
            (stars == 0 || row.roundedStars == stars || row.roundedStars == 0) &&
            (favorites == nil || favorites?.contains(row.id) == true) &&
            (term.isEmpty || row.name.localizedCaseInsensitiveContains(term) || (row.address?.localizedCaseInsensitiveContains(term) ?? false))
        }
        // IMPORTANT: Never sort by minimumRate or rateStatus here. Rates stream
        // in asynchronously; sorting when pricesLoading flips to false moves
        // cards under the user's finger and can dismiss an in-flight tap.
        // Keep supplier order and the explicit stars / unrated grouping stable.
        return stars == 0 ? rows : rows.filter { $0.roundedStars == stars } + rows.filter { $0.roundedStars == 0 }
    }

    // A provider response can repeat IDs. SwiftUI ForEach and the dictionary
    // used when refreshing both require one unique, nonempty ID per card.
    private static func uniqueHotels(_ rows: [NuiteeHotel]) -> [NuiteeHotel] {
        var seen = Set<String>()
        return rows.filter { !$0.id.isEmpty && seen.insert($0.id).inserted }
    }


    func reload(city: NuiteeCity, checkin: Date, checkout: Date, adults: Int, childrenAges: [Int] = [], stars: Int = 0,
                query: String = "", favorites: Set<String>? = nil, forceRefresh: Bool = false, language: String = "en") async {
        guard favorites?.isEmpty != true else { return }
        rateLanguage = language
        let requestedKey = priceScope(city: city.rawValue, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges)
        if activeKey == requestedKey, let work { await work.value; return }
        if activeKey == requestedKey, hasLoadedPage, errorMessage == nil, !forceRefresh, !catalogStale { return }
        let sameScope = activeKey == requestedKey && hasLoadedPage && !hotels.isEmpty
        let refreshMetadata = catalogStale || errorMessage != nil
        work?.cancel()
        let version = UUID(); generation = version
        if activeKey != requestedKey { visiblePriceIDs = []; queuedPriceIDs = [] }
        activeKey = requestedKey; priceKey = requestedKey
        // Keep the last exact-stay prices visible during refresh.
        busy = !sameScope; errorMessage = nil; rateError = nil
        if !sameScope {
            hasLoadedPage = false
            // A city switch or occupancy change can reuse metadata immediately.
            // Never carry a price from a different stay or group of guests.
            if let snapshot = catalogues[city.rawValue], !snapshot.1.hotelCatalogStale, Date().timeIntervalSince(snapshot.0) < 86_400 {
                sandbox = snapshot.1.sandbox
                catalogStale = snapshot.1.hotelCatalogStale
                hotels = Self.uniqueHotels(snapshot.1.hotels).map { hotel in
                    var row = hotel; row.minimumRate = nil; row.rateStatus = "not_requested"; return row
                }
                hasLoadedPage = true; busy = false
                if let cached = priceCache[requestedKey], Date().timeIntervalSince(cached.0) < 300 {
                    merge(cached.1, requested: Set(hotels.map(\.id)), missingStatus: "not_requested")
                }
            } else { hotels = [] }
        }
        pricesLoading = false
        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.generation == version {
                    // Canceled searches must not leave indefinite price skeletons.
                    if Task.isCancelled && self.hotels.contains(where: { $0.rateStatus == "loading" }) {
                        self.merge([:], requested: Set(self.hotels.filter { $0.minimumRate == nil && $0.rateStatus == "loading" }.map(\.id)), missingStatus: "provider_error")
                        self.rateError = "RATES_INCOMPLETE"
                    }
                    self.busy = false; self.pricesLoading = false; self.work = nil
                }
            }
            do {
                // Read a last-known city catalogue before any network request.
                if !self.hasLoadedPage, let saved = await self.service.cachedHotels(city: city.rawValue, checkin: checkin, checkout: checkout, adults: adults, catalogOnly: true, allowStaleCatalogue: true), !saved.hotels.isEmpty {
                    guard self.generation == version, !Task.isCancelled else { return }
                    self.hotels = Self.uniqueHotels(saved.hotels).map { hotel in
                        var row = hotel; row.minimumRate = nil; row.rateStatus = "not_requested"; return row
                    }
                    self.hasLoadedPage = true; self.busy = false
                    self.sandbox = saved.sandbox; self.catalogStale = true
                }
                await self.restoreDisplayPrices(checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges, version: version)
                if refreshMetadata || !sameScope {
                    let snapshot: NuiteeHotelListEnvelope
                    if let existing = self.catalogues[city.rawValue], !existing.1.hotelCatalogStale, Date().timeIntervalSince(existing.0) < 86_400 { snapshot = existing.1 }
                    else {
                        snapshot = try await self.service.hotels(city: city.rawValue, checkin: checkin, checkout: checkout, adults: adults, catalogOnly: true)
                        guard snapshot.ok else { throw APIError.invalidResponse }
                        self.catalogues[city.rawValue] = (Date(), snapshot)
                    }
                    guard self.generation == version, !Task.isCancelled else { return }
                    self.sandbox = snapshot.sandbox; self.catalogStale = snapshot.hotelCatalogStale
                    // Preserve the current order on a same-stay refresh. A
                    // provider metadata reorder must not jump a scrolled list.
                    let old = Dictionary(self.hotels.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                    let oldOrder = Dictionary(self.hotels.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
                    let fresh = Self.uniqueHotels(snapshot.hotels)
                    let ordered = !oldOrder.isEmpty
                        ? fresh.enumerated().sorted {
                            let a = oldOrder[$0.element.id] ?? Int.max
                            let b = oldOrder[$1.element.id] ?? Int.max
                            return a == b ? $0.offset < $1.offset : a < b
                        }.map(\.element)
                        : fresh
                    self.hotels = ordered.map { hotel in
                        var row = hotel
                        row.minimumRate = old[hotel.id]?.minimumRate
                        row.rateStatus = old[hotel.id]?.rateStatus ?? "not_requested"
                        return row
                    }
                    self.hasLoadedPage = true
                    if let cached = self.priceCache[requestedKey], Date().timeIntervalSince(cached.0) < 300 {
                        self.merge(cached.1, requested: Set(self.hotels.map(\.id)), missingStatus: "not_requested")
                    }
                }
                self.busy = false
                await self.restoreDisplayPrices(checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges, version: version)
                await self.hydrate(city: city, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges, rows: self.initialRateRows(favorites: favorites), version: version, forceRefresh: forceRefresh)
            } catch {
                guard self.generation == version, !Task.isCancelled else { return }
                if self.hasLoadedPage && !self.hotels.isEmpty { self.catalogStale = true; self.rateError = "HOTEL_CATALOG_UNAVAILABLE"; await self.hydrate(city: city, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges, rows: self.initialRateRows(favorites: favorites), version: version) }
                else { self.errorMessage = "HOTEL_CATALOG_UNAVAILABLE" }; self.hasLoadedPage = true
            }
        }
        work = task
        await task.value
    }

    /// The favorites screen uses city metadata but should never request
    /// availability for unrelated hotels in the first supplier page.
    private func initialRateRows(favorites: Set<String>?) -> [NuiteeHotel] {
        let visible = Set(visiblePriceIDs)
        let candidates = favorites.map { ids in hotels.filter { ids.contains($0.id) } } ?? hotels
        return Array(candidates.prefix(12)) + candidates.dropFirst(12).filter { visible.contains($0.id) }
    }

    func retryMissingPrices(city: NuiteeCity, checkin: Date, checkout: Date, adults: Int,
                            childrenAges: [Int] = [], favorites: Set<String>? = nil) async {
        guard !busy, work == nil, priceKey == priceScope(city: city.rawValue, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges) else { return }
        let version = generation
        let rows = initialRateRows(favorites: favorites).filter {
            ($0.minimumRate == nil || $0.rateStatus == "cached") && $0.rateStatus != "no_availability"
        }
        rateError = nil
        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.generation == version {
                    if Task.isCancelled && self.hotels.contains(where: { $0.rateStatus == "loading" }) {
                        self.merge([:], requested: Set(self.hotels.filter { $0.minimumRate == nil && $0.rateStatus == "loading" }.map(\.id)), missingStatus: "provider_error")
                        self.rateError = "RATES_INCOMPLETE"
                    }
                    self.work = nil; self.pricesLoading = false
                }
            }
            await self.hydrate(city: city, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges, rows: rows, version: version, forceRefresh: true)
        }
        work = task
        await task.value
    }

    /// Request full offers as cards enter the lazy list, not 150 supplier calls at once.
    func requestVisiblePrice(hotelID: String, city: NuiteeCity, checkin: Date, checkout: Date, adults: Int, childrenAges: [Int]) async {
        guard priceKey == priceScope(city: city.rawValue, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges),
              let row = hotels.first(where: { $0.id == hotelID }) else { return }
        if !visiblePriceIDs.contains(hotelID) { visiblePriceIDs.append(hotelID) }
        guard rateError != "NUITEE_RATE_LIMIT", row.rateStatus != "no_availability", row.rateStatus != "provider_error", row.rateStatus != "not_returned" else { return }
        if let rate = row.minimumRate, !(rate.offerId ?? "").isEmpty, let at = rate.verifiedAt, Date().timeIntervalSince(at) < 300 { return }
        if !queuedPriceIDs.contains(hotelID) { queuedPriceIDs.insert(hotelID, at: 0) }
        if work != nil { return }
        let version = generation
        let task = Task { [weak self] in
            guard let self else { return }
            defer { if self.generation == version { self.work = nil; self.pricesLoading = false } }
            await self.hydrate(city: city, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges, rows: [], version: version)
        }
        work = task
        await task.value
    }

    // Compatibility for callers of the old 12-item paginator. All metadata is already visible.
    func loadMore(city: NuiteeCity, checkin: Date, checkout: Date, adults: Int, childrenAges: [Int] = [], stars: Int = 0,
                  query: String = "", favorites: Set<String>? = nil) async {}

    private func hydrate(city: NuiteeCity, checkin: Date, checkout: Date, adults: Int, childrenAges: [Int], rows: [NuiteeHotel], version: UUID, forceRefresh: Bool = false) async {
        guard generation == version, !Task.isCancelled else { return }
        pricesLoading = true
        defer { if generation == version { pricesLoading = false } }
        let search = priceKey
        var remaining = rows.map(\.id)
        var processed = Set<String>()
        var limited = false
        let rateService = service, language = rateLanguage
        func nextID() -> String? {
            remaining = queuedPriceIDs + remaining; queuedPriceIDs = []
            while !remaining.isEmpty {
                let id = remaining.removeFirst()
                if processed.insert(id).inserted { return id }
            }
            return nil
        }
        await withTaskGroup(of: NuiteeHotelService.CatalogRateResult.self) { group in
            @MainActor func enqueue(_ id: String) {
                merge([:], requested: [id], missingStatus: "loading")
                group.addTask { await rateService.catalogRate(hotelID: id, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges, language: language, forceRefresh: forceRefresh) }
            }
            for _ in 0..<3 { if let id = nextID() { enqueue(id) } }
            while let result = await group.next() {
                guard generation == version, !Task.isCancelled else { group.cancelAll(); return }
                limited = limited || result.rateLimited
                let id = result.row.id
                merge([id: result.row], requested: [id], missingStatus: "provider_error")
                remember([id: result.row].filter { Self.validPrice($0.value) }, scope: search)
                if !limited, let id = nextID() { enqueue(id) }
            }
        }
        guard generation == version, !Task.isCancelled else { return }
        if limited { merge([:], requested: Set(remaining + queuedPriceIDs), missingStatus: "provider_error"); queuedPriceIDs = [] }
        rateError = limited ? "NUITEE_RATE_LIMIT" : hotels.contains { ["provider_error", "not_returned", "cached"].contains($0.rateStatus ?? "") } ? "RATES_INCOMPLETE" : nil
    }
    private func restoreDisplayPrices(checkin: Date, checkout: Date, adults: Int, childrenAges: [Int], version: UUID) async {
        let scopes = hotels.filter { $0.minimumRate == nil }.map { service.rateScope(hotelID: $0.id, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges) }
        let saved = await NuiteeRateSnapshotStore.shared.displayMinimums(scopes, sandbox: sandbox)
        guard generation == version, !Task.isCancelled else { return }
        let rows = saved.mapValues { NuiteeHotelService.PriceRow(id: $0.hotelId, minimumRate: $0, rateStatus: "cached") }
        merge(rows, requested: Set(rows.keys), missingStatus: "not_requested")
    }
    private static func validPrice(_ row: NuiteeHotelService.PriceRow) -> Bool {
        guard let rate = row.minimumRate else { return false }
        return rate.hotelId == row.id && rate.price.isFinite && rate.price > 0 && rate.currency.uppercased() == "USD" && rate.verifiedAt != nil && (!(rate.offerId ?? "").isEmpty || (row.rateStatus == "cached" && !(rate.roomId ?? "").isEmpty && !(rate.roomName ?? "").isEmpty))
    }
    private func remember(_ rows: [String: NuiteeHotelService.PriceRow], scope: String) {
        guard !rows.isEmpty else { return }
        var combined = priceCache[scope].flatMap { Date().timeIntervalSince($0.0) < 300 ? $0.1 : nil } ?? [:]
        for (id, row) in rows where Self.validPrice(row) {
            if let old = combined[id]?.minimumRate?.verifiedAt, let new = row.minimumRate?.verifiedAt, old > new { continue }
            combined[id] = row
        }
        if priceCache.count >= 8 && priceCache[scope] == nil { priceCache.removeAll() }
        priceCache[scope] = (priceCache[scope].flatMap { Date().timeIntervalSince($0.0) < 300 ? $0.0 : nil } ?? Date(), combined)
    }
    func acceptDetailRates(hotelID: String, city: String, checkin: Date, checkout: Date, adults: Int, childrenAges: [Int] = [], rates: [NuiteeRoomRate]) {
        let scope = priceScope(city: city, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges)
        let requested = service.rateScope(hotelID: hotelID, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges)
        Task { [weak self] in
            guard let snapshot = await NuiteeRateSnapshotStore.shared.previous(requested),
                  let self, self.priceKey == scope, snapshot.rates == rates else { return }
            let row = NuiteeHotelService.PriceRow(id: hotelID, minimumRate: snapshot.minimum(hotelID: hotelID), rateStatus: snapshot.isConfirmedEmpty ? "no_availability" : "available")
            self.remember([hotelID: row], scope: scope)
            self.merge([hotelID: row], requested: [hotelID], missingStatus: "not_returned")
        }
    }
    private func merge(_ indexed: [String: NuiteeHotelService.PriceRow], requested: Set<String>, missingStatus: String) {
        // Preserve metadata and stable IDs; only the price fields are replaced.
        let updated = hotels.map { hotel in
            guard requested.contains(hotel.id) else { return hotel }
            var row = hotel
            if let price = indexed[hotel.id] {
                if row.minimumRate != nil && price.minimumRate == nil {
                    if price.rateStatus == "no_availability" {
                        row.minimumRate = nil; row.rateStatus = "no_availability"
                        if var entry = priceCache[priceKey] { entry.1[hotel.id] = nil; priceCache[priceKey] = entry }
                    }
                    else { row.rateStatus = "cached" }
                    return row
                }
                // Do not let an older in-flight catalogue result overwrite a newer detail result.
                if let old = row.minimumRate?.verifiedAt, let new = price.minimumRate?.verifiedAt, old > new { return row }
                row.minimumRate = Self.validPrice(price) ? price.minimumRate : nil
                row.rateStatus = price.rateStatus ?? (row.minimumRate == nil ? "not_returned" : "available")
            } else if row.minimumRate == nil { row.rateStatus = missingStatus }
            return row
        }
        if updated != hotels { hotels = updated }
    }
    func matches(city: NuiteeCity, checkin: Date, checkout: Date, adults: Int, childrenAges: [Int] = [], stars: Int, query: String, favorites: Set<String>?) -> Bool {
        activeKey == priceScope(city: city.rawValue, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges) && hasLoadedPage
    }
    private func priceScope(city: String, checkin: Date, checkout: Date, adults: Int, childrenAges: [Int] = []) -> String {
        return "\(city)|\(NuiteeHotelService.dateText(checkin))|\(NuiteeHotelService.dateText(checkout))|\(adults)|\(childrenAges)"
    }


}

struct NuiteeHotelsCatalogView: View {
    let refreshSignal: Int
    var initialHotelQuery: String = ""
    var searchOverride: IumrahHotelTabSearch? = nil
    var showsSearchControls = true
    let favoritesOnly: Bool
    var onManualRoom: ((LocalJourneyRoom) -> Void)? = nil
    @State private var manualMeals = HotelMealChoices()
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @StateObject private var model: NuiteeCatalogModel
    @State private var appliedHomeSearchID: UUID?
    @State private var homeSearchRevision = 0
    @State private var city: NuiteeCity = .makkah
    @State private var stars = 0
    @State private var hotelQuery = ""
    @State private var calendarPresented = false
    @FocusState private var hotelSearchFocused: Bool
    @State private var checkin = Calendar.current.date(byAdding: .day, value: 10, to: Date()) ?? Date()
    @State private var nights = 1
    @State private var adults = 2
    @State private var childrenAges: [Int] = []
    @State private var draftCheckin = Calendar.current.date(byAdding: .day, value: 10, to: Date()) ?? Date()
    @State private var draftNights = 1
    @State private var draftAdults = 2
    @State private var searchExpanded = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var lastLoadedDay: Date?
    @State private var opened: NuiteeHotel?
    private var favorites: Set<String> { IumrahHotelFavorites.shared.ids }
    private var emptyFavorites: Bool { favoritesOnly && favorites.isEmpty }

    init(refreshSignal: Int, initialHotelQuery: String = "", searchOverride: IumrahHotelTabSearch? = nil,
         showsSearchControls: Bool = true, model: NuiteeCatalogModel? = nil, favoritesOnly: Bool = false, onManualRoom: ((LocalJourneyRoom) -> Void)? = nil) {
        _model = StateObject(wrappedValue: model ?? NuiteeCatalogModel())
        self.refreshSignal = refreshSignal
        self.initialHotelQuery = initialHotelQuery
        self.searchOverride = searchOverride
        self.showsSearchControls = showsSearchControls
        self.favoritesOnly = favoritesOnly
        self.onManualRoom = onManualRoom
        _hotelQuery = State(initialValue: initialHotelQuery)
        if let request = searchOverride {
            _city = State(initialValue: request.city == "madinah" ? .madinah : .makkah)
            _checkin = State(initialValue: request.checkin)
            _nights = State(initialValue: min(28, max(1, request.nights)))
            _adults = State(initialValue: min(6, max(1, request.adults)))
            _childrenAges = State(initialValue: request.childrenAges)
            _draftCheckin = State(initialValue: request.checkin)
            _draftNights = State(initialValue: min(28, max(1, request.nights)))
            _draftAdults = State(initialValue: min(6, max(1, request.adults)))
            _appliedHomeSearchID = State(initialValue: request.id)
        }
    }

    private var checkout: Date { Calendar.current.date(byAdding: .day, value: nights, to: checkin) ?? checkin }
    private var reloadIdentity: String {
        if emptyFavorites { return "favorites.empty" }
        return [city.rawValue, String(checkin.timeIntervalSince1970), String(nights), String(adults), String(describing: childrenAges), String(homeSearchRevision), String(refreshSignal)].joined(separator: ":")
    }
    private var normalizedQuery: String { hotelQuery.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let saved = favoritesOnly ? favorites : nil
        let loaded = model.matches(city: city, checkin: checkin, checkout: checkout, adults: adults,
                                   childrenAges: childrenAges, stars: stars, query: normalizedQuery, favorites: saved)
        let matches = loaded ? model.visibleHotels(stars: stars, query: normalizedQuery, favorites: saved) : []
        LazyVStack(alignment: .leading, spacing: IumrahDiscoveryLayout.resultSpacing) {
            if showsSearchControls {
            IumrahGraphiteSearchSurface(
                isExpanded: $searchExpanded,
                summary: normalizedQuery.isEmpty ? city.title(settings.language) : normalizedQuery,
                subtitle: "\(checkin.formatted(date: .abbreviated, time: .omitted)) · \(nights) "
                    + NuiteeCopy.text("ночь · ", "tun · ", "night(s) · ", settings.language)
                    + "\(adults) " + NuiteeCopy.text("гостя", "mehmon", "guests", settings.language)
            ) {
                VStack(alignment: .leading, spacing: 13) {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField(NuiteeCopy.text("Название отеля, например Hilton Makkah", "Mehmonxona nomi, masalan Hilton Makkah", "Hotel name, e.g. Hilton Makkah", settings.language), text: $hotelQuery)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .focused($hotelSearchFocused)
                            .submitLabel(.search)
                            .onSubmit { hotelSearchFocused = false; searchExpanded = false }
                        if !hotelQuery.isEmpty {
                            Button { hotelQuery = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }.accessibilityLabel(NuiteeCopy.text("Очистить поиск", "Qidiruvni tozalash", "Clear search", settings.language))
                        }
                    }
                    .iumrahFieldSurface(.search, focused: hotelSearchFocused)
                    HStack(spacing: 12) {
                        Label(NuiteeCopy.text("Даты проживания", "Yashash sanalari", "Stay dates", settings.language), systemImage: "calendar")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Button {
                            hotelSearchFocused = false
                            calendarPresented = true
                        } label: {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(draftCheckin.formatted(date: .abbreviated, time: .omitted))
                                Text("\(draftNights) " + NuiteeCopy.text("ночь", "tun", "night(s)", settings.language))
                                    .font(.caption2)
                            }
                            .foregroundStyle(Color.primary)
                        }.buttonStyle(.plain)
                    }.iumrahDiscoveryFormRow()
                    HStack(spacing: 12) {
                        Label(NuiteeCopy.text("Ночей", "Tunlar", "Nights", settings.language), systemImage: "moon")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Stepper("\(draftNights)", value: $draftNights, in: 1...28)
                            .fixedSize()
                    }.iumrahDiscoveryFormRow()
                    Stepper(value: $draftAdults, in: 1...6) {
                        Label("\(draftAdults) " + NuiteeCopy.text("взрослых", "katta", "adults", settings.language), systemImage: "person.2")
                            .font(.subheadline.weight(.semibold))
                    }.iumrahDiscoveryFormRow()
                    Button {
                        checkin = draftCheckin
                        nights = draftNights
                        adults = draftAdults
                        searchExpanded = false
                        IumrahHaptics.selection()
                        // Search by name operates on the already loaded catalogue; only
                        // stay parameters trigger a supplier rate refresh.
                    } label: {
                        Label(NuiteeCopy.text("Найти отели", "Mehmonxonalarni topish", "Find hotels", settings.language), systemImage: "magnifyingglass")
                    }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                }
            }

            IumrahHotelCitySelector(city: Binding(
                get: { city.rawValue },
                set: { if let selection = NuiteeCity(rawValue: $0) { city = selection } }
            ))
            .onChange(of: city) { _, _ in stars = 0; hotelQuery = "" }
            }

            IumrahHotelStarsSelector(stars: $stars)

            if emptyFavorites {
                IumrahDiscoveryStatus(kind: .empty,
                    title: NuiteeCopy.text("Пока нет избранных отелей", "Hali sevimli mehmonxonalar yo‘q", "No saved hotels yet", settings.language),
                    detail: NuiteeCopy.text("Нажмите на сердце на фотографии отеля, чтобы сохранить его здесь.", "Mehmonxonani saqlash uchun suratdagi yurakchani bosing.", "Tap the heart on a hotel photo to save it here.", settings.language),
                    symbol: "heart")
            } else if (model.busy && model.hotels.isEmpty) || !loaded {
                IumrahDiscoveryStatus(kind: .loading, title: NuiteeCopy.text("Загружаем отели", "Mehmonxonalar yuklanmoqda", "Loading hotels", settings.language))
            } else if model.errorMessage != nil {
                IumrahDiscoveryStatus(kind: .failed,
                    title: NuiteeCopy.text("Не удалось загрузить каталог", "Katalog yuklanmadi", "Could not load hotels", settings.language),
                    detail: NuiteeCopy.text("Попробуйте ещё раз", "Qayta urinib ko‘ring", "Please try again", settings.language),
                    symbol: "wifi.exclamationmark", actionTitle: NuiteeCopy.text("Повторить", "Qayta", "Retry", settings.language),
                    action: { Task { await reload() } })
            } else if favoritesOnly && matches.isEmpty && !model.busy {
                IumrahDiscoveryStatus(kind: .empty, title: NuiteeCopy.text("Нет сохранённых отелей в этом городе", "Bu shaharda saqlangan mehmonxonalar yo‘q", "No saved hotels in this city", settings.language), detail: NuiteeCopy.text("Отмечайте понравившиеся отели сердечком в каталоге.", "Katalogda yoqqan mehmonxonalarni yurakcha bilan belgilang.", "Tap the heart on hotels you like in the catalog.", settings.language), symbol: "heart")
            } else if matches.isEmpty && !model.busy {
                IumrahDiscoveryStatus(kind: .empty, title: NuiteeCopy.text("Нет отелей", "Mehmonxonalar topilmadi", "No hotels", settings.language), detail: NuiteeCopy.text("Попробуйте другой фильтр или даты", "Filtr yoki sanani almashtiring", "Change stars or dates", settings.language), symbol: "building.2")
                if !normalizedQuery.isEmpty {
                    Button(NuiteeCopy.text("Показать все отели города", "Shahardagi barcha mehmonxonalar", "Show all hotels in this city", settings.language)) { hotelQuery = ""; stars = 0 }
                        .buttonStyle(IumrahSecondaryButtonStyle())
                }
            } else {
                if !normalizedQuery.isEmpty {
                    Text(NuiteeCopy.text("Результаты поиска", "Qidiruv natijalari", "Search results", settings.language))
                        .font(.headline)
                }
                if model.rateError != nil && !model.pricesLoading {
                    HStack {
                        Text(NuiteeCopy.text("Не удалось проверить наличие", "Mavjudlikni tekshirib bo‘lmadi", "Could not check availability", settings.language)).font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        Button(NuiteeCopy.text("Повторить", "Qayta", "Retry", settings.language)) { Task { await model.retryMissingPrices(city: city, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges, favorites: favoritesOnly ? favorites : nil) } }.font(.footnote.weight(.semibold)).tint(.primary).disabled(model.pricesLoading)
                    }
                }
                HStack {
                    let priced = matches.filter { $0.minimumRate != nil }.count
                    Text("\(matches.count) " + NuiteeCopy.text("отелей", "mehmonxona", "hotels", settings.language)
                         + (model.pricesLoading ? "" : " · \(priced) " + NuiteeCopy.text("с ценой", "narxli", "with prices", settings.language)))
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    if model.pricesLoading { ProgressView().controlSize(.mini) }
                }
                Group {
                    ForEach(matches) { hotel in
                        NuiteeHotelListingCard(
                            hotel: hotel, nights: nights, adults: adults, childrenCount: childrenAges.count,
                            favorite: favorites.contains(hotel.id),
                            onOpen: { opened = hotel }, onFavorite: { IumrahHotelFavorites.shared.toggle(hotel.id) }
                        )
                        .task(id: reloadIdentity + "|" + hotel.id) {
                            await model.requestVisiblePrice(hotelID: hotel.id, city: city, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges)
                        }
                    }

                }

            }
        }
        .task(id: reloadIdentity) {
            guard !emptyFavorites else { return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }; await reload(forceRefresh: false)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            Task { await refreshIfNewDay() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refreshIfNewDay() } }
        }
        .onAppear {
            consumeHomeSearch(searchOverride ?? chrome.requestedHotelTabSearch)
        }
        .onChange(of: searchOverride) { _, search in
            consumeHomeSearch(search)
            hotelQuery = initialHotelQuery
        }
        .onChange(of: initialHotelQuery) { _, value in hotelQuery = value }
        .onChange(of: chrome.requestedHotelTabSearch) { _, request in
            consumeHomeSearch(request)
        }

        .sheet(isPresented: $calendarPresented) {
            NuiteeStayCalendarSheet(checkin: $draftCheckin, nights: $draftNights)
        }
        .navigationDestination(item: $opened) { hotel in
            if let onManualRoom {
                NuiteeHotelDetailView(hotel: hotel, checkin: checkin, nights: nights, adults: adults, sandbox: model.sandbox, childrenAges: childrenAges, cataloguePriceForStay: true,
                    onSelectRate: { rate in
                        guard rate.isUsable else { return }
                        onManualRoom(LocalJourneyRoom(id: "\(city.rawValue):0", city: city.rawValue, hotel: hotel, rate: rate, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges, meals: manualMeals))
                    }, onSelectMeals: { manualMeals = $0 }, onRatesLoaded: { start, end, guests, rates in
                        model.acceptDetailRates(hotelID: hotel.id, city: city.rawValue, checkin: start, checkout: end, adults: guests, childrenAges: childrenAges, rates: rates)
                    })
            } else {
                NuiteeHotelDetailView(hotel: hotel, checkin: checkin, nights: nights, adults: adults, sandbox: model.sandbox, childrenAges: childrenAges, cataloguePriceForStay: true, onRatesLoaded: { start, end, guests, rates in
                    model.acceptDetailRates(hotelID: hotel.id, city: city.rawValue, checkin: start, checkout: end, adults: guests, childrenAges: childrenAges, rates: rates)
                })
            }
        }
    }

    /// Apply Home's request in-place; this view remains the single supplier-backed
    /// search/results surface, including its existing filters and hotel details.
    private func consumeHomeSearch(_ request: IumrahHotelTabSearch?) {
        guard !favoritesOnly, let request, appliedHomeSearchID != request.id else { return }
        appliedHomeSearchID = request.id
        homeSearchRevision += 1 // Repeat searches with identical dates still refresh supplier rates.
        city = request.city == "madinah" ? .madinah : .makkah
        checkin = request.checkin
        nights = min(28, max(1, request.nights))
        adults = min(6, max(1, request.adults))
        childrenAges = request.childrenAges
        draftCheckin = checkin
        draftNights = nights
        draftAdults = adults
        hotelQuery = ""
        stars = 0
        searchExpanded = false
        hotelSearchFocused = false
    }

    private func refreshIfNewDay() async {
        guard let lastLoadedDay, !Calendar.current.isDateInToday(lastLoadedDay) else { return }
        await reload()
    }

    private func reload(forceRefresh: Bool = true) async {
        lastLoadedDay = Date()
        await model.reload(city: city, checkin: checkin, checkout: checkout, adults: adults, childrenAges: childrenAges, stars: stars, query: normalizedQuery, favorites: favoritesOnly ? favorites : nil, forceRefresh: forceRefresh, language: settings.language.hotelContentCode)
    }
}

struct NuiteeHotelListingCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var settings: AppSettingsStore
    let hotel: NuiteeHotel
    let nights: Int
    let adults: Int
    var childrenCount: Int = 0
    let favorite: Bool
    let onOpen: () -> Void
    let onFavorite: () -> Void
    @State private var additionalPhotos: [String] = []
    @State private var verifiedPhotoHotelID: String?
    @State private var lastPhotoAttempt: Date?

    private var cataloguePhotos: [String] { IumrahHotelPhotoIdentity.unique((hotel.previewImages ?? []) + [hotel.coverImageURL].compactMap { $0 }) }

    private var catalogueDistance: String? {
        guard let lat = hotel.latitude, let lon = hotel.longitude,
              lat.isFinite, lon.isFinite, (-90...90).contains(lat), (-180...180).contains(lon), lat != 0, lon != 0 else { return nil }
        let city = hotel.city.lowercased()
        let mosque: CLLocation
        if city.contains("makk") || city.contains("mecca") { mosque = CLLocation(latitude: 21.4225, longitude: 39.8262) }
        else if city.contains("mad") || city.contains("med") { mosque = CLLocation(latitude: 24.4672, longitude: 39.6111) }
        else { return nil }
        let metres = CLLocation(latitude: lat, longitude: lon).distance(from: mosque)
        let distance = metres < 1000 ? "\(Int(metres.rounded())) " + NuiteeCopy.text("м", "m", "m", settings.language) : String(format: "%.1f", metres / 1000) + " " + NuiteeCopy.text("км", "km", "km", settings.language)
        return "≈ " + distance + " " + NuiteeCopy.text("до мечети", "masjidgacha", "to mosque", settings.language)
    }

    private var photoFraction: CGFloat { typeSize.isAccessibilitySize ? 0.28 : 0.36 }

    var body: some View {
        // Both the collage and the heart use the same width, independent of
        // title length and of rate updates. The text sets the card height.
        let fraction = photoFraction
        Button(action: onOpen) {
            HStack(spacing: 0) {
                Color.clear.containerRelativeFrame(.horizontal) { width, _ in
                    Self.columnWidth(width, fraction: fraction)
                }
                listingDetails
            }
            .overlay(alignment: .leading) {
                NuiteeHotelCollage(images: photos)
                    .containerRelativeFrame(.horizontal) { width, _ in
                        Self.columnWidth(width, fraction: fraction)
                    }
            }
            .foregroundStyle(Color.iumrahInk)
            .modifier(IumrahSearchCardSurface())
            .contentShape(RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint(NuiteeCopy.text("Открыть отель", "Mehmonxonani ochish", "Open hotel", settings.language))
        .contextMenu {
            ShareLink(item: hotel.name + " — " + (hotel.address ?? hotel.city)) {
                Label(NuiteeCopy.text("Поделиться", "Ulashish", "Share", settings.language), systemImage: "square.and.arrow.up")
            }
        }
        .overlay(alignment: .topLeading) {
            Button(action: onFavorite) {
                Image(systemName: favorite ? "heart.fill" : "heart")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(favorite ? Color.red : Color.primary)
            }
            .iumrahCircularGlassButton(size: .regular)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityLabel(favorite
                ? NuiteeCopy.text("Удалить из избранного", "Saqlanganlardan olib tashlash", "Remove from favorites", settings.language)
                : NuiteeCopy.text("В избранное", "Saqlash", "Save to favorites", settings.language))
            .accessibilityValue(hotel.name)
            .accessibilityAddTraits(favorite ? .isSelected : [])
            .sensoryFeedback(.selection, trigger: favorite)
            .padding(IumrahFoundation.Space.xs)
            .containerRelativeFrame(.horizontal, alignment: .trailing) { width, _ in
                Self.columnWidth(width, fraction: fraction)
            }
        }
        .task(id: hotel.id) { await preparePhotos() }
    }

    private nonisolated static func columnWidth(_ width: CGFloat, fraction: CGFloat) -> CGFloat {
        let contentWidth = max(0, width - IumrahDesign.pagePadding * 2)
        return min(196, (contentWidth * fraction).rounded())
    }

    private var listingDetails: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(hotel.name)
                .font(.headline)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
            Text(catalogueDistance ?? L10n.city(hotel.city, settings.language))
                .font(.subheadline)
                .foregroundStyle(Color.iumrahMuted)
                .fixedSize(horizontal: false, vertical: true)
            if hotel.roundedStars > 0 {
                Text(String(repeating: "★", count: hotel.roundedStars))
                    .font(.caption.weight(.semibold))
                    .accessibilityLabel("\(hotel.roundedStars) ★")
            } else {
                Text(NuiteeCopy.text("Без категории", "Toifasi ko‘rsatilmagan", "Unrated", settings.language))
                    .font(.caption).foregroundStyle(Color.iumrahMuted)
            }
            if let rating = hotel.rating, rating.isFinite, rating > 0,
               let reviewCount = hotel.reviewCount, reviewCount > 0 {
                HStack(spacing: 6) {
                    Text(String(format: "%.1f", rating))
                        .font(.caption.bold()).monospacedDigit()
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .foregroundStyle(Color.iumrahJourneyGreen)
                        .background(Color.iumrahJourneyGreen.opacity(0.12),
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    Text(reviewSummary(reviewCount))
                        .font(.caption).foregroundStyle(Color.iumrahMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 2)
            priceInformation
                .font(.caption)
                .foregroundStyle(Color.iumrahMuted)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, IumrahFoundation.Space.sm)
        .padding(.trailing, IumrahDesign.cardPadding)
        .padding(.vertical, IumrahFoundation.Space.md)
        .frame(maxWidth: .infinity, minHeight: IumrahDiscoveryLayout.imageHeight,
               alignment: .topLeading)
    }

    private func reviewSummary(_ count: Int) -> String {
        IumrahNavigationCopy.text(settings.language,
            "Отзывов: \(count)", "Reviews: \(count)", "Sharhlar: \(count)", "Шарҳлар: \(count)",
            "التقييمات: \(count)", "Değerlendirmeler: \(count)", "Ulasan: \(count)", "Ulasan: \(count)")
    }

    private var staySummary: String {
        let guests = adults + childrenCount
        let ruNight: String
        switch (nights % 100, nights % 10) {
        case (11...14, _): ruNight = "ночей"
        case (_, 1): ruNight = "ночь"
        case (_, 2...4): ruNight = "ночи"
        default: ruNight = "ночей"
        }
        let enNight = nights == 1 ? "night" : "nights"
        let enGuest = guests == 1 ? "guest" : "guests"
        return IumrahNavigationCopy.text(settings.language,
            "\(nights) \(ruNight) · 1 номер · \(guests) чел.",
            "\(nights) \(enNight) · 1 room · \(guests) \(enGuest)",
            "\(nights) tun · 1 xona · \(guests) kishi",
            "\(nights) тун · 1 хона · \(guests) киши",
            "الليالي \(nights) · غرفة واحدة · الضيوف \(guests)",
            "\(nights) gece · 1 oda · \(guests) kişi",
            "\(nights) malam · 1 kamar · \(guests) tamu",
            "\(nights) malam · 1 bilik · \(guests) tetamu")
    }

    @ViewBuilder private var priceInformation: some View {
        if let rate = hotel.minimumRate, rate.currency.uppercased() == "USD", rate.price.isFinite, rate.price > 0 {
            let cached = hotel.rateStatus == "cached" || rate.verifiedAt.map { Date().timeIntervalSince($0) >= 300 } == true
            let prefix = cached
                ? NuiteeCopy.text("Последняя цена", "Oxirgi narx", "Last price", settings.language)
                : NuiteeCopy.text("От", "Dan", "From", settings.language)
            VStack(alignment: .trailing, spacing: 3) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(prefix)
                        priceLabel(rate.price)
                    }
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(prefix)
                        priceLabel(rate.price)
                    }
                }
                Text(staySummary).font(.caption2)
            }
            .accessibilityElement(children: .combine)
        } else if hotel.rateStatus == nil || hotel.rateStatus == "not_requested" || hotel.rateStatus == "loading" {
            ProgressView().controlSize(.small)
                .accessibilityLabel(NuiteeCopy.text("Цена ещё не получена", "Narx hali olinmagan", "Price not yet received", settings.language))
        } else if hotel.rateStatus == "no_availability" {
            Label(NuiteeCopy.text("Нет номеров на эти даты", "Bu sanalarga bo‘sh xona yo‘q", "No rooms for these dates", settings.language),
                  systemImage: "calendar.badge.exclamationmark")
        } else if hotel.rateStatus == "not_returned" {
            Label(NuiteeCopy.text("Цена не получена", "Narx olinmadi", "Price not received", settings.language), systemImage: "arrow.clockwise")
        } else {
            Label(NuiteeCopy.text("Не удалось проверить наличие", "Mavjudlikni tekshirib bo‘lmadi", "Could not check availability", settings.language),
                  systemImage: "exclamationmark.circle")
        }
    }

    private func priceLabel(_ price: Double) -> some View {
        Text(NuiteeHotelService.usd(price))
            .font(.title3.bold()).monospacedDigit()
            .foregroundStyle(Color.iumrahInk)
    }

    private var photos: [String] {
        if verifiedPhotoHotelID == hotel.id, !additionalPhotos.isEmpty { return additionalPhotos }
        // Only display the cover until distinct secondary images are verified.
        let cover = hotel.previewImages?.first(where: { !$0.isEmpty }) ?? hotel.coverImageURL
        return [cover].compactMap { $0 }
    }

    @MainActor private func preparePhotos() async {
        // A card can reappear many times during scrolling. Do not restart
        // several image requests each time it enters the visible window.
        if verifiedPhotoHotelID == hotel.id,
           let lastPhotoAttempt, Date().timeIntervalSince(lastPhotoAttempt) < 300 { return }
        guard !Task.isCancelled else { return }
        let existing = cataloguePhotos
        var candidates = existing
        if candidates.count < 3 {
            let extra = await NuiteePreviewPhotoLoader.shared.photos(hotelID: hotel.id)
            candidates = IumrahHotelPhotoIdentity.unique(existing + extra)
        }
        guard !Task.isCancelled else { return }
        var result = await IumrahDistinctHotelPhotos.shared.select(candidates)
        guard !Task.isCancelled else { return }
        if result.count < 3 && existing.count >= 3 {
            let extra = await NuiteePreviewPhotoLoader.shared.photos(hotelID: hotel.id)
            guard !Task.isCancelled else { return }
            result = await IumrahDistinctHotelPhotos.shared.select(result + extra + candidates)
        }
        guard !Task.isCancelled else { return }
        // Publish only the final collage to avoid two visible photo swaps.
        additionalPhotos = result.isEmpty ? Array(candidates.prefix(1)) : result
        verifiedPhotoHotelID = hotel.id
        lastPhotoAttempt = Date()
    }
}

private struct NuiteeHotelCollage: View {
    let images: [String]

    var body: some View {
        GeometryReader { box in
            let gap: CGFloat = 3
            let secondaryHeight = max(0, (box.size.height - gap) / 3)
            if images.count < 2 {
                photo(images.first)
            } else {
                VStack(spacing: gap) {
                    photo(images.first)
                        .frame(height: secondaryHeight * 2)
                    HStack(spacing: gap) {
                        photo(images[1])
                        if images.count > 2 { photo(images[2]) }
                    }
                    .frame(height: secondaryHeight)
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func photo(_ rawURL: String?) -> some View {
        // Match the pixel size used for deduplication so the existing image
        // coordinator can reuse the same decoded thumbnail.
        HotelCachedImage(rawURL: rawURL, thumbnailPixelDimension: 512)
    }
}

struct NuiteeHotelDetailView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.dismiss) private var dismiss
    let hotel: NuiteeHotel
    @State var checkin: Date
    @State var nights: Int
    @State var adults: Int
    let sandbox: Bool
    var childrenAges: [Int] = []
    var cataloguePriceForStay: Bool = false
    var onSelectRate: ((NuiteeRoomRate) -> Void)? = nil
    var onSelectMeals: ((HotelMealChoices) -> Void)? = nil
    var onRatesLoaded: ((Date, Date, Int, [NuiteeRoomRate]) -> Void)? = nil
    @State var selectedMeals = HotelMealChoices()

    @State private var showAllAmenities = false
    @State private var detail: NuiteeHotelDetail?
    @State private var rates: [NuiteeRoomRate] = []
    @State private var initialPriceContext: String?
    @State private var detailError: String?
    @State private var loadedDetailKey: String?
    @State private var loadedRatesKey: String?
    @State private var loadedRatesAt: Date?
    @State private var ratesError: String?
    @State private var ratesLoading = true
    @State private var ratesCompleted = false
    @State private var ratesSandbox = false
    @State private var ratesRequestID = UUID()
    @State private var isGalleryPresented = false
    @State private var showSaveConfirmation = false
    @State private var chosenOffer: NuiteeRoomRate?
    @State private var expandedRoomRate: NuiteeRoomRate?
    @State private var galleryScrollToRooms = false
    private let service = NuiteeHotelService()

    private var checkout: Date { Calendar.current.date(byAdding: .day, value: nights, to: checkin) ?? checkin }
    private var priceContext: String { "\(hotel.id):\(NuiteeHotelService.dateText(checkin)):\(NuiteeHotelService.dateText(checkout)):\(adults):\(childrenAges)" }
    private var reloadID: String { priceContext }
    private var photos: [String] {
        let hotelPhotos = detail?.images ?? []
        let roomPhotos = detail?.rooms.flatMap(\.images) ?? []
        let preview = hotel.previewImages ?? []
        let cover = [hotel.coverImageURL].compactMap { $0 }
        return IumrahHotelPhotoIdentity.unique(hotelPhotos + roomPhotos + preview + cover)
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 24) {
                collage
                VStack(alignment: .leading, spacing: 9) {
                    Text(hotel.name).font(IumrahType.sectionTitle).fixedSize(horizontal: false, vertical: true)
                    if hotel.roundedStars > 0 {
                        Text(String(repeating: "★", count: hotel.roundedStars)).foregroundStyle(Color.primary)
                    }
                    if let rating = hotel.rating, rating.isFinite, rating > 0, let count = hotel.reviewCount, count > 0 {
                        Text(String(format: "%.1f / 10", rating) + " (\(count))").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    if let address = detail?.address ?? hotel.address, !address.isEmpty {
                        Label(address, systemImage: "mappin.and.ellipse")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if let detail {
                    if !detail.amenities.isEmpty {
                        sectionTitle(NuiteeCopy.text("Удобства отеля", "Mehmonxona imkoniyatlari", "Hotel amenities", settings.language))
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 10) {
                            ForEach(Array(showAllAmenities ? detail.amenities : Array(detail.amenities.prefix(8))), id: \.self) { label in
                                Label(label, systemImage: "checkmark.circle")
                                    .font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    if detail.amenities.count > 8 {
                        Button(NuiteeCopy.text(showAllAmenities ? "Скрыть удобства" : "Все удобства", showAllAmenities ? "Yashirish" : "Barcha qulayliklar", showAllAmenities ? "Show less" : "All amenities", settings.language)) {
                            withAnimation { showAllAmenities.toggle() }
                        }.tint(.primary)
                    }
                    if !detail.description.isEmpty {
                        sectionTitle(NuiteeCopy.text("Об отеле", "Mehmonxona haqida", "About this hotel", settings.language))
                        Text(detail.description).font(.subheadline)
                    }
                }
                IumrahHotelStaySummary(checkin: checkin, checkout: checkout, nights: nights,
                    adults: adults, children: childrenAges.count, checkinTime: detail?.checkin,
                    checkoutTime: detail?.checkout, editableStay: onSelectRate == nil ? AnyView(staySelector) : nil)
                if onSelectRate != nil {
                    IumrahHotelMealsEditor(selection: $selectedMeals, stars: hotel.roundedStars,
                        city: hotel.city, included: commonSupplierMeals)
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .iumrahLiveInformationCard(padding: 0)
                }
                IumrahHotelReviewsSection(hotelID: hotel.id, rating: detail?.rating ?? hotel.rating,
                                          reviewCount: detail?.reviewCount ?? hotel.reviewCount)
                sectionTitle(NuiteeCopy.text("Выберите номер", "Xona tanlang", "Choose a room", settings.language)).id("nuitee.rooms")
                Text(NuiteeCopy.text("Цена и наличие будут повторно проверены после оформления заявки, до оплаты.", "Mavjudlik va narx arizadan keyin, to‘lovdan oldin tekshiriladi.", "Availability and price are checked after your request, before payment.", settings.language)).font(.caption).foregroundStyle(.secondary)
                if cataloguePriceForStay && rates.isEmpty && (ratesLoading || ratesError != nil), initialPriceContext == priceContext,
                   let previous = hotel.minimumRate, previous.currency.uppercased() == "USD", previous.price.isFinite, previous.price > 0 {
                    VStack(alignment: .leading, spacing: 5) {
                        if let name = previous.roomName, !name.isEmpty { Text(name).font(.headline) }
                        Text(NuiteeCopy.text("Последняя цена из каталога", "Katalogdagi oxirgi narx", "Last catalogue price", settings.language)).font(.caption).foregroundStyle(.secondary)
                        Text(NuiteeHotelService.usd(previous.price)).font(.title2.bold())
                        Text(NuiteeCopy.text("Цена будет повторно проверена после оформления заявки.", "Ariza yuborilgach narx qayta tekshiriladi.", "Price will be rechecked after you submit your request.", settings.language)).font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                if ratesLoading && rates.isEmpty { IumrahDiscoveryStatus(kind: .loading, title: NuiteeCopy.text("Проверяем номера", "Xonalar tekshirilmoqda", "Checking rooms", settings.language)) }
                else if ratesError != nil && rates.isEmpty {
                    IumrahDiscoveryStatus(kind: .failed, title: NuiteeCopy.text("Не удалось загрузить цены", "Narxlarni yuklab bo‘lmadi", "Could not load prices", settings.language),
                        symbol: "wifi.exclamationmark", actionTitle: NuiteeCopy.text("Повторить", "Qayta urinish", "Retry", settings.language), action: { Task { await refreshRates() } })
                } else if rates.isEmpty && !ratesCompleted { IumrahDiscoveryStatus(kind: .loading, title: NuiteeCopy.text("Проверяем номера", "Xonalar tekshirilmoqda", "Checking rooms", settings.language)) }
                else if rates.isEmpty {
                    // Reaching this branch means the server confirmed an empty answer
                    // (availabilityConfirmed == true); ambiguous empties throw above.
                    Text(NuiteeCopy.text("На эти даты свободных номеров нет. Попробуйте другие даты или число гостей.",
                                         "Bu sanalarda bo‘sh xona yo‘q. Boshqa sana yoki mehmonlar sonini tanlang.",
                                         "No rooms available for these dates. Try other dates or guest count.", settings.language))
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    if ratesError != nil {
                        Text(NuiteeCopy.text("Показана последняя цена. Перед выбором номера обновите тариф.", "Oxirgi narx ko‘rsatilgan. Xonani tanlashdan oldin yangilang.", "Last price shown. Refresh the rate before selecting a room.", settings.language)).font(.caption).foregroundStyle(.secondary)
                        Button(NuiteeCopy.text("Обновить цены", "Narxlarni yangilash", "Refresh prices", settings.language)) { Task { await refreshRates() } }.tint(.primary)
                    }
                    ForEach(loadedRatesKey == reloadID ? rates : []) { rate in
                        rateCard(rate)
                    }
                }
                cancellationAndPrivacy
                if let detail {
                    if !detail.importantInformation.isEmpty {
                        sectionTitle(NuiteeCopy.text("Важная информация", "Muhim maʼlumotlar", "Important information", settings.language))
                        Text(detail.importantInformation).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if !detail.policies.isEmpty {
                        sectionTitle(NuiteeCopy.text("Правила отеля", "Mehmonxona qoidalari", "Property policies", settings.language))
                        ForEach(detail.policies) { policy in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(policy.title).font(.subheadline.weight(.semibold))
                                Text(policy.description).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if let lat = detail.latitude, let lon = detail.longitude, (-90...90).contains(lat), (-180...180).contains(lon) {
                        sectionTitle(NuiteeCopy.text("Расположение", "Joylashuv", "Location", settings.language))
                        if let mosque = mosqueDistance(latitude: lat, longitude: lon) {
                            Label(mosque, systemImage: "figure.walk")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        Map(initialPosition: .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: lat, longitude: lon), span: MKCoordinateSpan(latitudeDelta: 0.018, longitudeDelta: 0.018)))) {
                            Marker(detail.name, coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon))
                        }
                        .frame(height: 195).clipShape(RoundedRectangle(cornerRadius: 21))
                    }
                } else if detailError != nil {
                    Text(NuiteeCopy.text("Не удалось загрузить информацию об отеле", "Mehmonxona haqida ma’lumot yuklanmadi", "Could not load hotel information", settings.language)).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 14)
            .padding(.bottom, IumrahFoundation.Space.section)
        }
        .onChange(of: galleryScrollToRooms) { _, value in
            if value { withAnimation(.snappy) { scrollProxy.scrollTo("nuitee.rooms", anchor: .top) }; galleryScrollToRooms = false }
        }
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .navigationTitle(NuiteeCopy.text("Отель", "Mehmonxona", "Hotel", settings.language))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.iumrahPageBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(Color.iumrahInk)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: hotel.name + " — " + (hotel.address ?? hotel.city)) {
                    Image(systemName: "square.and.arrow.up")
                }
                IumrahPageHelpButton(inSystemToolbar: true)
            }
        }
        .modifier(IumrahHelpOverlayHost(enabled: true, explicitContext: IumrahHelpContext(key: ratesLoading || !ratesCompleted ? "hotel.loading" : ratesError != nil ? "hotel.rates_error" : rates.isEmpty ? (onSelectRate == nil ? "hotel.no_rates" : "hotel.package_no_rates") : chosenOffer != nil ? "hotel.saved" : "hotel.details")))
        .onAppear {
            HomePersonalizationStore.shared.visitHotel(.init(hotel: hotel, checkin: checkin, nights: nights, adults: adults, sandbox: sandbox), owner: HomePersonalizationStore.owner(account))
        }
        .task(id: hotel.id + "|" + settings.language.hotelContentCode) { await refreshDetail() }
        .task(id: reloadID) { if initialPriceContext == nil { initialPriceContext = priceContext }; await refreshRates(force: false) }
        .fullScreenCover(isPresented: $isGalleryPresented) {
            NuiteeHotelGallery(images: photos, hotelName: hotel.name, rooms: detail?.rooms ?? [], onChooseRooms: { isGalleryPresented = false; galleryScrollToRooms = true })
        }
        .navigationDestination(item: $expandedRoomRate) { rate in
            NuiteeRoomDetailsPage(
                hotelName: hotel.name,
                rate: rate,
                room: detail?.rooms.first(where: { $0.id == rate.roomId }),
                nights: nights,
                indicative: ratesSandbox,
                onAdd: { saveRate(rate); expandedRoomRate = nil }
            )
        }
        .alert(NuiteeCopy.text("Выбор номера сохранён", "Xona tanlovi saqlandi", "Room selection saved", settings.language), isPresented: $showSaveConfirmation) {
            Button(NuiteeCopy.text("Понятно", "Tushunarli", "OK", settings.language), role: .cancel) { }
        } message: {
            Text(NuiteeCopy.text("Отель добавлен в план поездки.", "Mehmonxona safar rejasiga qo‘shildi.", "Hotel added to your trip plan.", settings.language))
        }
    }

    private var collage: some View {
        let hero = Array(photos.prefix(5))
        return VStack(spacing: 4) {
            if !hero.isEmpty {
                HStack(spacing: 4) {
                    ForEach(0..<min(2, hero.count), id: \.self) { idx in
                        HotelCachedImage(rawURL: hero[idx])
                            .frame(maxWidth: .infinity)
                            .frame(height: 156)
                    }
                }
                if hero.count > 2 {
                    HStack(spacing: 4) {
                        ForEach(2..<hero.count, id: \.self) { idx in
                            ZStack {
                                HotelCachedImage(rawURL: hero[idx])
                                if idx == 4 && photos.count > 5 {
                                    Color.black.opacity(0.35)
                                    Text("+\(photos.count - 5)")
                                        .font(.title3.weight(.bold)).foregroundStyle(.white)
                                }
                            }.frame(maxWidth: .infinity).frame(height: 96)
                        }
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle())
        .onTapGesture { if !photos.isEmpty { isGalleryPresented = true } }
        .overlay(alignment: .bottomTrailing) {
            if !photos.isEmpty {
                Label("\(photos.count)", systemImage: "photo.on.rectangle")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .iumrahControlSurface(in: Capsule())
                    .padding(10)
            }
        }
    }

    private var staySelector: some View {
        VStack(alignment: .leading, spacing: 13) {
            sectionTitle(NuiteeCopy.text("Даты проживания", "Yashash sanalari", "Stay dates", settings.language))
            VStack(spacing: IumrahDiscoveryLayout.formSpacing) {
                DatePicker(NuiteeCopy.text("Заезд", "Kirish", "Check-in", settings.language), selection: $checkin, in: Date()..., displayedComponents: .date)
                    .datePickerStyle(.compact).iumrahDiscoveryFormRow()
                Stepper("\(nights) " + NuiteeCopy.text("ночей", "tun", "nights", settings.language), value: $nights, in: 1...28)
                    .iumrahDiscoveryFormRow()
            }
            Stepper("\(adults) " + NuiteeCopy.text("взрослых", "kattalar", "adults", settings.language), value: $adults, in: 1...6)
                .font(.subheadline).iumrahDiscoveryFormRow()
            Text("\(checkin.formatted(date: .abbreviated, time: .omitted)) — \(checkout.formatted(date: .abbreviated, time: .omitted))")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // An inclusion can be promised before room selection only if every offer has it.
    private var commonSupplierMeals: HotelMealChoices {
        guard !rates.isEmpty else { return HotelMealChoices() }
        return HotelMealChoices(breakfast: rates.allSatisfy { $0.supplierMeals.breakfast },
            lunch: rates.allSatisfy { $0.supplierMeals.lunch }, dinner: rates.allSatisfy { $0.supplierMeals.dinner })
    }

    private func saveRate(_ rate: NuiteeRoomRate) {
        guard loadedRatesKey == reloadID, !ratesLoading, ratesError == nil, rates.contains(rate), rate.isUsable,
              loadedRatesAt.map({ Date().timeIntervalSince($0) >= 0 && Date().timeIntervalSince($0) < 300 }) == true else {
            Task { await refreshRates(force: true) }; return
        }
        if let onSelectRate { onSelectMeals?(selectedMeals); onSelectRate(rate); dismiss(); return }
        NuiteeStaySelectionStore.shared.save(NuiteeSelectedStay(
            provider: "nuitee", hotelId: hotel.id, hotelName: hotel.name, city: hotel.city,
            checkin: dateISO(checkin), checkout: dateISO(checkout), adults: adults,
            offerId: rate.offerId, roomId: rate.roomId, roomName: rate.roomName,
            totalUSD: rate.price, mealPlan: rate.mealPlan, cancellationTag: rate.cancellationTag,
            selectedAt: Date()
        ))
        chosenOffer = rate
        showSaveConfirmation = true
    }

    private func rateCard(_ rate: NuiteeRoomRate) -> some View {
        let room = detail?.rooms.first(where: { $0.id == rate.roomId })
        return VStack(alignment: .leading, spacing: 12) {
            NuiteeRoomPhotoCarousel(images: room?.images ?? [], height: 176)
            Text(IumrahHotelRoomTitle.display(rate: rate.roomName, room: room?.name, fallback: NuiteeCopy.text("Номер", "Xona", "Room", settings.language))).font(.headline)
            if IumrahHotelRoomTitle.clean(rate.roomName) != rate.roomName, room?.amenities.isEmpty != false, !rate.roomName.isEmpty {
                Text(rate.roomName).font(.caption).foregroundStyle(.secondary).lineLimit(3)
            }
            if let room {
                if let capacity = room.maxOccupancy, capacity > 0 {
                    Label("\(capacity) " + NuiteeCopy.text("гостя", "mehmon", "guests", settings.language), systemImage: "person.2")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !room.amenities.isEmpty {
                    Text(room.amenities.prefix(3).joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            if !rate.mealPlan.isEmpty {
                Label(rate.mealPlan, systemImage: "fork.knife")
                    .font(.caption).foregroundStyle(.secondary)
            }
            cancellationView(rate)
            Text(NuiteeHotelService.usd(rate.price))
                .font(.title2.weight(.bold))
            Text("\(nights) " + NuiteeCopy.text("ночей · за номер", "tun · xona uchun", "nights · per room", settings.language))
                .font(.caption).foregroundStyle(.secondary)
            Button {
                expandedRoomRate = rate
            } label: {
                HStack {
                    Text(NuiteeCopy.text("Подробнее о номере", "Xona haqida batafsil", "Room details", settings.language))
                    Spacer()
                    Image(systemName: "chevron.right")
                }.font(.subheadline.weight(.semibold)).frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
            }
            .buttonStyle(.plain)
            rateSelectionButton(rate)
        }
        .iumrahLiveInformationCard()
    }

    private func rateSelectionButton(_ rate: NuiteeRoomRate) -> some View {
            Button { saveRate(rate) } label: {
                Text(NuiteeCopy.text("Добавить в пакет Умры", "Umra paketiga qo‘shish", "Add to Umrah package", settings.language))
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(!rate.isUsable || ratesLoading)
    }

    private func cancellationView(_ rate: NuiteeRoomRate) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(rate.refundable
                  ? NuiteeCopy.text("Возвратный тариф — проверьте сроки", "Qaytariladigan tarif — muddatlarni tekshiring", "Refundable — check deadline", settings.language)
                  : NuiteeCopy.text("Невозвратный тариф", "Qaytarilmaydigan tarif", "Non-refundable rate", settings.language), systemImage: rate.refundable ? "arrow.uturn.backward.circle" : "exclamationmark.circle")
                .font(.subheadline.weight(.semibold))
            if !rate.cancellationDescription.isEmpty { Text(rate.cancellationDescription).font(.footnote) }
            ForEach(Array(rate.cancellationDeadlines.enumerated()), id: \.offset) { entry in
                Text(NuiteeCopy.text("Срок отмены: ", "Bekor qilish muddati: ", "Cancel by: ", settings.language)
                     + NuiteeHotelService.deadlineText(entry.element.until, locale: settings.language.localeIdentifier)
                     + (entry.element.amount.map {
                        NuiteeCopy.text(" · штраф ", " · jarima ", " · penalty ", settings.language)
                        + NuiteeHotelService.usd($0)
                       } ?? ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !rate.chargeOnArrival.isEmpty {
                Text(NuiteeCopy.text("Некоторые налоги/сборы оплачиваются отдельно в отеле.", "Baʼzi soliqlar va yig‘imlar mehmonxonada alohida to‘lanadi.", "Some taxes and fees are paid at the hotel.", settings.language))
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(Array(rate.chargeOnArrival.enumerated()), id: \.offset) { entry in
                    if let amount = entry.element.amount {
                        Text(amount.formatted(.currency(code: entry.element.currency)))
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
        }
    }

    // Coordinates provide an approximate straight-line distance, never a walking ETA.
    private func mosqueDistance(latitude: Double, longitude: Double) -> String? {
        let cityKey = hotel.city.lowercased()
        let makkah = cityKey.contains("makk") || cityKey.contains("mecc") || cityKey.contains("مكة")
        let madinah = cityKey.contains("madin") || cityKey.contains("medin") || cityKey.contains("المدينة")
        guard makkah || madinah else { return nil }
        let mosque = makkah
            ? CLLocation(latitude: 21.4225, longitude: 39.8262)
            : CLLocation(latitude: 24.4672, longitude: 39.6111)
        let kms = CLLocation(latitude: latitude, longitude: longitude).distance(from: mosque) / 1000
        guard kms.isFinite else { return nil }
        let name = makkah
            ? NuiteeCopy.text("Харама", "Masjidul Harom", "Masjid al-Haram", settings.language)
            : NuiteeCopy.text("Мечети Пророка", "Masjidun Nabaviy", "Prophet's Mosque", settings.language)
        let prefix = NuiteeCopy.text("По прямой до", "To‘g‘ri masofa:", "Straight-line to", settings.language)
        return "\(prefix) \(name): \(String(format: "%.1f", kms)) "
            + NuiteeCopy.text("км", "km", "km", settings.language)
    }

    private var cancellationAndPrivacy: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(NuiteeCopy.text("Возврат и конфиденциальность", "Qaytarish va maxfiylik", "Cancellation & privacy", settings.language))
            Text(NuiteeCopy.text(
                "Условия проживания, отмены и возврата уточняются перед оплатой.",
                "Yashash, bekor qilish va qaytarish shartlari to‘lovdan oldin aniqlashtiriladi.",
                "Stay, cancellation and refund terms will be confirmed before payment.", settings.language
            )).font(.footnote).foregroundStyle(.secondary)

        }
        .padding(16)
        .iumrahLiveInformationCard(padding: 0)
    }

    private func sectionTitle(_ value: String) -> some View {
        Text(value).font(IumrahType.sectionTitle)
    }
    private func dateISO(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
    private func refreshDetail() async {
        let language = settings.language.hotelContentCode
        let key = hotel.id + "|" + language
        guard loadedDetailKey != key else { return }
        if let saved = await NuiteeHotelDetailCache.shared.read(hotel.id, language: language, allowStale: true),
           !Task.isCancelled, key == hotel.id + "|" + settings.language.hotelContentCode {
            detail = saved; detailError = nil
        }
        do {
            let value = try await service.detail(hotelID: hotel.id, language: language)
            guard !Task.isCancelled, key == hotel.id + "|" + settings.language.hotelContentCode else { return }
            detail = value; detailError = nil; loadedDetailKey = key
        } catch {
            guard !Task.isCancelled, key == hotel.id + "|" + settings.language.hotelContentCode else { return }
            detailError = error.localizedDescription
        }
    }
    private func refreshRates(force: Bool = true) async {
        let key = reloadID
        let requestID = UUID()
        ratesRequestID = requestID
        let requestedCheckin = checkin, requestedCheckout = checkout, requestedAdults = adults
        let requestedChildren = childrenAges
        let scope = service.rateScope(hotelID: hotel.id, checkin: requestedCheckin, checkout: requestedCheckout, adults: requestedAdults, childrenAges: requestedChildren)
        ratesLoading = true; ratesCompleted = false; ratesError = nil
        if loadedRatesKey != key { rates = []; loadedRatesAt = nil; chosenOffer = nil; expandedRoomRate = nil }
        defer { if ratesRequestID == requestID { ratesLoading = false; ratesCompleted = true } }
        // Present the exact offers behind the list price before touching the network.
        if let previous = await NuiteeRateSnapshotStore.shared.previous(scope), ratesRequestID == requestID, key == reloadID, !Task.isCancelled {
            rates = previous.rates; ratesSandbox = previous.envelope.sandbox
            loadedRatesKey = key; loadedRatesAt = previous.receivedAt
        }
        do {
            let result = try await service.rateSnapshot(hotelID: hotel.id, checkin: requestedCheckin, checkout: requestedCheckout, adults: requestedAdults, childrenAges: requestedChildren, language: settings.language.hotelContentCode, forceRefresh: force)
            guard ratesRequestID == requestID, key == reloadID, !Task.isCancelled else { return }
            ratesSandbox = result.envelope.sandbox
            rates = result.rates
            loadedRatesKey = key; loadedRatesAt = result.receivedAt
            onRatesLoaded?(requestedCheckin, requestedCheckout, requestedAdults, rates)
        } catch {
            guard ratesRequestID == requestID, key == reloadID, !Task.isCancelled else { return }
            ratesError = error.localizedDescription
        }
    }

}

private struct NuiteeHotelGallery: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettingsStore
    let images: [String]
    let hotelName: String
    var rooms: [NuiteeRoomDescription] = []
    var onChooseRooms: (() -> Void)? = nil
    @State private var selection = "all"
    @State private var viewer: PhotoSelection?
    private struct PhotoSelection: Identifiable { let id = UUID(); let index: Int }
    private struct Album: Identifiable { let id: String; let title: String; let images: [String] }
    private var albums: [Album] {
        [Album(id: "all", title: NuiteeCopy.text("Все фотографии", "Barcha suratlar", "All photos", settings.language), images: IumrahHotelPhotoIdentity.unique(images + rooms.flatMap(\.images)))] + rooms.filter { !$0.images.isEmpty }.map { Album(id: $0.id, title: IumrahHotelRoomTitle.display(rate: $0.name, fallback: NuiteeCopy.text("Номер", "Xona", "Room", settings.language)), images: IumrahHotelPhotoIdentity.unique($0.images)) }
    }
    private var current: [String] { (albums.first(where: { $0.id == selection }) ?? albums[0]).images }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(albums) { album in
                                Button { selection = album.id } label: {
                                    VStack(alignment: .leading, spacing: 7) {
                                        HotelCachedImage(rawURL: album.images.first, thumbnailPixelDimension: 320)
                                            .frame(width: 108, height: 82).clipped().clipShape(RoundedRectangle(cornerRadius: 9))
                                        Text(album.title).font(.caption.weight(.semibold)).lineLimit(2).frame(width: 108, alignment: .leading)
                                        Text("\(album.images.count)").font(.caption2).foregroundStyle(.secondary)
                                    }
                                    .padding(8).background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 15))
                                    .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(selection == album.id ? Color.primary : Color.clear, lineWidth: 2))
                                }.buttonStyle(.plain).accessibilityAddTraits(selection == album.id ? .isSelected : [])
                            }
                        }.padding(2)
                    }
                    Text("\(current.count) · " + (albums.first(where: { $0.id == selection })?.title ?? "")).font(.headline)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                        ForEach(current.indices, id: \.self) { index in
                            Button { viewer = PhotoSelection(index: index) } label: {
                                Color.clear.aspectRatio(1, contentMode: .fit).overlay {
                                    HotelCachedImage(rawURL: current[index], thumbnailPixelDimension: 640)
                                }.clipped().clipShape(RoundedRectangle(cornerRadius: 10))
                            }.buttonStyle(.plain)
                        }
                    }
                }.padding(16)
            }
            .background(Color.iumrahPageBackground)
            .navigationTitle(NuiteeCopy.text("Фотографии", "Suratlar", "Photos", settings.language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.iumrahPageBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(Color.iumrahInk)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button { dismiss() } label: { Image(systemName: "xmark") } }; ToolbarItem(placement: .topBarTrailing) { ShareLink(item: hotelName) { Image(systemName: "square.and.arrow.up") } } }
            .safeAreaInset(edge: .bottom) {
                if let onChooseRooms {
                    Button(action: onChooseRooms) { Text(NuiteeCopy.text("Выбрать номера", "Xonalarni tanlash", "Choose rooms", settings.language)) }
                        .buttonStyle(IumrahPrimaryButtonStyle()).padding(16).background(Color.iumrahPageBackground)
                }
            }
            .fullScreenCover(item: $viewer) { value in NuiteePhotoViewer(images: current, initialIndex: value.index) }
        }
    }
}

private struct NuiteePhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let images: [String]
    @State private var index: Int
    init(images: [String], initialIndex: Int) { self.images = images; _index = State(initialValue: initialIndex) }
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(images.indices, id: \.self) { i in
                    HotelCachedImage(rawURL: images[i], contentMode: .fit).tag(i)
                }
            }.tabViewStyle(.page(indexDisplayMode: .never))
            Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).padding(14).foregroundStyle(.white).background(.white.opacity(0.18), in: Circle()) }.padding()
        }.overlay(alignment: .bottom) { Text("\(index + 1) / \(images.count)").foregroundStyle(.white).padding() }
    }
}

// Only missing catalogue media triggers a bounded, shared hotel-detail request.
private actor NuiteePreviewPhotoLoader {
    static let shared = NuiteePreviewPhotoLoader()
    private var cache: [String: (date: Date, images: [String])] = [:]
    private var inFlight: [String: Task<[String], Never>] = [:]
    func photos(hotelID: String) async -> [String] {
        if let cached = cache[hotelID], Date().timeIntervalSince(cached.date) < (cached.images.isEmpty ? 120 : 1800) { return cached.images }
        if let pending = inFlight[hotelID] { return await pending.value }
        while inFlight.count >= 3 {
            try? await Task.sleep(for: .milliseconds(180))
            if Task.isCancelled { return [] }
            if let cached = cache[hotelID], Date().timeIntervalSince(cached.date) < (cached.images.isEmpty ? 120 : 1800) { return cached.images }
            if let pending = inFlight[hotelID] { return await pending.value }
        }
        guard !Task.isCancelled else { return [] }
        let task = Task<[String], Never> {
            guard let detail = try? await NuiteeHotelService().detail(hotelID: hotelID) else { return [] }
            return Array(IumrahHotelPhotoIdentity.unique(detail.images + detail.rooms.flatMap(\.images)).prefix(30))
        }
        inFlight[hotelID] = task
        let result = await task.value
        inFlight[hotelID] = nil
        if cache.count >= 250 && cache[hotelID] == nil { cache.removeAll() }
        cache[hotelID] = (Date(), result)
        return result
    }
}

private struct NuiteeRoomPhotoCarousel: View {
    let images: [String]
    let height: CGFloat
    @State private var showGallery = false
    private var photos: [String] { IumrahHotelPhotoIdentity.unique(images) }
    var body: some View {
        if !photos.isEmpty {
            Button { showGallery = true } label: {
                GeometryReader { proxy in
                    HStack(spacing: 3) {
                        HotelCachedImage(rawURL: photos[0]).frame(width: photos.count > 1 ? proxy.size.width * 0.64 : proxy.size.width, height: height).clipped()
                        if photos.count > 1 {
                            VStack(spacing: 3) {
                                HotelCachedImage(rawURL: photos[1]).frame(height: photos.count > 2 ? (height - 3) / 2 : height).clipped()
                                if photos.count > 2 {
                                    HotelCachedImage(rawURL: photos[2]).frame(height: (height - 3) / 2).clipped().overlay {
                                        if photos.count > 3 { Color.black.opacity(0.45); Text("+\(photos.count - 3)").font(.title3.bold()).foregroundStyle(.white) }
                                    }
                                }
                            }.frame(width: max(1, proxy.size.width * 0.36 - 3))
                        }
                    }
                }.frame(height: height).clipShape(RoundedRectangle(cornerRadius: 17))
            }.buttonStyle(.plain)
            .fullScreenCover(isPresented: $showGallery) { NuiteeHotelGallery(images: photos, hotelName: "") }
        }
    }
}

private struct NuiteeRoomDetailsPage: View {
    @EnvironmentObject private var settings: AppSettingsStore
    let hotelName: String
    let rate: NuiteeRoomRate
    let room: NuiteeRoomDescription?
    let nights: Int
    let indicative: Bool
    let onAdd: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                    IumrahPageHelpCard("hotel.rate_details")
                    NuiteeRoomPhotoCarousel(images: room?.images ?? [], height: 260)
                    Text(IumrahHotelRoomTitle.display(rate: rate.roomName, room: room?.name, fallback: NuiteeCopy.text("Номер", "Xona", "Room", settings.language))).font(.title2.bold())
                    Text(hotelName).font(.subheadline).foregroundStyle(.secondary)
                    if IumrahHotelRoomTitle.clean(rate.roomName) != rate.roomName, room?.amenities.isEmpty != false, !rate.roomName.isEmpty {
                        Text(rate.roomName).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let room {
                        if !room.description.isEmpty { Text(room.description).font(.body) }
                        if let maxOccupancy = room.maxOccupancy {
                            Label("\(maxOccupancy) " + NuiteeCopy.text("гостей", "mehmon", "guests", settings.language), systemImage: "person.2")
                        }
                        ForEach(room.amenities, id: \.self) { amenity in
                            Label(amenity, systemImage: "checkmark.circle")
                                .font(.subheadline)
                        }
                    }
                    if !rate.mealPlan.isEmpty {
                        Label(rate.mealPlan, systemImage: "fork.knife")
                    }
                    Divider()
                    if indicative {
                        Text(NuiteeCopy.text("Условия проживания и отмены уточним перед оплатой.", "Yashash va bekor qilish shartlari to‘lovdan oldin tasdiqlanadi.", "Stay and cancellation terms will be confirmed before payment.", settings.language)).font(.footnote).foregroundStyle(.secondary)
                    } else {
                    Text(rate.refundable ?
                        NuiteeCopy.text("Возвратный тариф", "Qaytariladigan tarif", "Refundable rate", settings.language) :
                        NuiteeCopy.text("Невозвратный тариф", "Qaytarilmaydigan tarif", "Non-refundable rate", settings.language))
                        .font(.headline)
                    if !rate.cancellationDescription.isEmpty { Text(rate.cancellationDescription) }
                    ForEach(rate.cancellationDeadlines, id: \.until) { deadline in
                        Text(NuiteeHotelService.deadlineText(deadline.until, locale: settings.language.localeIdentifier) + (deadline.amount.map { " · " + NuiteeHotelService.usd($0) } ?? ""))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if !rate.chargeOnArrival.isEmpty {
                        Text(NuiteeCopy.text("Оплачивается в отеле", "Mehmonxonada to‘lanadi", "Pay at property", settings.language)).font(.headline)
                        ForEach(Array(rate.chargeOnArrival.enumerated()), id: \.offset) { entry in
                            if let amount = entry.element.amount { Text(amount.formatted(.currency(code: entry.element.currency))) }
                        }
                    }
                    }
                    Text(NuiteeHotelService.usd(rate.price))
                        .font(.title.bold()).monospacedDigit()
                    Text("\(nights) " + NuiteeCopy.text("ночей · 1 номер", "tun · 1 xona", "nights · 1 room", settings.language))
                        .font(.caption).foregroundStyle(.secondary)
                    Text(NuiteeCopy.text("Наличие и стоимость проверим после заявки, до оплаты", "Mavjudlik va narx arizadan keyin, to‘lovdan oldin tekshiriladi", "We check availability and price after your request, before payment", settings.language))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(IumrahDesign.cardPadding)
                .padding(.bottom, IumrahFoundation.Space.section)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                IumrahDiscoveryFooter {
                Button(action: onAdd) {
                    Text(NuiteeCopy.text("Добавить в пакет Умры", "Umra paketiga qo‘shish", "Add to Umrah package", settings.language))
                }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .disabled(rate.offerId.isEmpty)
                }
            }
            .navigationTitle(NuiteeCopy.text("Номер", "Xona", "Room", settings.language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.iumrahPageBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .tint(Color.iumrahInk)
            .toolbar(.hidden, for: .tabBar)
    }
}

private struct NuiteeStayCalendarSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettingsStore
    @Binding var checkin: Date
    @Binding var nights: Int
    @State private var proposedStart: Date = .now
    @State private var proposedEnd: Date = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    @State private var choosingEnd = false
    private let calendar = Calendar.current

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    Text(choosingEnd
                        ? NuiteeCopy.text("Выберите дату выезда", "Chiqish sanasini tanlang", "Select check-out", settings.language)
                        : NuiteeCopy.text("Выберите дату заезда", "Kirish sanasini tanlang", "Select check-in", settings.language))
                        .font(.headline)
                    HStack {
                        Label(proposedStart.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
                        Spacer()
                        Image(systemName: "arrow.right")
                        Spacer()
                        Label(proposedEnd.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
                    }
                    .font(.subheadline.weight(.semibold))
                    ForEach(0..<6, id: \.self) { offset in
                        monthGrid(offset: offset)
                    }
                }
                .padding(IumrahDesign.cardPadding)
            }
            .navigationTitle(NuiteeCopy.text("Даты проживания", "Yashash sanalari", "Stay dates", settings.language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(NuiteeCopy.text("Отмена", "Bekor qilish", "Cancel", settings.language)) { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                Button {
                    checkin = proposedStart
                    nights = max(1, min(28, calendar.dateComponents([.day], from: proposedStart, to: proposedEnd).day ?? 1))
                    dismiss()
                } label: {
                    Text(NuiteeCopy.text("Выбрать даты", "Sanalarni tanlash", "Select dates", settings.language)
                         + " · \(max(1, calendar.dateComponents([.day], from: proposedStart, to: proposedEnd).day ?? 1)) "
                         + NuiteeCopy.text("ночей", "tun", "nights", settings.language))
                        .font(.headline)
                }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .padding(.horizontal, 18).padding(.vertical, 8)
                .background(Color.iumrahPageBackground)
            }
        }
        .onAppear {
            proposedStart = calendar.startOfDay(for: checkin)
            proposedEnd = calendar.date(byAdding: .day, value: nights, to: proposedStart) ?? proposedStart
        }
    }

    private func monthGrid(offset: Int) -> some View {
        let firstMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: Date())) ?? Date()
        let month = calendar.date(byAdding: .month, value: offset, to: firstMonth) ?? firstMonth
        let range = calendar.range(of: .day, in: .month, for: month) ?? 1..<29
        let weekday = calendar.component(.weekday, from: month)
        let firstOffset = (weekday - calendar.firstWeekday + 7) % 7
        return VStack(alignment: .leading, spacing: 12) {
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 7) {
                ForEach(0..<firstOffset, id: \.self) { _ in Color.clear.frame(height: 40) }
                ForEach(Array(range), id: \.self) { day in
                    if let date = calendar.date(byAdding: .day, value: day - 1, to: month) {
                        let today = calendar.startOfDay(for: Date())
                        let maxStayEnd = calendar.date(byAdding: .day, value: 28, to: proposedStart) ?? proposedStart
                        let selectable = date >= today && date <= (calendar.date(byAdding: .day, value: 730, to: today) ?? today)
                            && (!choosingEnd || date <= maxStayEnd || date <= proposedStart)
                        let isEdge = calendar.isDate(date, inSameDayAs: proposedStart) || calendar.isDate(date, inSameDayAs: proposedEnd)
                        let inside = date > proposedStart && date < proposedEnd
                        Button {
                            if !choosingEnd || date <= proposedStart {
                                proposedStart = date
                                proposedEnd = calendar.date(byAdding: .day, value: 1, to: date) ?? date
                                choosingEnd = true
                            } else {
                                proposedEnd = date
                                choosingEnd = false
                            }
                        } label: {
                            Text("\(day)")
                                .font(.subheadline.weight(isEdge ? .bold : .regular))
                                .foregroundStyle(isEdge ? Color.iumrahPrimaryButtonText : selectable ? Color.iumrahInk : Color.iumrahMuted.opacity(0.45))
                                .frame(maxWidth: .infinity).frame(height: 40)
                                .background(isEdge ? Color.iumrahPrimaryButtonBackground : inside ? Color.iumrahInk.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .disabled(!selectable)
                    }
                }
            }
        }
        .padding(.vertical, 10)
    }
}
