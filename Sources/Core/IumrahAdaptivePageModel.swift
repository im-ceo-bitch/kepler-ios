import Foundation

/// Semantic navigation identities, independent of position in the native TabView.
enum AppTab: String, Hashable, CaseIterable {
    case home, hotels, booking, care, account, flights, documents
}

enum IumrahPageAction: String, Hashable, CaseIterable {
    case overview, status, payment, passports, schedule, flights, hotels, team, guide, prayer, weather, esim, documents, wallet, care, profile, notifications, saved, history, discovery, terms, feedback, airport, tracking, baggage, preparation, services, nextEvent, updates, benefits

    var title: String {
        switch self {
        case .overview: return "Состав поездки"
        case .status: return "Статус"
        case .payment: return "Оплата"
        case .passports: return "Паломники"
        case .schedule: return "Программа"
        case .flights: return "Рейсы"
        case .hotels: return "Отели"
        case .team: return "Трансфер и гид"
        case .guide: return "Гид по умре"
        case .prayer: return "Время молитв"
        case .weather: return "Погода"
        case .esim: return "eSIM"
        case .documents: return "Документы"
        case .wallet: return "iumrah ID"
        case .care: return "Поддержка"
        case .profile: return "Профиль"
        case .notifications: return "Уведомления"
        case .saved: return "Сохранённое"
        case .history: return "История"
        case .discovery: return "Создать поездку"
        case .terms: return "Условия"
        case .feedback: return "Отзыв"
        case .airport: return "Табло аэропорта"
        case .tracking: return "Трекинг"
        case .baggage: return "Багаж"
        case .preparation: return "Подготовка"
        case .services: return "Что включено"
        case .nextEvent: return "Следующее событие"
        case .updates: return "Последние обновления"
        case .benefits: return "Ваши привилегии"
        }
    }
    var symbol: String {
        switch self {
        case .overview, .services: return "suitcase"
        case .status, .updates: return "clock"
        case .payment: return "creditcard"
        case .passports: return "person.2"
        case .schedule, .nextEvent: return "calendar"
        case .flights: return "airplane"
        case .hotels: return "bed.double"
        case .team: return "car.side"
        case .guide: return "headphones"
        case .prayer: return "moon.stars"
        case .weather: return "cloud.sun"
        case .esim: return "simcard"
        case .documents: return "doc.text"
        case .wallet: return "wallet.pass"
        case .care: return "heart"
        case .profile: return "person.crop.circle"
        case .notifications: return "bell"
        case .saved: return "bookmark"
        case .history: return "clock.arrow.circlepath"
        case .discovery: return "sparkles"
        case .terms: return "doc.plaintext"
        case .feedback: return "bubble.left"
        case .airport: return "list.bullet.rectangle"
        case .tracking: return "location.circle"
        case .baggage: return "suitcase.rolling"
        case .preparation: return "checklist"
        case .benefits: return "gift"
        }
    }
    var asset: String? {
        switch self {
        case .flights, .airport, .tracking, .baggage: return "IumrahFlightsHomeCard"
        case .hotels: return "IumrahHotelsShowcaseHero"
        case .team: return "TransferCarnival"
        case .guide, .prayer: return "PrayerWallpaperKaabaCorner"
        case .weather: return "MakkahBackground"
        case .esim: return "IumrahESIMHomeCard"
        case .documents, .wallet, .passports: return "IumrahLeatherWallet"
        case .care: return "IumrahCareShowcaseCard"
        case .discovery: return "IumrahConfiguratorHero"
        case .benefits: return "GiftCardTogether"
        case .preparation, .schedule, .history, .feedback: return "AboutIumrahPilgrims"
        case .services: return "GiftCardJourney"
        default: return nil
        }
    }
    /// These destinations are intentionally unavailable until their service block.
    var requiresFutureIntegration: Bool { false }
    var isMarketing: Bool { self == .benefits }
}

struct IumrahPageCard: Hashable, Identifiable {
    enum Style: String, Hashable { case live, standard, compact }
    let action: IumrahPageAction
    let title: String
    let subtitle: String
    let style: Style
    var id: IumrahPageAction { action }
    init(_ action: IumrahPageAction, _ title: String, _ subtitle: String, _ style: Style = .compact) {
        self.action = action; self.title = title; self.subtitle = subtitle; self.style = style
    }
}

struct IumrahPageDefinition: Hashable {
    let phase: IumrahJourneyPhase
    let tab: AppTab
    let title: String
    let subtitle: String
    let symbol: String
    let quick: [IumrahPageAction]
    let cards: [IumrahPageCard]
}

/// Operational facts supplied by the owning services. Absence is not a positive event.
struct IumrahCardContext {
    var hasUpcomingFlight = false
    var flightDisrupted = false
    var hasUnreadJourneyUpdate = false
    var hasNextEvent = false
    var stage: IumrahTripMoment? = nil
}

enum IumrahTripMoment: String, CaseIterable {
    case departure, arrival, checkIn, umrah, makkah, transfer, madinah, returning
    init?(serverKind: String) {
        switch serverKind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "-", with: "_") {
        case "departure", "outbound_departure", "outbound_flight", "outbounddeparture", "outboundflight": self = .departure
        case "arrival", "airport_arrival", "airportarrival", "airportexit", "airport_exit", "hoteltransfer", "hotel_transfer": self = .arrival
        case "checkin", "check_in", "hotel_checkin", "hotel_check_in", "hotelcheckin": self = .checkIn
        case "umrah", "perform_umrah", "performumrah": self = .umrah
        case "makkah", "makkah_stay", "makkahstay", "makkahziyarat": self = .makkah
        case "transfer", "intercity_transfer", "intercitytransfer", "airporttransfer", "airport_transfer": self = .transfer
        case "madinah", "madinah_stay", "madinahstay", "madinahziyarat": self = .madinah
        case "returning", "return_departure", "return_flight", "inbound_flight", "flighthome", "returnflight", "inboundflight": self = .returning
        default: return nil
        }
    }
    var priorities: [IumrahPageAction] {
        switch self {
        case .departure, .returning: return [.flights, .airport, .baggage, .documents, .team]
        case .arrival: return [.team, .hotels, .flights, .airport, .esim]
        case .checkIn: return [.hotels, .documents, .team]
        case .umrah: return [.guide, .prayer, .nextEvent, .weather]
        case .makkah, .madinah: return [.nextEvent, .prayer, .weather, .guide, .hotels]
        case .transfer: return [.team, .schedule, .hotels, .weather]
        }
    }
}

enum IumrahAdaptivePages {
    static func tabs(_ phase: IumrahJourneyPhase?) -> [AppTab] {
        [.home, .hotels, .booking, .care, .account]
    }
    static func title(_ tab: AppTab, phase: IumrahJourneyPhase?) -> String {
        switch tab {
        case .home: return "Главная"
        case .hotels: return "Отели"
        case .booking: return "Поездки"
        case .care: return "Поддержка"
        case .account: return "Профиль"
        case .flights: return "Рейсы"
        case .documents: return "Документы"
        }
    }
    static func symbol(_ tab: AppTab, phase: IumrahJourneyPhase?) -> String {
        switch tab {
        case .home: return "house"
        case .hotels: return "building.2"
        case .booking: return "suitcase"
        case .care: return "heart.fill"
        case .account: return "person.crop.circle"
        case .flights: return "airplane"
        case .documents: return "doc.on.doc"
        }
    }
    // The preview catalogue retains the original five destinations for each
    // stage. Real trips always use the app's persistent tab bar.
    static func previewTabs(_ phase: IumrahJourneyPhase) -> [AppTab] {
        definitions.filter { $0.phase == phase }.map(\.tab)
    }
    static func previewTitle(_ tab: AppTab, phase: IumrahJourneyPhase) -> String {
        switch (tab, phase) {
        case (.home, .travel): return "Сегодня"
        case (.booking, .travel): return "Маршрут"
        case (.booking, .payment), (.booking, .preparation), (.booking, .ready): return "Поездка"
        default: return title(tab, phase: phase)
        }
    }
    static func previewSymbol(_ tab: AppTab, phase: IumrahJourneyPhase) -> String {
        tab == .booking && phase == .travel ? "map" : symbol(tab, phase: phase)
    }
    static func normalized(_ tab: AppTab, phase: IumrahJourneyPhase?) -> AppTab { tabs(phase).contains(tab) ? tab : .booking }
    /// Explicit pre-existing workflows are presented separately without changing the five-tab matrix.
    static func usesLegacyDestination(_ tab: AppTab, phase: IumrahJourneyPhase?, explicit: Bool) -> Bool {
        !tabs(phase).contains(tab) || (phase != .discovery && explicit)
    }
    static func targetTab(for action: IumrahPageAction, phase: IumrahJourneyPhase, from: AppTab, preview: Bool = false) -> AppTab? {
        let target: AppTab?
        switch action {
        case .flights: target = .flights
        case .documents: target = .documents
        case .hotels: target = .hotels
        case .overview, .schedule: target = .booking
        case .care: target = .care
        case .profile: target = .account
        default: target = nil
        }
        let available = preview ? previewTabs(phase) : tabs(phase)
        guard let target, target != from, available.contains(target) else { return nil }
        return target
    }
    static func cards(for page: IumrahPageDefinition, context: IumrahCardContext) -> [IumrahPageCard] {
        let allowed = page.cards.filter { page.phase.allowsMarketing || !$0.action.isMarketing }
        guard page.tab == .home else { return allowed }
        var priority: [IumrahPageAction] = []
        if context.flightDisrupted { priority += [.flights, .notifications] }
        if context.hasUnreadJourneyUpdate { priority += [.notifications, .updates] }
        if context.hasNextEvent && page.phase == .travel { priority += [.nextEvent] }
        if let stage = context.stage, page.phase == .travel { priority += stage.priorities }
        if context.hasUpcomingFlight && (page.phase == .ready || page.phase == .travel) { priority += [.flights, .airport] }
        func rank(_ action: IumrahPageAction) -> Int { priority.firstIndex(of: action) ?? priority.count }
        return allowed.enumerated().sorted { a,b in
            let ar = rank(a.element.action), br = rank(b.element.action)
            return ar == br ? a.offset < b.offset : ar < br
        }.map(\.element)
    }
    static func definition(_ phase: IumrahJourneyPhase, _ tab: AppTab) -> IumrahPageDefinition? {
        if let page = definitions.first(where: { $0.phase == phase && $0.tab == tab }) { return page }
        // The former phase-specific tabs are now contextual destinations.
        // The hotel tab remains available with actual booking-backed content.
        if tab == .hotels {
            return p(phase, tab, "Ваши отели.", "Проживание в Мекке и Медине.", [.hotels, .overview, .care], [
                c(.hotels, "Проживание", "Отели выбранной поездки", .standard),
                c(.overview, "Состав поездки", "Услуги и данные бронирования"),
                c(.care, "Поддержка", "Связь с командой")])
        }
        if tab == .account {
            return p(phase, tab, "Ваш профиль.", "Личные данные и настройки.", [.profile, .wallet, .history], [
                c(.profile, "Профиль", "Личные данные", .standard),
                c(.wallet, "iumrah ID", "Идентификация"),
                c(.history, "История", "Поездки")])
        }
        return nil
    }
    private static func p(_ phase: IumrahJourneyPhase, _ tab: AppTab, _ title: String, _ subtitle: String, _ quick: [IumrahPageAction], _ cards: [IumrahPageCard]) -> IumrahPageDefinition {
        .init(phase: phase, tab: tab, title: title, subtitle: subtitle, symbol: tab == .home ? phase.symbol : symbol(tab, phase: phase), quick: quick, cards: cards)
    }
    private static func c(_ action: IumrahPageAction, _ title: String, _ subtitle: String, _ style: IumrahPageCard.Style = .compact) -> IumrahPageCard { .init(action, title, subtitle, style) }
    static let definitions: [IumrahPageDefinition] = [
        p(.discovery, .home, "Ваше путешествие начинается здесь.", "Индивидуальная умра для всей семьи.", [.discovery, .flights, .hotels, .services], [
            c(.discovery, "Собрать умру", "Индивидуальный конфигуратор и готовые предложения", .standard),
            c(.flights, "Прямые рейсы", "Выберите город вылета"),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.hotels, "Мекка и Медина", "Проживание в святых городах"),
            c(.services, "Что включено", "Услуги и сопровождение"),
            c(.benefits, "Ваши привилегии", "Бонусы и предложения"),
            c(.history, "Недавние действия", "История поиска"),
            c(.prayer, "Время молитв", "Мекка и Медина"),
            c(.weather, "Погода", "Святые города"),
            c(.guide, "Подготовка к умре", "Инструкции для паломников")]),
        p(.discovery, .hotels, "Ваш дом вдали от дома.", "Подберите проживание в Мекке и Медине.", [.hotels, .discovery, .saved], [
            c(.hotels, "Отели Мекки и Медины", "Каталог и карта", .standard),
            c(.discovery, "Собрать поездку", "Выберите проживание"),
            c(.saved, "Сохранённое", "Ваши предложения")]),
        p(.discovery, .booking, "Ваши путешествия.", "Создавайте и сохраняйте индивидуальные поездки.", [.discovery, .saved, .history], [
            c(.discovery, "Создать поездку", "Индивидуальная умра", .standard),
            c(.saved, "Сохранённые предложения", "Ваши варианты"),
            c(.history, "История", "Все поездки")]),
        p(.discovery, .care, "Мы рядом.", "Поможем организовать вашу индивидуальную умру.", [.care, .guide, .terms], [
            c(.care, "Связаться с командой", "Консультация", .standard),
            c(.guide, "Гид по умре", "Инструкции"),
            c(.terms, "Условия бронирования", "Подробности")]),
        p(.discovery, .account, "Ваше личное пространство.", "Управляйте личными данными и настройками.", [.profile, .saved, .history], [
            c(.profile, "Личные данные", "Семья и настройки", .standard),
            c(.saved, "Сохранённое", "Ваши предложения"),
            c(.history, "История поездок", "Архив")]),
        p(.verification, .home, "Проверяем вашу поездку.", "Уточняем доступность выбранных услуг.", [.status, .flights, .hotels, .care], [
            c(.status, "Прогресс проверки", "Статус бронирования", .live),
            c(.updates, "Последние обновления", "Изменения по заявке", .live),
            c(.notifications, "Важные уведомления", "Изменения по заявке", .live),
            c(.flights, "Выбранные авиабилеты", "Перелёт туда и обратно", .standard),
            c(.hotels, "Выбранные отели", "Мекка и Медина"),
            c(.team, "Трансфер и персональный гид", "Состав заявки"),
            c(.overview, "Предварительная стоимость", "Детализация"),
            c(.care, "Что произойдёт дальше", "Ваш консультант")]),
        p(.verification, .hotels, "Ваше будущее проживание.", "Проверяем выбранные вами отели.", [.hotels, .overview, .care], [
            c(.hotels, "Ваши отели", "Мекка и Медина", .standard),
            c(.overview, "Условия проживания", "Состав заявки"),
            c(.care, "Уточнить доступность", "Команда согласует замену при необходимости"),
            c(.weather, "Погода в городах", "Мекка и Медина"),
            c(.prayer, "Время молитв", "Мекка и Медина")]),
        p(.verification, .booking, "Ваша индивидуальная умра.", "Заявка находится на проверке.", [.overview, .flights, .hotels, .status], [
            c(.overview, "Состав заявки и стоимость", "Предварительные данные", .live),
            c(.flights, "Авиабилеты", "Выбранные рейсы"),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты выбранного аэропорта"),
            c(.hotels, "Проживание", "Ваши отели"),
            c(.team, "Трансфер и гид", "Выбранные услуги"),
            c(.terms, "Условия возврата", "Отмена заявки доступна в деталях бронирования"),
            c(.status, "Статус проверки", "Последние изменения", .live)]),
        p(.verification, .care, "Уточняем детали вместе.", "Помощь по вашей заявке.", [.care, .status, .notifications], [
            c(.care, "Ваш консультант", "Вопросы по проверке", .standard),
            c(.status, "Статус проверки", "Данные заявки"),
            c(.notifications, "Обращения и уведомления", "Последние сообщения")]),
        p(.verification, .account, "Ваши данные.", "Проверьте контактную информацию.", [.profile, .passports, .overview, .wallet], [
            c(.profile, "Контактные данные", "Профиль и настройки", .standard),
            c(.passports, "Данные паломников", "Участники поездки"),
            c(.wallet, "Документы поездки", "Защищённый кошелёк"),
            c(.overview, "Данные заявки", "Проверка состава")]),
        p(.payment, .home, "Ваша поездка подтверждена.", "Завершите оформление индивидуальной умры.", [.payment, .passports, .terms, .care], [
            c(.status, "Оставшиеся действия", "Чек-лист оформления", .live),
            c(.notifications, "Важные уведомления", "Изменения оформления", .live),
            c(.payment, "Оплата поездки", "Перейти к оформлению", .standard),
            c(.passports, "Данные семьи", "Документы паломников"),
            c(.terms, "Условия бронирования и возврата", "Правила оформления"),
            c(.services, "Что входит в поездку", "Подтверждённый состав"),
            c(.care, "Персональная помощь", "Связь с командой")]),
        p(.payment, .documents, "Подготовьте ваши данные.", "Документы, необходимые для оформления поездки.", [.passports, .terms, .documents], [
            c(.passports, "Паспорта паломников", "Загрузка и проверка", .standard),
            c(.documents, "Документы семьи", "Готовность оформления"),
            c(.terms, "Условия бронирования", "Правила оплаты и возврата")]),
        p(.payment, .booking, "Всё готово к бронированию.", "Ваш подтверждённый пакет услуг.", [.schedule, .flights, .hotels, .overview], [
            c(.overview, "Состав и итоговая стоимость", "Подтверждённый пакет", .live),
            c(.schedule, "Программа путешествия", "Маршрут по дням"),
            c(.flights, "Рейсы", "Выбранные билеты"),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.hotels, "Проживание", "Ваши отели"),
            c(.team, "Трансфер и гид", "Услуги поездки"),
            c(.weather, "Погода в городах", "Мекка и Медина")]),
        p(.payment, .care, "Поможем завершить оформление.", "Персональная помощь с бронированием и оплатой.", [.care, .payment, .passports], [
            c(.care, "Ваш консультант", "Помощь с оформлением", .standard),
            c(.payment, "Вопросы по оплате", "Открыть оформление"),
            c(.passports, "Документы", "Проверка данных"),
            c(.guide, "Гид по умре", "Инструкции и подготовка"),
            c(.prayer, "Время молитв", "Мекка и Медина")]),
        p(.payment, .account, "Ваши паломники.", "Управляйте данными участников поездки.", [.passports, .profile, .overview], [
            c(.passports, "Участники поездки", "Данные семьи", .standard),
            c(.profile, "Контактная информация", "Личный профиль и настройки"),
            c(.overview, "Состав поездки", "Ваше бронирование")]),
        p(.preparation, .home, "Готовим вашу умру.", "Оплата получена. Началась подготовка поездки.", [.status, .documents, .flights, .care], [
            c(.status, "Прогресс оформления", "Визы, билеты и услуги", .live),
            c(.updates, "Последние изменения", "История статусов", .live),
            c(.documents, "Готовые документы", "Проверить публикацию"),
            c(.flights, "Ваши будущие рейсы", "Данные перелётов"),
            c(.preparation, "Подготовка к умре", "Личный чек-лист: что взять с собой", .standard),
            c(.guide, "Совершение умры", "Порядок и инструкции"),
            c(.weather, "Знакомство с городами", "Погода Мекки и Медины"),
            c(.prayer, "Время молитв", "Подготовка к поклонению"),
            c(.services, "Включённые услуги", "Состав поездки"),
            c(.care, "Ваш консультант", "Персональная помощь")]),
        p(.preparation, .flights, "Ваши будущие перелёты.", "Следите за подготовкой авиабилетов.", [.flights, .status, .airport, .baggage], [
            c(.flights, "Рейсы туда и обратно", "Данные выбранных рейсов", .live),
            c(.status, "Статус выписки билетов", "Проверить оформление"),
            c(.baggage, "Багаж", "Данные выбранного тарифа"),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты")]),
        p(.preparation, .booking, "Ваша умра формируется.", "Все услуги и программа путешествия.", [.schedule, .hotels, .team, .overview], [
            c(.schedule, "Программа по дням", "Ваш маршрут", .standard),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.hotels, "Ваши отели", "Даты проживания"),
            c(.team, "Персональные услуги", "Гид и трансфер"),
            c(.overview, "Состав поездки", "Детализация"),
            c(.prayer, "Время молитв", "Мекка и Медина"),
            c(.weather, "Погода", "Подготовка к путешествию")]),
        p(.preparation, .documents, "Подготавливаем документы.", "Следите за готовностью каждого документа.", [.documents, .passports, .payment, .wallet], [
            c(.documents, "Статус документов", "Визы, билеты и ваучеры", .live),
            c(.payment, "Подтверждение оплаты", "Документы и чеки"),
            c(.passports, "Данные семьи", "Паспорта паломников"),
            c(.wallet, "iumrah ID", "Идентификация поездки")]),
        p(.preparation, .care, "Ваше персональное сопровождение.", "Мы сопровождаем подготовку вашей поездки.", [.care, .guide, .status], [
            c(.care, "Ваш консультант", "Обращения и связь", .standard),
            c(.guide, "Подготовка к путешествию", "Гид по умре"),
            c(.status, "Статус оформления", "Последние изменения")]),
        p(.ready, .home, "Ваша умра готова.", "До вашего путешествия осталось совсем немного.", [.flights, .documents, .preparation, .guide], [
            c(.flights, "Ближайший рейс", "Расписание и сведения о билете", .live),
            c(.notifications, "Важные уведомления", "Последние события", .live),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.documents, "Ваши документы", "Визы, билеты и ваучеры"),
            c(.preparation, "Перед отправлением", "Чек-лист подготовки", .standard),
            c(.baggage, "Багаж и регистрация", "Сведения о перелёте"),
            c(.prayer, "Время молитв", "Мекка и Медина"),
            c(.weather, "Погода", "Перед вылетом"),
            c(.guide, "Гид по умре", "Подготовка к поклонению"),
            c(.team, "Встреча в аэропорту", "Водитель и гид"),
            c(.hotels, "Ваш отель", "Информация о проживании"),
            c(.esim, "Мобильная связь", "Управление eSIM"),
            c(.care, "Персональное сопровождение", "Связь с командой")]),
        p(.ready, .flights, "Ваш ближайший рейс.", "Вылет, прибытие и сведения об авиабилете.", [.flights, .airport, .tracking, .baggage], [
            c(.flights, "Рейсы туда и обратно", "Сохранённые рейсы", .live),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.tracking, "Сведения о самолёте", "Доступные данные рейса"),
            c(.baggage, "Багаж и регистрация", "Условия тарифа"),
            c(.documents, "Электронные билеты", "Опубликованные документы")]),
        p(.ready, .booking, "Ваше путешествие по дням.", "Мекка и Медина — индивидуальная программа.", [.schedule, .hotels, .team, .guide], [
            c(.schedule, "Программа путешествия", "Маршрут и даты", .standard),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.hotels, "Ваше проживание", "Отели и заселение"),
            c(.team, "Трансферы и гид", "Персональные услуги"),
            c(.weather, "Погода", "Мекка и Медина"),
            c(.prayer, "Время молитв", "Святые города"),
            c(.overview, "Состав поездки", "Подтверждённые услуги"),
            c(.guide, "Гид по умре", "Подготовка к поклонению")]),
        p(.ready, .documents, "Все документы готовы.", "Ваши документы в одном месте.", [.documents, .wallet, .passports, .payment], [
            c(.documents, "Документы паломников", "Опубликованные визы, билеты и ваучеры", .live),
            c(.wallet, "iumrah ID", "Идентификация и кошелёк", .standard),
            c(.passports, "Документы семьи", "Данные участников"),
            c(.payment, "Чек и условия", "Подтверждение оформления")]),
        p(.ready, .care, "Готовы помочь перед вылетом.", "Персональное сопровождение вашей семьи.", [.care, .team, .guide, .notifications], [
            c(.care, "Ваш консультант", "Помощь перед отправлением", .standard),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.team, "Встречающий водитель и гид", "Контакты команды"),
            c(.guide, "Инструкции", "Подготовка к умре"),
            c(.notifications, "Последние сообщения", "Уведомления")]),
        p(.travel, .home, "Ассаляму алейкум.", "Сосредоточьтесь на поклонении.", [.guide, .hotels, .team, .esim], [
            c(.notifications, "Срочные уведомления", "Изменения в поездке", .live),
            c(.nextEvent, "Следующее событие", "Подтверждённая программа", .live),
            c(.prayer, "Время молитв", "Мекка и Медина"),
            c(.weather, "Погода", "Условия в святых городах"),
            c(.flights, "Ваши перелёты", "Ближайший рейс", .live),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.guide, "Ваше поклонение", "Инструкции по совершению умры", .standard),
            c(.schedule, "Программа на сегодня", "Маршрут по дням"),
            c(.hotels, "Мой отель", "Даты и адрес проживания"),
            c(.team, "Мой трансфер и гид", "Данные команды"),
            c(.esim, "Мобильная связь", "Управление eSIM"),
            c(.documents, "Мои документы", "Опубликованные документы"),
            c(.baggage, "Багаж", "Сведения о тарифе"),
            c(.updates, "Недавние события", "История статусов"),
            c(.care, "Персональное сопровождение", "Помощь в поездке")]),
        p(.travel, .flights, "Ваши перелёты.", "Оперативная информация о доступных рейсах.", [.airport, .flights, .tracking, .baggage], [
            c(.flights, "Ближайший и обратный рейсы", "Расписание и детали", .live),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.tracking, "Положение самолёта", "При наличии данных"),
            c(.baggage, "Багаж", "Сведения о тарифе"),
            c(.documents, "Билеты", "Опубликованные документы")]),
        p(.travel, .booking, "Каждый день вашей умры.", "Управляйте всеми этапами путешествия.", [.schedule, .hotels, .team, .guide], [
            c(.schedule, "Маршрут по дням", "Программа путешествия", .standard),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.nextEvent, "Следующий этап", "Ближайшее событие", .live),
            c(.hotels, "Ваши отели", "Проживание"),
            c(.team, "Трансфер и персональный гид", "Контакты команды"),
            c(.guide, "Зияраты и поклонение", "Гид по умре"),
            c(.prayer, "Время молитв", "Мекка и Медина"),
            c(.weather, "Погода", "По городам"),
            c(.overview, "Услуги и расходы", "Данные бронирования")]),
        p(.travel, .documents, "Ваши документы всегда рядом.", "Документы вашей индивидуальной умры.", [.wallet, .documents, .passports, .payment], [
            c(.wallet, "iumrah ID", "Ваш кошелёк поездки", .standard),
            c(.documents, "Визы, билеты и ваучеры", "Опубликованные документы", .live),
            c(.passports, "Документы семьи", "Паломники"),
            c(.payment, "Договор и подтверждение оплаты", "Документы бронирования")]),
        p(.travel, .care, "Мы рядом с вами.", "Помощь на каждом этапе вашей умры.", [.care, .team, .guide, .notifications], [
            c(.care, "Связаться с поддержкой", "Помощь с отелем, транспортом и документами", .standard),
            c(.airport, "Табло аэропорта", "Вылеты и прилёты"),
            c(.team, "Водитель и гид", "Контакты команды"),
            c(.guide, "Помощь в совершении умры", "Инструкции"),
            c(.notifications, "Ваши обращения", "Уведомления")]),
        p(.completed, .home, "Пусть Аллах примет вашу умру.", "Ваше путешествие завершено.", [.overview, .schedule, .documents, .feedback], [
            c(.overview, "Ваша завершённая умра", "Итоги путешествия", .standard),
            c(.schedule, "Посещённые города", "История маршрута"),
            c(.flights, "История перелётов", "Сохранённые сведения"),
            c(.airport, "Текущее табло аэропорта", "Текущие рейсы, не архив поездки"),
            c(.documents, "Архив документов", "Документы поездки"),
            c(.payment, "Итоговая стоимость", "Данные бронирования"),
            c(.feedback, "Ваши впечатления", "Оставить отзыв"),
            c(.care, "Помощь после поездки", "Связь с командой"),
            c(.discovery, "Запланировать новую умру", "По вашему желанию")]),
        p(.completed, .hotels, "Ваше проживание в святых городах.", "Посещённые отели и будущие путешествия.", [.hotels, .overview, .discovery], [
            c(.hotels, "Посещённые отели", "История проживания", .standard),
            c(.overview, "Детали поездки", "Состав пакета"),
            c(.discovery, "Новая умра", "По вашему желанию")]),
        p(.completed, .booking, "История вашей умры.", "Все ваши путешествия в одном месте.", [.history, .documents, .schedule, .overview], [
            c(.history, "Завершённые поездки", "Архив бронирований", .standard),
            c(.documents, "Архив документов", "Документы поездки"),
            c(.schedule, "История маршрутов", "Программа"),
            c(.overview, "Итоговая стоимость", "Данные бронирования"),
            c(.flights, "История перелётов", "Сохранённые рейсы")]),
        p(.completed, .care, "Мы остаёмся рядом.", "Помощь после завершения поездки.", [.care, .feedback, .documents], [
            c(.feedback, "Оставить отзыв", "Ваши впечатления", .standard),
            c(.care, "Незакрытые обращения", "Послепоездочная помощь"),
            c(.documents, "Помощь с документами", "Архив поездки")]),
        p(.completed, .account, "Ваша история путешествий.", "Личные данные и история паломничеств.", [.profile, .history, .wallet], [
            c(.history, "Ваши путешествия", "Архив поездок", .standard),
            c(.profile, "Данные семьи", "Настройки и контакты"),
            c(.wallet, "iumrah ID", "Идентификация поездки")]),
    ]
}
