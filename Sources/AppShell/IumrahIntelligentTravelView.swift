import SwiftUI

struct IumrahTravelTodayPanel: View {
    let context: IumrahTravelContext
    let selection: IumrahTravelSelection?
    let next: BookingItineraryItem?
    let conflict: Bool
    let offline: Bool
    let choose: (IumrahTripMoment?, IumrahTravelCity?) -> Void
    let open: (IumrahPageAction) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 9) {
                IumrahTravelRow(title: context.stage?.travelLabel ?? "Уточните текущий этап", subtitle: context.evidence,
                    symbol: context.stage?.travelSymbol ?? "location.circle", navigates: false)
                if context.requiresConfirmation { Text("Подтвердите, где вы сейчас. Плановое время не означает, что событие уже произошло.").font(.footnote).foregroundStyle(.secondary) }
                Menu {
                    Button("Определять автоматически") { choose(nil, nil) }
                    ForEach(IumrahTripMoment.allCases, id: \.rawValue) { stage in
                        Button(stage.travelLabel) { choose(stage, nil) }
                    }
                } label: { Text("Уточнить этап").frame(maxWidth: .infinity) }.buttonStyle(IumrahSecondaryButtonStyle())
                Menu {
                    Button("Определять автоматически") { choose(selection?.stage, nil) }
                    ForEach(IumrahTravelCity.allCases, id: \.rawValue) { city in Button(city.title) { choose(context.stage ?? selection?.stage, city) } }
                } label: { Text(context.city.map { "Город: " + $0.title } ?? "Выбрать город").frame(maxWidth: .infinity) }.buttonStyle(IumrahSecondaryButtonStyle())
                Text("Личные уточнения не изменяют бронирование и действуют до 12 часов. Оперативные сведения рейса и активные серверные события имеют приоритет.").font(.caption2).foregroundStyle(.secondary)
            }.iumrahLiveInformationCard()
            if let next {
                VStack(alignment: .leading, spacing: 7) {
                    Text(next.executionState == "in_progress" && !offline ? "Текущее событие" : "Следующее по программе").font(.caption).foregroundStyle(.secondary)
                    if let time = next.timeLocal, IumrahTravelContextPolicy.date(next.dateLocal, time) != nil {
                        Text(String(time.prefix(5))).font(.system(.largeTitle, design: .default, weight: .bold)).monospacedDigit()
                    }
                    Text(next.title).font(.system(.title2, design: .default, weight: .bold))
                    Text([next.dateLocal, next.location].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    if conflict { Text("Время требует уточнения после изменения рейса.").font(.footnote.weight(.semibold)).foregroundStyle(.orange) }
                    if offline { Text("По сохранённой программе. Актуальность не подтверждена.").font(.caption).foregroundStyle(.secondary) }
                    Button("Открыть программу") { open(.schedule) }.buttonStyle(IumrahPrimaryButtonStyle())
                }.iumrahLiveInformationCard()
            } else {
                Text("Следующее событие с подтверждённым временем пока недоступно. Откройте программу путешествия.").font(.footnote).iumrahLiveInformationCard()
            }
        }
    }
}

struct IumrahSmartItineraryView: View {
    let session: StoredBookingSession
    let items: [BookingItineraryItem]
    let conflicts: Set<String>
    let flights: [IumrahJourneyFlight]
    let flightResults: [String: IumrahFlightDetailResult]
    let observedAt: Date?
    let offline: Bool
    let open: (IumrahPageAction) -> Void
    @EnvironmentObject private var bookings: BookingStore
    @State private var selectedDay: String? = nil
    @State private var showEditor = false
    @State private var editing: IumrahTravelPersonalEvent? = nil
    @State private var title = ""
    @State private var time = ""
    @State private var error: String? = nil
    private var personal: [IumrahTravelPersonalEvent] { bookings.travelPersonalEvents[session.id] ?? [] }
    private var days: [String] {
        let stay = session.booking.stay
        let base = IumrahTravelContextPolicy.days(start: session.booking.input.startDate, end: session.booking.input.endDate, events: items.map(\.travelEvent))
        let hotelDays = [stay.makkahCheckIn, stay.makkahCheckOut, stay.madinahCheckIn, stay.madinahCheckOut].compactMap { $0 }.filter { IumrahTravelContextPolicy.date($0, "00:00") != nil }
        let flightDays = flights.flatMap { [$0.departureDate, $0.arrivalDate].compactMap { $0 }.map(IumrahTravelContextPolicy.day) }
        return Array(Set(base + hotelDays + flightDays).sorted().prefix(120))
    }
    private var day: String? { selectedDay.flatMap { days.contains($0) ? $0 : nil } ?? (days.contains(IumrahTravelContextPolicy.day(.now)) ? IumrahTravelContextPolicy.day(.now) : days.first) }
    private var selected: [BookingItineraryItem] {
        let order = IumrahTravelContextPolicy.ordered(items.filter { $0.dateLocal == day }.map(\.travelEvent))
        let indexed = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return order.compactMap { indexed[$0.id] }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Программа путешествия").font(IumrahType.sectionTitle)
            if let observedAt {
                Text((offline ? "Сохранённая программа · " : "Получено · ") + observedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            }
            Text("Время событий программы — местное время Саудовской Аравии. Время рейсов смотрите в авиационной карточке.").font(.caption).foregroundStyle(.secondary)
            if !days.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(days, id: \.self) { value in
                            Button { selectedDay = value } label: {
                                VStack(spacing: 4) {
                                    Text("День \((days.firstIndex(of: value) ?? 0) + 1)").font(.caption)
                                    Text(String(value.suffix(5))).font(.system(.headline, design: .default)).monospacedDigit()
                                }.padding(IumrahFoundation.Space.sm)
                                    .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
                                    .foregroundStyle(day == value ? Color.iumrahPrimaryButtonText : Color.primary)
                                    .background(day == value ? Color.iumrahPrimaryButtonBackground : Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: IumrahFoundation.Radius.control, style: .continuous))
                            }.buttonStyle(.plain).accessibilityAddTraits(day == value ? .isSelected : [])
                        }
                    }
                }
                if let day {
                    Text(day).font(.headline)
                    let dayFlights = flights.filter { flight in [flight.departureDate, flight.arrivalDate].compactMap { $0 }.contains { IumrahTravelContextPolicy.day($0) == day } }
                    if !dayFlights.isEmpty {
                        Text("Перелёты по этому дню").font(.headline)
                        ForEach(dayFlights) { flight in
                            IumrahFlightIntelligenceCard(flight: flight, result: flightResults[flight.id])
                        }
                        Button("Открыть рейсы") { open(.flights) }.buttonStyle(IumrahSecondaryButtonStyle())
                    }
                    hotelDates(day)
                }
                if selected.isEmpty { Text("На этот день пока нет опубликованных событий.").font(.footnote).foregroundStyle(.secondary).iumrahLiveInformationCard() }
                ForEach(selected) { item in eventRow(item) }
                Text("Личная программа").font(.headline)
                Text("Заметки и события сохраняются только на этом устройстве и не меняют бронирование.").font(.caption).foregroundStyle(.secondary)
                ForEach(personal.filter { $0.day == day }.sorted { ($0.time ?? "99:99", $0.title) < ($1.time ?? "99:99", $1.title) }) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.time ?? "Без времени").font(.caption).foregroundStyle(.secondary)
                            Text(item.title).font(.subheadline)
                        }
                        Spacer()
                        Menu {
                            Button("Изменить") { edit(item) }
                            Button("Удалить", role: .destructive) { save(personal.filter { $0.id != item.id }) }
                        } label: { Image(systemName: "ellipsis.circle").font(.title2).accessibilityLabel("Действия") }
                    }.iumrahLiveInformationCard()
                }
                Button("Добавить личное событие") { edit(nil) }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(bookings.travelPersonalEvents[session.id] == nil || personal.count >= 120)
            } else { Text("Даты путешествия уточняются.").font(.footnote).foregroundStyle(.secondary) }
            if let error { Text(error).font(.footnote).foregroundStyle(.orange) }
        }
        .task(id: "\(session.id)|\(observedAt?.timeIntervalSince1970 ?? 0)") { do { try bookings.loadTravelPersonal(id: session.id) } catch { self.error = "Не удалось открыть личную программу." } }
        .sheet(isPresented: $showEditor) { editor }
    }
    @ViewBuilder private func hotelDates(_ day: String) -> some View {
        let stay = session.booking.stay, hotels = session.booking.hotelNames
        if stay.makkahCheckIn == day && !hotels.makkah.isEmpty { hotelRow("Заселение · Мекка", hotels.makkah) }
        if stay.makkahCheckOut == day && !hotels.makkah.isEmpty { hotelRow("Выселение · Мекка", hotels.makkah) }
        if stay.madinahCheckIn == day && !hotels.madinah.isEmpty { hotelRow("Заселение · Медина", hotels.madinah) }
        if stay.madinahCheckOut == day && !hotels.madinah.isEmpty { hotelRow("Выселение · Медина", hotels.madinah) }
    }
    private func hotelRow(_ title: String, _ hotel: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(hotel).font(.subheadline)
            Text("По датам бронирования · время уточняется").font(.caption).foregroundStyle(.secondary)
            Button("Открыть проживание") { open(.hotels) }.buttonStyle(IumrahSecondaryButtonStyle())
        }.iumrahLiveInformationCard()
    }
    private func eventRow(_ item: BookingItineraryItem) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(item.timeLocal.flatMap { IumrahTravelContextPolicy.date(item.dateLocal, $0) == nil ? nil : String($0.prefix(5)) } ?? "Без времени").font(.headline.monospacedDigit())
                Spacer()
                Text(status(item)).font(.caption).foregroundStyle(conflicts.contains(item.id) ? Color.orange : Color.secondary)
            }
            Text(item.title).font(.headline)
            if !item.location.isEmpty { Text(item.location).font(.caption).foregroundStyle(.secondary) }
            if !item.subtitle.isEmpty { Text(item.subtitle).font(.subheadline) }
            if !item.notes.isEmpty { Text(item.notes).font(.footnote).foregroundStyle(.secondary) }
            if let action = action(item) { Button(action.title) { open(action) }.buttonStyle(IumrahSecondaryButtonStyle()) }
        }.iumrahLiveInformationCard()
    }
    private func status(_ item: BookingItineraryItem) -> String {
        if conflicts.contains(item.id) { return "Требует уточнения" }
        switch item.executionState {
        case "completed": return offline ? "Завершено · ранее" : "Завершено"
        case "in_progress": return offline ? "Последний статус" : "В процессе"
        case "confirmed": return offline ? "Подтверждено ранее" : "Подтверждено"
        case "cancelled", "canceled": return "Отменено"
        case "delayed": return "Задержано"
        case "rescheduled": return "Перенесено"
        default: return "По программе"
        }
    }
    private func action(_ item: BookingItineraryItem) -> IumrahPageAction? {
        switch item.travelEvent.moment {
        case .departure?, .arrival?, .returning?: return .flights
        case .checkIn?: return .hotels
        case .transfer?: return .team
        case .umrah?: return .guide
        case .makkah?, .madinah?: return .prayer
        case nil: return nil
        }
    }
    private func edit(_ value: IumrahTravelPersonalEvent?) { editing = value; title = value?.title ?? ""; time = value?.time ?? ""; showEditor = true }
    private var editor: some View {
        NavigationStack {
            Form {
                TextField("Название или заметка", text: $title)
                TextField("Время (ЧЧ:ММ, необязательно)", text: $time).keyboardType(.numbersAndPunctuation)
                if let error { Text(error).foregroundStyle(.orange) }
                Button("Сохранить") {
                    guard let day = editing?.day ?? self.day else { return }
                    let text = title.trimmingCharacters(in: .whitespacesAndNewlines), clock = time.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty, text.count <= 240, clock.isEmpty || (clock.count == 5 && IumrahTravelContextPolicy.date(day, clock) != nil) else { error = "Введите название до 240 символов и корректное время."; return }
                    let item = IumrahTravelPersonalEvent(id: editing?.id ?? UUID(), day: day, title: text, time: clock.isEmpty ? nil : clock)
                    if save(personal.filter { $0.id != item.id } + [item]) { showEditor = false }
                }.buttonStyle(IumrahPrimaryButtonStyle())
            }.navigationTitle("Личное событие").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { showEditor = false } } }
        }
    }
    @discardableResult private func save(_ entries: [IumrahTravelPersonalEvent]) -> Bool {
        do { try bookings.saveTravelPersonal(id: session.id, entries: entries); error = nil; return true }
        catch { self.error = "Не удалось сохранить личное событие. Проверьте доступ к поездке."; return false }
    }
}

struct IumrahTravelWorshipPanel: View {
    let city: IumrahTravelCity
    var expanded = false
    var preferredPage: JourneyInfoPage = .prayer
    var open: ((IumrahPageAction) -> Void)? = nil
    @StateObject private var model = JourneyTravelInfoModel(resolveLocalCity: false)
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.iumrahTabIsActive) private var activeTab
    private var holyCity: IumrahHolyCity { city == .makkah ? .makkah : .madinah }
    private var place: IumrahPrayerPlace { IumrahPrayerPlace.presets.first(where: { $0.id == city.rawValue }) ?? IumrahPrayerPlace.presets[0] }
    private func title(_ kind: IumrahPrayerKind) -> String { kind.travelRussianTitle }
    private func methodTitle(_ method: IumrahPrayerMethod) -> String {
        switch method {
        case .ummAlQura: return "Умм аль-Кура"
        case .muslimWorldLeague: return "Всемирная исламская лига"
        case .egypt: return "Египетский метод"
        case .karachi: return "Университет Карачи"
        case .northAmerica: return "Исламское общество Северной Америки"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("В \(city == .makkah ? "Мекке" : "Медине")").font(.system(.title2, design: .default, weight: .bold))
            if preferredPage == .weather { weatherCard }
            TimelineView(.periodic(from: .now, by: 30)) { timeline in prayerCard(now: timeline.date) }
            if preferredPage != .weather { weatherCard }
        }
        .task(id: "\(city.rawValue)|\(activeTab)|\(scenePhase == .active)") {
            guard activeTab, scenePhase == .active else { return }
            await model.refresh(city: holyCity)
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(900)) } catch { break }
                guard !Task.isCancelled else { break }
                await model.refresh(city: holyCity)
            }
        }
    }
    private func prayerCard(now: Date) -> some View {
        let prayerState = IumrahPrayerState()
        let schedule = IumrahPrayerCalculator.calculate(on: now, place: place, method: prayerState.method, hanafi: prayerState.hanafi)
        let kinds: [IumrahPrayerKind] = [.fajr, .dhuhr, .asr, .maghrib, .isha]
        let local = schedule.entries.filter { kinds.contains($0.kind) }.sorted { $0.date < $1.date }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = place.timeZone
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86400)
        let next = local.first { $0.date > now } ?? IumrahPrayerCalculator.calculate(on: tomorrow, place: place, method: prayerState.method, hanafi: prayerState.hanafi).entries.first { $0.kind == .fajr }
        return VStack(alignment: .leading, spacing: 10) {
            Label("Время молитв", systemImage: "moon.stars").font(.headline)
            if let next {
                Text("Следующая молитва · " + title(next.kind)).font(.subheadline)
                Text(timerInterval: now...max(now, next.date), countsDown: true).font(.system(.largeTitle, design: .default, weight: .bold)).monospacedDigit()
            } else { Text("Расписание недоступно").font(.subheadline) }
            ForEach(local) { entry in
                HStack { Text(title(entry.kind)); Spacer(); Text(schedule.displayTime(entry.date)).monospacedDigit().fontWeight(.semibold) }.font(.subheadline)
            }
            Text("Местное время · расчёт на устройстве · \(methodTitle(prayerState.method)). Возможны отличия от расписания мечети.").font(.caption).foregroundStyle(.secondary)
            // The network timetable is kept separate from the local calculation used for reminders.
            if expanded, prayerState.method == .ummAlQura, !prayerState.hanafi, let day = model.prayers, day.city == holyCity, day.dateKey == IumrahTravelContextPolicy.day(now) {
                Divider()
                Text("Расписание AlAdhan").font(.headline)
                ForEach(day.prayers) { entry in HStack { Text(entry.title(.russian)); Spacer(); Text(entry.time).monospacedDigit() }.font(.subheadline) }
                Text("Сетевое расписание для метода Умм аль-Кура. Напоминания используют локальный расчёт.").font(.caption).foregroundStyle(.secondary)
            }
            if let open { Button("Открыть молитвы") { open(.prayer) }.buttonStyle(IumrahSecondaryButtonStyle()) }
            else { NavigationLink { IumrahPrayerTimesView() } label: { Text("Личные настройки молитв") }.buttonStyle(IumrahSecondaryButtonStyle()) }
        }.iumrahLiveInformationCard()
    }
    private var weatherCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Погода", systemImage: "cloud.sun").font(.headline)
            if let weather = model.weather, weather.city == holyCity, (-100...100).contains(weather.currentTemperature) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(Int(weather.currentTemperature.rounded()))°").font(.system(.largeTitle, design: .default, weight: .bold))
                        Text(weather.currentCondition.localized(.russian)).font(.subheadline)
                    }
                    Spacer(); Image(systemName: weather.currentCondition.symbol).font(.largeTitle)
                }
                Text(weather.updatedLabel(language: .russian, timeZone: holyCity.timeZone)).font(.caption).foregroundStyle(.secondary)
                if Date().timeIntervalSince(weather.fetchedAt) > 3600 { Text("Последний сохранённый прогноз. Актуальность не подтверждена.").font(.caption).foregroundStyle(.secondary) }
                let hours = Array((weather.hourly ?? []).filter { $0.date >= .now && (-100...100).contains($0.temperature) }.prefix(expanded ? 12 : 4))
                if !hours.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 18) {
                            ForEach(hours) { hour in
                                VStack(spacing: 7) {
                                    Text(localTime(hour.date)).font(.caption)
                                    Image(systemName: hour.condition.symbol)
                                    Text("\(Int(hour.temperature.rounded()))°").font(.headline)
                                }
                            }
                        }
                    }
                }
                if weather.currentTemperature >= 35 && Date().timeIntervalSince(weather.fetchedAt) < 3600 { Text("Жаркая погода: планируйте выходы с учётом жары и возьмите воду.").font(.footnote) }
            } else if model.isRefreshing { ProgressView() }
            else { Text("Прогноз пока недоступен.").font(.footnote).foregroundStyle(.secondary) }
            Text("Источник прогноза: MET Norway.").font(.caption2).foregroundStyle(.secondary)
            if let open { Button("Подробнее о погоде") { open(.weather) }.buttonStyle(IumrahSecondaryButtonStyle()) }
            else { Button("Обновить прогноз") { Task { await model.refresh(city: holyCity, force: true) } }.buttonStyle(IumrahSecondaryButtonStyle()) }
        }.iumrahLiveInformationCard()
    }
    private func localTime(_ date: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.timeZone = holyCity.timeZone; f.dateFormat = "HH:mm"; return f.string(from: date) }
}

struct IumrahTravelWorshipScreen: View {
    let initialCity: IumrahTravelCity?
    let initialPage: JourneyInfoPage
    @State private var manualCity: IumrahTravelCity?
    init(initialCity: IumrahTravelCity?, initialPage: JourneyInfoPage) {
        self.initialCity = initialCity; self.initialPage = initialPage
        _manualCity = State(initialValue: initialCity)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Город", selection: $manualCity) {
                    Text("Выберите город").tag(nil as IumrahTravelCity?)
                    ForEach(IumrahTravelCity.allCases, id: \.rawValue) { Text($0.title).tag(Optional($0)) }
                }.pickerStyle(.segmented)
                if let city = manualCity { IumrahTravelWorshipPanel(city: city, expanded: true, preferredPage: initialPage).id(city) }
                else { Text("Выберите Мекку или Медину для просмотра времени молитв и прогноза.").font(.footnote).foregroundStyle(.secondary) }
            }.padding(IumrahDesign.pagePadding)
        }.navigationTitle(initialPage == .prayer ? "Время молитв" : "Погода")
            .navigationBarTitleDisplayMode(.inline)

    }
}
