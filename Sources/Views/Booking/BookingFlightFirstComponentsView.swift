import SwiftUI

private enum BookingIncludedServiceDetail: String, Identifiable {
    case transfer
    case guide
    case ziyarats
    case esim
    case care
    case meals

    var id: String { rawValue }
}

struct BookingFlightFirstComponentsView: View {
    @EnvironmentObject private var settings: AppSettingsStore

    let session: StoredBookingSession
    let onChangeMakkahHotel: () -> Void
    let onChangeMadinahHotel: () -> Void

    @State private var serviceDetail: BookingIncludedServiceDetail?

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.section) {
            IumrahFoundationSectionTitle(title: flightsTitle)
            if let outbound = session.outboundFlight {
                BookingFlightFirstLegCard(
                    flight: outbound,
                    direction: outboundTitle,
                    language: settings.language
                )
            }

            else if let trace = session.booking.generatorTrace?.outbound {
                traceFlightCard(trace, direction: outboundTitle)
            } else if !session.booking.flight.isEmpty {
                Text(session.booking.flight).font(.headline).iumrahCard()
            } else {
                IumrahDiscoveryStatus(kind: .empty, title: localized("Детали рейса уточняются", "Flight details pending", "Reys tafsilotlari aniqlanmoqda", "Рейс тафсилотлари аниқланмоқда"), symbol: "airplane")
            }

            if let inbound = session.inboundFlight {
                BookingFlightFirstLegCard(
                    flight: inbound,
                    direction: returnTitle,
                    language: settings.language
                )
            }

            else if let trace = session.booking.generatorTrace?.inbound {
                traceFlightCard(trace, direction: returnTitle)
            } else if !session.booking.route.returnOrigin.isEmpty {
                IumrahDiscoveryStatus(kind: .empty, title: localized("Обратный рейс · детали уточняются", "Return flight details pending", "Qaytish reysi aniqlanmoqda", "Қайтиш рейси аниқланмоқда"), symbol: "airplane")
            }

            if session.hotelSelection != nil || session.madinahHotelSelection != nil || !session.booking.hotelNames.makkah.isEmpty || !session.booking.hotelNames.madinah.isEmpty {
                IumrahFoundationSectionTitle(title: hotelsTitle)

                if let makkah = session.hotelSelection {
                    BookingFlightFirstHotelCard(
                        hotel: makkah,
                        nights: session.booking.stay.makkahNights,
                        checkin: session.booking.stay.makkahCheckIn, checkout: session.booking.stay.makkahCheckOut,
                        language: settings.language,
                        onOpen: onChangeMakkahHotel
                    )
                }

                if session.hotelSelection == nil, !session.booking.hotelNames.makkah.isEmpty {
                    hotelSnapshotCard(name: session.booking.hotelNames.makkah, snapshot: session.booking.generatorTrace?.makkahHotel, city: "Makkah", checkin: session.booking.stay.makkahCheckIn, checkout: session.booking.stay.makkahCheckOut)
                }
                if let madinah = session.madinahHotelSelection {
                    BookingFlightFirstHotelCard(
                        hotel: madinah,
                        nights: session.booking.stay.madinahNights ?? 0,
                        checkin: session.booking.stay.madinahCheckIn, checkout: session.booking.stay.madinahCheckOut,
                        language: settings.language,
                        onOpen: onChangeMadinahHotel
                    )
                } else if !session.booking.hotelNames.madinah.isEmpty {
                    hotelSnapshotCard(name: session.booking.hotelNames.madinah, snapshot: session.booking.generatorTrace?.madinahHotel, city: "Madinah", checkin: session.booking.stay.madinahCheckIn, checkout: session.booking.stay.madinahCheckOut)
                }
            }

            if let rooms = session.booking.generatorTrace?.nuiteeRooms, !rooms.isEmpty {
                IumrahFoundationSectionTitle(title: localized("Размещение по номерам", "Room allocation", "Xonalar bo‘yicha", "Хоналар бўйича"))
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                    ForEach(Array(rooms.enumerated()), id: \.offset) { index, room in
                        if index > 0 { Divider() }
                        IumrahTravelRow(title: L10n.city(room.city, settings.language),
                            subtitle: localized("Взрослых: \(room.adults) · Детей: \(room.children.count)", "Adults: \(room.adults) · Children: \(room.children.count)", "Kattalar: \(room.adults) · Bolalar: \(room.children.count)", "Катталар: \(room.adults) · Болалар: \(room.children.count)"),
                            symbol: "bed.double", navigates: false)
                        IumrahTravelFact(title: localized("Заезд — выезд", "Check-in — check-out", "Kirish — chiqish", "Кириш — чиқиш"),
                            value: "\(L10n.date(room.checkin, settings.language)) — \(L10n.date(room.checkout, settings.language))")
                    }
                }
                .iumrahLiveInformationCard()
            }
            IumrahFoundationSectionTitle(title: includedTitle)
            includedServicesCard
        }
        .sheet(item: $serviceDetail) { detail in
            if detail == .ziyarats {
                ZiyaratIncludedCatalogSheet()
                    .environmentObject(settings)
            } else {
                BookingIncludedServiceDetailSheet(
                    detail: detail,
                    session: session,
                    language: settings.language
                )
            }
        }
    }

    private func traceFlightCard(_ flight: BookingGeneratorFlightSnapshot, direction: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(direction, systemImage: "airplane").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text("\(flight.origin) → \(flight.destination)").font(.title2.bold())
            Text("\(flight.airline) · \(flight.flightNumbers)").font(.subheadline.weight(.medium))
            IumrahTravelFact(title: localized("Вылет", "Departure", "Jo‘nash", "Жўнаш"), value: traceDate(flight.departureAt, airport: flight.origin))
            IumrahTravelFact(title: localized("Прилёт", "Arrival", "Yetib kelish", "Етиб келиш"), value: traceDate(flight.arrivalAt, airport: flight.destination))
            if let stops = flight.stops, stops >= 0 { Text(stops == 0 ? localized("Прямой рейс", "Direct flight", "To‘g‘ridan-to‘g‘ri", "Тўғридан-тўғри") : "\(stops) · " + localized("Пересадки", "Stops", "Ulanishlar", "Уланишлар")).font(.caption) }
            if let segments = flight.segments {
                ForEach(Array(segments.enumerated()), id: \.offset) { item in
                    Divider()
                    Text("\(item.element.origin) → \(item.element.destination) · \(item.element.flightNumber)").font(.caption.weight(.medium))
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).iumrahCard()
    }

    private func traceDate(_ original: String, airport: String) -> String {
        guard !original.isEmpty else { return "—" }
        // Keep a supplier's raw timestamp when timezone/format is not known.
        guard FlightReferenceCatalog.timeZone(for: airport) != nil else { return original }
        let local = IumrahFlightClock.local(original, airport: airport)
        let date = IumrahFlightClock.day(local, locale: Locale(identifier: settings.language.localeIdentifier))
        let time = IumrahFlightClock.time(local)
        guard !date.isEmpty, time != "—" else { return original }
        // A source offset that could not be converted must remain visible.
        if local == original && (original.hasSuffix("Z") || original.dropFirst(19).contains("+") || original.dropFirst(19).contains("-")) { return original }
        return date + " · " + time + " · " + airport.uppercased()
    }

    private func hotelSnapshotCard(name: String, snapshot: BookingGeneratorHotelSnapshot?, city: String, checkin: String?, checkout: String?) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            IumrahTravelRow(title: name, subtitle: L10n.city(city, settings.language), symbol: "building.2", navigates: false)
            IumrahTravelFact(title: localized("Номер", "Room", "Xona", "Хона"), value: snapshot?.roomName ?? "—")
            if let checkin, !checkin.isEmpty { IumrahTravelFact(title: localized("Заезд", "Check-in", "Kirish", "Кириш"), value: L10n.date(checkin, settings.language)) }
            if let checkout, !checkout.isEmpty { IumrahTravelFact(title: localized("Выезд", "Check-out", "Chiqish", "Чиқиш"), value: L10n.date(checkout, settings.language)) }
        }
        .iumrahLiveInformationCard()
    }

    private var includedServicesCard: some View {
        VStack(spacing: 0) {
            NavigationLink {
                IumrahGuideTransferView(bookingID: session.id)
            } label: {
                IumrahTravelRow(title: localized("Гид и трансфер", "Guide and transfer", "Gid va transfer", "Гид ва трансфер"),
                    subtitle: [guideSubtitle, session.transferVehicle?.modelName].compactMap { $0 }.joined(separator: " · "),
                    symbol: "car.fill")
                    .padding(IumrahFoundation.Space.md)
            }
            .buttonStyle(.plain)

            if session.ziyaratMakkahEnabled || session.ziyaratMadinahEnabled {
                Divider().padding(.leading, 58)
                includedRow(
                    detail: .ziyarats,
                    icon: "map.fill",
                    title: localized("Зияраты", "Ziyarats", "Ziyoratlar", "Зиёратлар"),
                    subtitle: ziyaratSubtitle
                )
            }

            if session.esimEnabled {
                Divider().padding(.leading, 58)
                includedRow(
                    detail: .esim,
                    icon: "simcard.fill",
                    title: "iumrah eSIM",
                    subtitle: localized("Связь в Саудовской Аравии внутри поездки", "Connectivity in Saudi Arabia inside your trip", "Saudiya Arabistonida safar ichidagi aloqa", "Саудия Арабистонида сафар ичидаги алоқа")
                )
            }

            Divider().padding(.leading, 58)
            includedRow(
                detail: .care,
                icon: "heart.fill",
                title: localized("iumrah Поддержка", "iumrah Support", "iumrah Yordam", "iumrah Ёрдам"),
                subtitle: localized("Поддержка по поездке и бронированию", "Trip and booking support", "Safar va bron bo‘yicha yordam", "Сафар ва брон бўйича ёрдам")
            )

            if session.booking.customization?.meals == true {
                Divider().padding(.leading, 58)
                includedRow(
                    detail: .meals,
                    icon: "fork.knife",
                    title: localized("Питание", "Meals", "Ovqatlanish", "Овқатланиш"),
                    subtitle: localized("Включено по выбранной категории пакета", "Included according to your package category", "Tanlangan paket toifasi bo‘yicha kiritilgan", "Танланган пакет тоифаси бўйича киритилган")
                )
            }
        }
        .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: IumrahFoundation.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: IumrahFoundation.Radius.card, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.055), lineWidth: 0.7)
        }
    }

    private var guideTransferFeatureCard: some View {
        HStack(spacing: 14) {
            ZStack {
                IumrahIconBadge(systemName: "person.2.fill", role: .profile, size: 54, symbolSize: 21, cornerRadius: 18)
                Image(systemName: "car.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 23, height: 23)
                    .background(Color(uiColor: .systemBlue), in: Circle())
                    .offset(x: 21, y: 20)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(localized("Ваш гид и трансфер в Саудовской Аравии", "Your guide & transfer in Saudi Arabia", "Saudiya Arabistonidagi gid va transferingiz", "Саудия Арабистонидаги гид ва трансферингиз"))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(localized(
                    "Команда встречи, выбранный автомобиль и полный маршрут сопровождения",
                    "Meeting team, selected vehicle and your full support route",
                    "Kutib olish jamoasi, tanlangan avtomobil va to‘liq hamrohlik yo‘nalishi",
                    "Кутиб олиш жамоаси, танланган автомобиль ва тўлиқ ҳамроҳлик йўналиши"
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.7)
        }
        .padding(10)
    }

    private func includedRow(
        detail: BookingIncludedServiceDetail,
        icon: String,
        title: String,
        subtitle: String
    ) -> some View {
        Button {
            IumrahHaptics.selection()
            serviceDetail = detail
        } label: {
            IumrahTravelRow(title: title, subtitle: subtitle, symbol: icon)
                .padding(IumrahFoundation.Space.md)
        }
        .buttonStyle(.plain)
    }

    private func role(for icon: String) -> IumrahIconRole {
        if icon.contains("car") { return .transfer }
        if icon.contains("simcard") { return .connectivity }
        if icon.contains("heart") { return .care }
        if icon.contains("map") { return .location }
        if icon.contains("person") { return .profile }
        return .umrah
    }

    private var flightsTitle: String { localized("Авиабилеты", "Flights", "Aviachiptalar", "Авиачипталар") }
    private var hotelsTitle: String { localized("Отели", "Hotels", "Mehmonxonalar", "Меҳмонхоналар") }
    private var includedTitle: String { localized("Что включено", "What's included", "Nimalar kiradi", "Нималар киради") }
    private var outboundTitle: String { localized("Туда", "Outbound", "Borish", "Бориш") }
    private var returnTitle: String { localized("Обратно", "Return", "Qaytish", "Қайтиш") }

    private var guideSubtitle: String {
        if let guide = session.guide?.displayName, !guide.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return localized("Гид: \(guide)", "Guide: \(guide)", "Gid: \(guide)", "Гид: \(guide)")
        }
        return localized("Сопровождение и координация поездки", "Journey guidance and coordination", "Safarni kuzatish va muvofiqlashtirish", "Сафарни кузатиш ва мувофиқлаштириш")
    }

    private var ziyaratSubtitle: String {
        var cities: [String] = []
        if session.ziyaratMakkahEnabled { cities.append(L10n.city("Makkah", settings.language)) }
        if session.ziyaratMadinahEnabled { cities.append(L10n.city("Madinah", settings.language)) }
        return cities.joined(separator: " · ")
    }

    private func localized(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        switch settings.language {
        case .russian: return ru
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian, .malay, .english: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return cy
        }
    }
}

private struct BookingIncludedServiceDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    let detail: BookingIncludedServiceDetail
    let session: StoredBookingSession
    let language: AppSettingsStore.Language

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    hero
                    VStack(spacing: 12) {
                        ForEach(Array(detailRows.enumerated()), id: \.offset) { _, row in
                            detailRow(icon: row.icon, title: row.title, body: row.body)
                        }
                    }
                }
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 34)
            }
            .background(Color.iumrahPageBackground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(closeText)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var hero: some View {
        HStack(alignment: .top, spacing: 14) {
            IumrahIconBadge(
                systemName: symbol,
                role: role,
                size: 54,
                symbolSize: 22,
                cornerRadius: 18
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 27, weight: .bold, design: .default))
                    .tracking(-0.5)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.055), lineWidth: 0.7)
        }
    }

    private func detailRow(icon: String, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(role.color)
                .frame(width: 38, height: 38)
                .background(role.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(body)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var title: String {
        switch detail {
        case .transfer: return localized("Трансфер по маршруту", "Route transfer", "Yo‘nalish transferi", "Йўналиш трансфери")
        case .guide: return localized("Ваш гид", "Your guide", "Sizning gidingiz", "Сизнинг гидингиз")
        case .ziyarats: return localized("Зияраты", "Ziyarats", "Ziyoratlar", "Зиёратлар")
        case .esim: return "iumrah eSIM"
        case .care: return "iumrah Care"
        case .meals: return localized("Питание", "Meals", "Ovqatlanish", "Овқатланиш")
        }
    }

    private var subtitle: String {
        switch detail {
        case .transfer:
            return localized("Переезды привязаны к реальному маршруту поездки.", "Transfers follow your actual journey route.", "Transferlar haqiqiy safar yo‘nalishiga bog‘langan.", "Трансферлар ҳақиқий сафар йўналишига боғланган.")
        case .guide:
            let name = session.guide?.displayName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return name.isEmpty
                ? localized("Сопровождение и координация Умры.", "Guidance and Umrah coordination.", "Umra bo‘yicha hamrohlik va muvofiqlashtirish.", "Умра бўйича ҳамроҳлик ва мувофиқлаштириш.")
                : localized("Ваш гид: \(name)", "Your guide: \(name)", "Gidingiz: \(name)", "Гидингиз: \(name)")
        case .ziyarats:
            return localized("Программа зияратов по включённым городам.", "Ziyarat program for the included cities.", "Kiritilgan shaharlardagi ziyorat dasturi.", "Киритилган шаҳарлардаги зиёрат дастури.")
        case .esim:
            return localized("Связь во время поездки в Саудовской Аравии.", "Connectivity during your Saudi Arabia journey.", "Saudiya Arabistonidagi safar davomida aloqa.", "Саудия Арабистонидаги сафар давомида алоқа.")
        case .care:
            return localized("Поддержка по брони, перелётам, отелям и маршруту.", "Support for booking, flights, hotels and itinerary.", "Bron, parvoz, mehmonxona va yo‘nalish bo‘yicha yordam.", "Брон, парвоз, меҳмонхона ва йўналиш бўйича ёрдам.")
        case .meals:
            return localized("Питание по выбранной категории пакета.", "Meals according to the selected package category.", "Tanlangan paket toifasi bo‘yicha ovqatlanish.", "Танланган пакет тоифаси бўйича овқатланиш.")
        }
    }

    private var detailRows: [(icon: String, title: String, body: String)] {
        switch detail {
        case .transfer:
            return [
                ("airplane.arrival", localized("Встреча после прилёта", "Arrival pickup", "Kelishdan keyin kutib olish", "Келишдан кейин кутиб олиш"), localized("Трансфер координируется по фактическому рейсу и маршруту бронирования.", "The transfer is coordinated around the actual flight and booking itinerary.", "Transfer haqiqiy reys va bron yo‘nalishi bo‘yicha muvofiqlashtiriladi.", "Трансфер ҳақиқий рейс ва брон йўналиши бўйича мувофиқлаштирилади.")),
                ("building.2", localized("Отели и ключевые точки", "Hotels and key points", "Mehmonxonalar va asosiy nuqtalar", "Меҳмонхоналар ва асосий нуқталар"), localized("Переезды между аэропортом, отелями и основными точками поездки входят в программу.", "Transfers between the airport, hotels and key journey points are part of the program.", "Aeroport, mehmonxonalar va asosiy safar nuqtalari orasidagi transferlar dasturga kiradi.", "Аэропорт, меҳмонхоналар ва асосий сафар нуқталари орасидаги трансферлар дастурга киради."))
            ]
        case .guide:
            return [
                ("person.2.fill", localized("Сопровождение", "Guidance", "Hamrohlik", "Ҳамроҳлик"), localized("Гид помогает ориентироваться по этапам поездки и Умры.", "Your guide helps you navigate the journey and Umrah stages.", "Gid safar va Umra bosqichlarida yo‘l-yo‘riq beradi.", "Гид сафар ва Умра босқичларида йўл-йўриқ беради.")),
                ("message.fill", localized("Связь", "Contact", "Aloqa", "Алоқа"), localized("Контакт и актуальные инструкции доступны внутри бронирования.", "Contact and current instructions are available inside the booking.", "Aloqa va joriy ko‘rsatmalar bron ichida mavjud.", "Алоқа ва жорий кўрсатмалар брон ичида мавжуд."))
            ]
        case .ziyarats:
            var rows: [(String,String,String)] = []
            if session.ziyaratMakkahEnabled {
                rows.append(("mappin.and.ellipse", L10n.city("Makkah", language), localized("Зияраты в Мекке включены в Вашу программу.", "Makkah ziyarats are included in your program.", "Makkadagi ziyoratlar dasturingizga kiritilgan.", "Маккадаги зиёратлар дастурингизга киритилган.")))
            }
            if session.ziyaratMadinahEnabled {
                rows.append(("mappin.and.ellipse", L10n.city("Madinah", language), localized("Зияраты в Медине включены в Вашу программу.", "Madinah ziyarats are included in your program.", "Madinadagi ziyoratlar dasturingizga kiritilgan.", "Мадинадаги зиёратлар дастурингизга киритилган.")))
            }
            return rows
        case .esim:
            return [
                ("simcard.fill", localized("Связь в поездке", "Trip connectivity", "Safardagi aloqa", "Сафардаги алоқа"), localized("eSIM предназначена для использования во время поездки в Саудовской Аравии.", "The eSIM is intended for use during your Saudi Arabia journey.", "eSIM Saudiya Arabistonidagi safar davomida foydalanish uchun mo‘ljallangan.", "eSIM Саудия Арабистонидаги сафар давомида фойдаланиш учун мўлжалланган.")),
                ("iphone", localized("Активация", "Activation", "Faollashtirish", "Фаоллаштириш"), localized("Инструкции активации появятся в документах поездки, когда они будут готовы.", "Activation instructions will appear in trip documents when ready.", "Faollashtirish ko‘rsatmalari tayyor bo‘lganda safar hujjatlarida paydo bo‘ladi.", "Фаоллаштириш кўрсатмалари тайёр бўлганда сафар ҳужжатларида пайдо бўлади."))
            ]
        case .care:
            return [
                ("heart.fill", localized("Помощь по брони", "Booking help", "Bron bo‘yicha yordam", "Брон бўйича ёрдам"), localized("iumrah Care видит контекст поездки и помогает без повторного объяснения всей брони.", "iumrah Care sees your trip context so you do not need to explain the whole booking again.", "iumrah Care safar kontekstini ko‘radi, shuning uchun bronni qayta tushuntirish shart emas.", "iumrah Care сафар контекстини кўради, шунинг учун бронни қайта тушунтириш шарт эмас.")),
                ("airplane", localized("Рейсы, отели и маршрут", "Flights, hotels and itinerary", "Parvoz, mehmonxona va yo‘nalish", "Парвоз, меҳмонхона ва йўналиш"), localized("Поддержка связана с компонентами именно этой поездки.", "Support is tied to the components of this exact journey.", "Yordam aynan shu safar komponentlariga bog‘langan.", "Ёрдам айнан шу сафар компонентларига боғланган."))
            ]
        case .meals:
            return [
                ("fork.knife", localized("По программе пакета", "According to package", "Paket dasturi bo‘yicha", "Пакет дастури бўйича"), localized("Конкретные приёмы пищи и формат зависят от выбранной категории и подтверждённых отелей.", "Specific meals and format depend on the selected package tier and confirmed hotels.", "Aniq ovqatlar va format tanlangan paket toifasi hamda tasdiqlangan mehmonxonalarga bog‘liq.", "Аниқ овқатлар ва формат танланган пакет тоифаси ҳамда тасдиқланган меҳмонхоналарга боғлиқ."))
            ]
        }
    }

    private var symbol: String {
        switch detail {
        case .transfer: return "car.fill"
        case .guide: return "person.badge.shield.checkmark.fill"
        case .ziyarats: return "map.fill"
        case .esim: return "simcard.fill"
        case .care: return "heart.fill"
        case .meals: return "fork.knife"
        }
    }

    private var role: IumrahIconRole {
        switch detail {
        case .transfer: return .transfer
        case .guide: return .profile
        case .ziyarats: return .location
        case .esim: return .connectivity
        case .care: return .care
        case .meals: return .umrah
        }
    }

    private var closeText: String {
        localized("Закрыть", "Close", "Yopish", "Ёпиш")
    }

    private func localized(_ ru: String, _ en: String, _ uz: String, _ cyrl: String) -> String {
        switch language {
        case .russian: return ru
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian, .malay, .english: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return cyrl
        }
    }
}

private struct BookingFlightFirstLegCard: View {
    let flight: FlightOffer
    let direction: String
    let language: AppSettingsStore.Language
    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            HStack(alignment: .top, spacing: IumrahFoundation.Space.sm) {
                AirlineLogoView(airlineCode: flight.airlineCode, size: 44)
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                    Text(direction).font(IumrahType.caption).foregroundStyle(.secondary)
                    Text("\(flight.origin) → \(flight.destination)").font(IumrahType.sectionTitle)
                    Text("\(flight.airline) · \(flight.flightNumber)").font(IumrahType.secondary).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            Divider()
            IumrahTravelFact(title: localized("Вылет", "Departure", "Jo‘nash", "Жўнаш"), value: airportText(flight.origin))
            Text(fullDateTime(flight.departureAt, airport: flight.origin)).font(.headline.monospacedDigit())
            IumrahTravelFact(title: localized("Прилёт", "Arrival", "Yetib kelish", "Етиб келиш"), value: airportText(flight.destination))
            Text(fullDateTime(flight.arrivalAt, airport: flight.destination)).font(.headline.monospacedDigit())
            Divider()
            IumrahTravelFact(title: localized("Пересадки", "Stops", "Ulanishlar", "Уланишлар"), value: flight.stops < 0 ? "—" : directText)
            IumrahTravelFact(title: localized("В пути", "Duration", "Yo‘lda", "Йўлда"), value: flight.durationMinutes > 0 ? durationText(flight.durationMinutes) : "—")
            IumrahTravelFact(title: localized("Класс", "Cabin", "Klass", "Класс"), value: nonBlank(flight.cabinClass)?.capitalized ?? "—")
            IumrahTravelFact(title: localized("Багаж", "Baggage", "Bagaj", "Багаж"), value: baggageText)
            NavigationLink {
                FlightDetailsView(offer: flight)
            } label: {
                Label(localized("Детали рейса", "Flight details", "Reys tafsilotlari", "Рейс тафсилотлари"), systemImage: "airplane")
            }
            .buttonStyle(IumrahSecondaryButtonStyle())
        }
        .iumrahLiveInformationCard()
    }

    private func nonBlank(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func fact(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value).font(.caption.weight(.semibold)).multilineTextAlignment(.trailing)
        }
    }

    private var directText: String {
        switch language {
        case .russian: return flight.stops == 0 ? "прямой" : "\(flight.stops) пересад."
        case .turkish: return flight.stops == 0 ? "direkt" : "\(flight.stops) aktarma"
        case .arabic: return flight.stops == 0 ? "مباشر" : "\(flight.stops) توقفات"
        case .indonesian, .malay, .english: return flight.stops == 0 ? "direct" : "\(flight.stops) stops"
        case .uzbek: return flight.stops == 0 ? "to‘g‘ridan-to‘g‘ri" : "\(flight.stops) ulanish"
        case .uzbekCyrillic: return flight.stops == 0 ? "тўғридан-тўғри" : "\(flight.stops) уланиш"
        }
    }

    private var baggageText: String {
        guard let baggage = flight.baggage else { return "—" }
        var parts: [String] = []
        if let carry = baggage.carryOn { parts.append(localized("Ручная кладь", "Carry-on", "Qo‘l yuki", "Қўл юки") + ": \(carry) kg") }
        if let checked = baggage.checked { parts.append(localized("Багаж", "Checked", "Bagaj", "Багаж") + ": \(checked) kg") }
        return parts.isEmpty ? "—" : parts.joined(separator: " + ")
    }

    private func airportText(_ code: String) -> String {
        if let airport = FlightReferenceCatalog.airport(code) {
            return "\(airport.city) · \(airport.name) · \(code.uppercased())"
        }
        return code.uppercased()
    }

    private func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.setLocalizedDateFormatFromTemplate("dMMM")
        return formatter.string(from: date)
    }

    private func clock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private func fullDateTime(_ date: Date, airport: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language.localeIdentifier)
        let zone = FlightReferenceCatalog.timeZone(for: airport) ?? TimeZone(secondsFromGMT: 0)!
        formatter.timeZone = zone
        formatter.setLocalizedDateFormatFromTemplate("d MMM yyyy HH:mm")
        return formatter.string(from: date) + " · " + (zone.abbreviation(for: date) ?? zone.identifier)
    }

    private func durationText(_ minutes: Int) -> String {
        let h = max(0, minutes) / 60
        let m = max(0, minutes) % 60
        if m == 0 { return "\(h)h" }
        return "\(h)h \(m)m"
    }

    private func localized(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        switch language {
        case .russian: return ru
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian, .malay, .english: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return cy
        }
    }
}

private struct BookingFlightFirstHotelCard: View {
    let hotel: BookingHotelSelectionSnapshot
    let nights: Int
    let checkin: String?
    let checkout: String?
    let language: AppSettingsStore.Language
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            if let imageURL = nonBlank(hotel.coverImageURL) {
                HotelCachedImage(rawURL: imageURL)
                    .frame(height: IumrahDiscoveryLayout.imageHeight)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: IumrahFoundation.Radius.card, style: .continuous))
                    .accessibilityHidden(true)
            }
            Text(hotel.hotelName).font(IumrahType.sectionTitle).fixedSize(horizontal: false, vertical: true)
            Text(L10n.city(hotel.city, language)).font(IumrahType.secondary).foregroundStyle(.secondary)
            IumrahTravelFact(title: copy("Номер", "Room", "Xona", "Хона"), value: nonBlank(hotel.roomName) ?? hotel.roomCategory.map { L10n.text($0.titleKey, language) } ?? "—")
            if let beds = nonBlank(hotel.roomBeds) { IumrahTravelFact(title: copy("Кровати", "Beds", "Yotoqlar", "Ётоқлар"), value: beds) }
            if let size = hotel.roomSizeM2, size.isFinite, size > 0 { IumrahTravelFact(title: copy("Площадь", "Room size", "Maydon", "Майдон"), value: size.formatted() + " m²") }
            if let count = hotel.roomMaxGuests, count > 0 { IumrahTravelFact(title: copy("Вместимость", "Capacity", "Sig‘im", "Сиғим"), value: String(count)) }
            Divider()
            if let checkin, !checkin.isEmpty { IumrahTravelFact(title: copy("Заезд", "Check-in", "Kirish", "Кириш"), value: L10n.date(checkin, language)) }
            if let checkout, !checkout.isEmpty { IumrahTravelFact(title: copy("Выезд", "Check-out", "Chiqish", "Чиқиш"), value: L10n.date(checkout, language)) }
            if nights > 0 { Label(nightsText, systemImage: "moon.stars").font(IumrahType.secondary).foregroundStyle(.secondary) }
            Button {
                IumrahHaptics.selection()
                onOpen()
            } label: {
                Text(chooseRoomText)
            }
            .buttonStyle(IumrahSecondaryButtonStyle())
        }
        .iumrahLiveInformationCard()
    }

    private func copy(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        IumrahFlightCopy.text(language, ru, en, uz, cy)
    }

    private var nightsText: String {
        switch language {
        case .russian: return "\(nights) ноч."
        case .turkish: return TurkishLocalization.phrase("\(nights) nights")
        case .arabic: return ArabicLocalization.phrase("\(nights) nights")
        case .indonesian, .malay, .english: return "\(nights) nights"
        case .uzbek: return "\(nights) tun"
        case .uzbekCyrillic: return "\(nights) тун"
        }
    }

    private var chooseRoomText: String {
        switch language {
        case .russian: return "Открыть отель"
        case .turkish: return TurkishLocalization.phrase("Open hotel")
        case .arabic: return ArabicLocalization.phrase("Open hotel")
        case .indonesian, .malay, .english: return "Open hotel"
        case .uzbek: return "Mehmonxonani ochish"
        case .uzbekCyrillic: return "Меҳмонхонани очиш"
        }
    }

    private func nonBlank(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private extension StoredBookingSession {
    var ziyaratMakkahEnabled: Bool {
        ziyaratMakkahOverride ?? booking.customization?.ziyaratMakkah ?? false
    }

    var ziyaratMadinahEnabled: Bool {
        ziyaratMadinahOverride ?? booking.customization?.ziyaratMadinah ?? false
    }

    var esimEnabled: Bool {
        esimOverride ?? booking.customization?.esim ?? false
    }
}
