import Foundation
import SwiftUI

enum BookingItineraryPresentation {
    case preview
    case fullScreen
}

struct BookingItineraryCalendarView: View {
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var settings: AppSettingsStore

    let bookingID: String
    let startDate: String
    let endDate: String
    let booking: RemoteBooking
    let presentation: BookingItineraryPresentation
    let onOpenFullSchedule: (() -> Void)?

    @State private var selectedDay: String?
    @State private var loading = true
    @State private var errorText: String?
    @State private var retryRequest: UUID?

    private struct LoadKey: Equatable {
        let bookingID: String
        let accessToken: String?
        let status: String?
        let startDate: String
        let endDate: String
        let language: AppSettingsStore.Language
        let retryRequest: UUID?
    }

    private var loadKey: LoadKey {
        let session = bookings.booking(id: bookingID)
        return LoadKey(bookingID: bookingID, accessToken: session?.accessToken, status: session?.effectiveStatus,
            startDate: startDate, endDate: endDate, language: settings.language, retryRequest: retryRequest)
    }
    @State private var lastRetry: UUID?
    @ScaledMetric(relativeTo: .body) private var dayWidth: CGFloat = 58
    @ScaledMetric(relativeTo: .body) private var dayHeight: CGFloat = 64

    init(
        bookingID: String,
        startDate: String,
        endDate: String,
        booking: RemoteBooking,
        presentation: BookingItineraryPresentation = .preview,
        onOpenFullSchedule: (() -> Void)? = nil
    ) {
        self.bookingID = bookingID
        self.startDate = startDate
        self.endDate = endDate
        self.booking = booking
        self.presentation = presentation
        self.onOpenFullSchedule = onOpenFullSchedule
    }

    private enum TemporalState: Equatable {
        case neutral
        case completed
        case active
        case upcoming
        case delayed
        case rescheduled
    }

    private var serverItems: [BookingItineraryItem] {
        (bookings.cachedItinerary(for: bookingID, language: settings.language) ?? []).map(localizedServerItem)
    }

    /// A legacy operational itinerary can contain every event on a single day.
    /// When that happens, use the package-aware baseline generated from the exact
    /// hotel stay dates and arrival city instead of presenting a broken schedule.
    private var hasServerSchedule: Bool {
        if serverItems.contains(where: { $0.timeLocal != nil || $0.executionState != nil }) { return true }
        let distinctServerDays = Set(serverItems.map(\.dateLocal)).count
        let tripDayCount = Self.dayRange(from: startDate, through: endDate).count
        let minimumUsefulDays = min(3, max(2, tripDayCount - 1))
        return distinctServerDays >= minimumUsefulDays
    }

    private var items: [BookingItineraryItem] {
        if hasServerSchedule { return serverItems }
        return BookingItineraryPlanner.make(booking: booking, language: settings.language)
    }

    private var days: [String] {
        let range = Self.dayRange(from: startDate, through: endDate)
        if !range.isEmpty { return range }
        return Array(Set(items.map(\.dateLocal))).sorted()
    }

    private var effectiveDay: String? {
        if let selectedDay, days.contains(selectedDay) { return selectedDay }
        return preferredInitialDay(in: days)
    }

    private var selectedItems: [BookingItineraryItem] {
        guard let day = effectiveDay else { return [] }
        return items.filter { $0.dateLocal == day }.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.title < rhs.title
        }
    }

    private var visibleSelectedItems: [BookingItineraryItem] {
        switch presentation {
        case .preview:
            return Array(selectedItems.prefix(4))
        case .fullScreen:
            return selectedItems
        }
    }

    private var selectedDayIsToday: Bool {
        guard let day = effectiveDay else { return false }
        return day == Self.todaySaudiString()
    }

    private var shouldUseDetailedTimeView: Bool {
        selectedDayIsToday && visibleSelectedItems.contains(where: { $0.timeLocal?.isEmpty == false })
    }

    private var bodySpacing: CGFloat {
        presentation == .fullScreen ? 18 : 16
    }

    var body: some View {
        VStack(alignment: .leading, spacing: bodySpacing) {
            header
            if !hasServerSchedule && !items.isEmpty {
                IumrahTravelRow(title: tr("Preliminary itinerary", "Предварительный план", "Dastlabki reja", "Дастлабки режа"),
                    subtitle: tr("Based on booking details. Operational times are pending.", "По данным бронирования. Оперативное время уточняется.", "Bron asosida. Vaqt aniqlanmoqda.", "Брон асосида. Вақт аниқланмоқда."),
                    symbol: "calendar", navigates: false)
            }
            if let errorText, !items.isEmpty {
                IumrahDiscoveryStatus(kind: .failed, title: tr("Could not refresh itinerary", "Не удалось обновить расписание", "Jadval yangilanmadi", "Жадвал янгиланмади"), detail: errorText,
                    symbol: "arrow.clockwise", actionTitle: tr("Retry", "Повторить", "Qayta urinish", "Қайта уриниш"), action: { retryRequest = UUID() })
            }

            if presentation == .fullScreen {
                selectedDaySummary
            }

            if !days.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: IumrahFoundation.Space.xs) {
                            ForEach(days, id: \.self) { day in
                                dayChip(day).id(day)
                            }
                        }
                        .padding(.horizontal, 1)
                    }
                    .task(id: effectiveDay) {
                        if let effectiveDay { proxy.scrollTo(effectiveDay, anchor: .center) }
                    }
                }
            }

            content
        }
        .padding(IumrahFoundation.Space.cardInset)
        .iumrahSurface()
        .task(id: loadKey) {
            let key = loadKey
            let force = key.retryRequest != lastRetry
            lastRetry = key.retryRequest
            if selectedDay == nil { selectedDay = preferredInitialDay(in: days) }
            loading = bookings.cachedItinerary(for: bookingID, language: key.language) == nil
            defer { if key == loadKey { loading = false } }
            do {
                _ = try await bookings.loadItinerary(for: bookingID, language: key.language, force: force)
                guard !Task.isCancelled, key == loadKey else { return }
                if !bookings.itineraryOffline.contains(bookingID) { errorText = nil }
            } catch {
                guard !Task.isCancelled, key == loadKey, !(error is CancellationError) else { return }
                errorText = L10n.error(error, key.language)
            }
        }
        .onChange(of: bookings.itineraryObservedAt[bookingID]) { _, _ in
            if !bookings.itineraryOffline.contains(bookingID) { errorText = nil }
        }
        .onChange(of: days) { _, newDays in
            if selectedDay == nil || !newDays.contains(selectedDay ?? "") {
                selectedDay = preferredInitialDay(in: newDays)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(IumrahType.sectionTitle)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if presentation == .preview, let onOpenFullSchedule {
                Button {
                    IumrahHaptics.selection()
                    onOpenFullSchedule()
                } label: {
                    HStack(spacing: 8) {
                        Text(openButtonTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.primary)
                            .frame(width: 44, height: 44)
                            .iumrahControlSurface(in: Circle())
                    }
                }
                .buttonStyle(.plain)
            } else {
                IumrahIconBadge(
                    systemName: "calendar.badge.clock",
                    role: .calendar,
                    size: 44,
                    symbolSize: 18,
                    shape: .circle
                )
            }
        }
    }

    @ViewBuilder
    private var selectedDaySummary: some View {
        if let effectiveDay {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(fullDateTitle(effectiveDay))
                        .font(.subheadline.weight(.bold))
                    Text(selectedDayIsToday ? currentDaySubtitle : ordinaryDaySubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if selectedDayIsToday {
                    Text(nowLabel)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 11)
                        .frame(minHeight: 30)
                        .background(Color.iumrahPrimaryButtonBackground, in: Capsule())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .iumrahSurface(radius: IumrahDesign.compactRadius, fill: .iumrahRaisedBackground, stroke: .clear)
        }
    }

    @ViewBuilder
    private var content: some View {
        if loading && items.isEmpty {
            HStack(spacing: 10) {
                ProgressView()
                Text(loadingText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .center)
        } else if let errorText, items.isEmpty {
            Text(errorText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
        } else if selectedItems.isEmpty {
            Text(emptyText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        } else {
            VStack(spacing: shouldUseDetailedTimeView ? 14 : 10) {
                ForEach(Array(visibleSelectedItems.enumerated()), id: \.element.id) { index, item in
                    if shouldUseDetailedTimeView {
                        timedTimelineRow(item, index: index, isLast: index == visibleSelectedItems.count - 1)
                    } else {
                        compactEventRow(item)
                    }
                }
            }
        }
    }

    private func dayChip(_ day: String) -> some View {
        let selected = effectiveDay == day
        let today = day == Self.todaySaudiString()
        let width: CGFloat = max(44, dayWidth)
        let height: CGFloat = max(44, dayHeight)

        return Button {
            withAnimation(.snappy(duration: 0.22)) {
                selectedDay = day
            }
            IumrahHaptics.selection()
        } label: {
            VStack(spacing: 4) {
                Text(Self.dayNumber(day))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                Text(Self.weekday(day, locale: settings.language.localeIdentifier))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(selected ? Color.iumrahPrimaryButtonText : Color.secondary)
                if today {
                    Circle()
                        .fill(selected ? Color.iumrahPrimaryButtonText : Color.primary)
                        .frame(width: 5, height: 5)
                }
            }
            .foregroundStyle(selected ? Color.iumrahPrimaryButtonText : Color.primary)
            .frame(minWidth: width, minHeight: height)
            .padding(.horizontal, IumrahFoundation.Space.xxs)
            .background(selected ? Color.iumrahPrimaryButtonBackground : Color.iumrahRaisedBackground,
                in: RoundedRectangle(cornerRadius: IumrahFoundation.Radius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(fullDateTitle(day))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func compactEventRow(_ item: BookingItineraryItem) -> some View {
        HStack(alignment: .top, spacing: 11) {
            if let time = item.timeLocal, !time.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(time)
                        .font(.subheadline.bold())
                        .monospacedDigit()
                    if let end = item.endTimeLocal, !end.isEmpty, end != time {
                        Text(end)
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 43, alignment: .leading)
                .padding(.top, 2)
            }

            IumrahIconBadge(
                systemName: safeIcon(item.icon),
                size: 40,
                symbolSize: 16,
                cornerRadius: 14
            )

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(.subheadline.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                if !item.subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    if !item.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        HStack(spacing: 5) {
                            IumrahInlineIcon(systemName: "mappin", role: .location, size: 10)
                            Text(item.location)
                        }
                    }
                    if let duration = durationText(for: item) {
                        HStack(spacing: 5) {
                            IumrahInlineIcon(systemName: "clock", role: .calendar, size: 10)
                            Text(duration)
                        }
                    }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .iumrahSurface(radius: IumrahDesign.compactRadius, fill: .iumrahRaisedBackground, stroke: .clear)
    }

    private func timedTimelineRow(_ item: BookingItineraryItem, index: Int, isLast: Bool) -> some View {
        let state = temporalState(for: item)

        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.timeLocal ?? "—")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                if let end = item.endTimeLocal, !end.isEmpty, end != item.timeLocal {
                    Text(end)
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                if let duration = durationText(for: item) {
                    Text(duration)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(width: 66, alignment: .leading)
            .padding(.top, 2)

            VStack(spacing: 0) {
                Circle()
                    .fill(stateTint(state))
                    .frame(width: state == .active ? 14 : 11, height: state == .active ? 14 : 11)
                    .overlay {
                        if state == .active {
                            Circle()
                                .strokeBorder(stateTint(state).opacity(0.25), lineWidth: 8)
                                .frame(width: 26, height: 26)
                        }
                    }
                    .padding(.top, 7)

                if !isLast {
                    Rectangle()
                        .fill(Color.primary.opacity(0.10))
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                        .padding(.top, 6)
                }
            }
            .frame(width: 24)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    IumrahIconBadge(
                        systemName: safeIcon(item.icon),
                        tint: stateTint(state),
                        size: 42,
                        symbolSize: 16,
                        cornerRadius: 14
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                        if !item.subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(item.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !item.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            HStack(spacing: 5) {
                                IumrahInlineIcon(systemName: "mappin", role: .location, size: 10)
                                Text(item.location)
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 8)

                    if state != .neutral {
                        Text(stateTitle(state))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(state == .completed ? .secondary : .primary)
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                            .background(statePillBackground(state), in: Capsule())
                    }
                }

                if !item.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(item.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .iumrahSurface(radius: IumrahDesign.compactRadius, fill: stateCardBackground(state),
                           stroke: state == .active ? stateTint(state).opacity(0.22) : .iumrahLine,
                           lineWidth: state == .active ? 1 : 0.75)
        }
    }

    private func temporalState(for item: BookingItineraryItem) -> TemporalState {
        switch item.executionState {
        case "completed": return .completed
        case "in_progress": return .active
        case "delayed": return .delayed
        case "rescheduled": return .rescheduled
        default:
            if selectedDayIsToday, let start = localDateTime(day: item.dateLocal, time: item.timeLocal), Date() < start { return .upcoming }
            return .neutral
        }
    }

    private func localDateTime(day: String, time: String?) -> Date? {
        guard let time, !time.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return Self.dateTimeParser.date(from: "\(day)T\(time)")
    }

    private func durationText(for item: BookingItineraryItem) -> String? {
        guard let start = localDateTime(day: item.dateLocal, time: item.timeLocal),
              let end = localDateTime(day: item.dateLocal, time: item.endTimeLocal) else { return nil }
        let minutes = max(1, Int(end.timeIntervalSince(start) / 60))
        return durationLabel(minutes)
    }

    private func durationLabel(_ minutes: Int) -> String {
        let hours = minutes / 60
        let mins = minutes % 60
        switch settings.language {
        case .russian:
            if hours > 0 && mins > 0 { return "≈ \(hours) ч \(mins) мин" }
            if hours > 0 { return "≈ \(hours) ч" }
            return "≈ \(mins) мин"
        case .turkish:
            if hours > 0 && mins > 0 { return "~ \(hours) sa. \(mins) dk." }
            if hours > 0 { return "~ \(hours) sa." }
            return "~ \(mins) dk."
        case .arabic:
            if hours > 0 && mins > 0 { return "≈ \(hours) س \(mins) د" }
            if hours > 0 { return "≈ \(hours) س" }
            return "≈ \(mins) د"
        case .indonesian, .malay, .english:
            if hours > 0 && mins > 0 { return "~ \(hours)h \(mins)m" }
            if hours > 0 { return "~ \(hours)h" }
            return "~ \(mins)m"
        case .uzbek:
            if hours > 0 && mins > 0 { return "≈ \(hours) soat \(mins) daq" }
            if hours > 0 { return "≈ \(hours) soat" }
            return "≈ \(mins) daq"
        case .uzbekCyrillic:
            if hours > 0 && mins > 0 { return "≈ \(hours) соат \(mins) дақ" }
            if hours > 0 { return "≈ \(hours) соат" }
            return "≈ \(mins) дақ"
        }
    }

    private func stateTint(_ state: TemporalState) -> Color {
        switch state {
        case .active: return Color.blue
        case .upcoming, .delayed, .rescheduled: return Color.orange
        case .completed: return Color.gray
        case .neutral: return Color.blue
        }
    }

    private func statePillBackground(_ state: TemporalState) -> Color {
        switch state {
        case .active: return Color.blue.opacity(0.14)
        case .upcoming, .delayed, .rescheduled: return Color.orange.opacity(0.16)
        case .completed: return Color.primary.opacity(0.08)
        case .neutral: return Color.clear
        }
    }

    private func stateCardBackground(_ state: TemporalState) -> Color {
        switch state {
        case .active: return Color.blue.opacity(0.08)
        case .upcoming, .delayed, .rescheduled: return Color.iumrahRaisedBackground.opacity(0.86)
        case .completed, .neutral: return Color.iumrahRaisedBackground.opacity(0.72)
        }
    }

    private func stateTitle(_ state: TemporalState) -> String {
        if state == .delayed { return tr("Delayed", "Задерживается", "Kechikmoqda", "Кечикмоқда") }
        if state == .rescheduled { return tr("Rescheduled", "Перенесено", "Ko‘chirildi", "Кўчирилди") }
        switch (state, settings.language) {
        case (.active, .russian): return "Сейчас"
        case (.upcoming, .russian): return "Далее"
        case (.completed, .russian): return "Завершено"
        case (.neutral, .russian): return ""

        case (.active, .turkish): return TurkishLocalization.phrase("Now")

        case (.active, .arabic): return ArabicLocalization.phrase("Now")
        case (.active, .indonesian), (.active, .malay), (.active, .english): return "Now"
        case (.upcoming, .turkish): return TurkishLocalization.phrase("Next")
        case (.upcoming, .arabic): return ArabicLocalization.phrase("Next")
        case (.upcoming, .indonesian), (.upcoming, .malay), (.upcoming, .english): return "Next"
        case (.completed, .turkish): return TurkishLocalization.phrase("Done")
        case (.completed, .arabic): return ArabicLocalization.phrase("Done")
        case (.completed, .indonesian), (.completed, .malay), (.completed, .english): return "Done"
        case (.neutral, .turkish): return TurkishLocalization.phrase("")
        case (.neutral, .arabic): return ArabicLocalization.phrase("")
        case (.neutral, .indonesian), (.neutral, .malay), (.neutral, .english): return ""

        case (.active, .uzbek): return "Hozir"
        case (.upcoming, .uzbek): return "Keyin"
        case (.completed, .uzbek): return "Bajarildi"
        case (.neutral, .uzbek): return ""

        case (.active, .uzbekCyrillic): return "Ҳозир"
        case (.upcoming, .uzbekCyrillic): return "Кейин"
        case (.completed, .uzbekCyrillic): return "Бажарилди"
        case (.neutral, .uzbekCyrillic): return ""
        case (.delayed, _), (.rescheduled, _): return ""
        }
    }

    private func localizedServerItem(_ item: BookingItineraryItem) -> BookingItineraryItem {
        let kind = (item.kind ?? "").lowercased()
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = "\(kind) \(title.lowercased())"

        let localizedTitle: String = {
            if containsAny(normalized, ["passport", "immigration", "baggage", "паспорт", "багаж", "nazorat", "назорат"]) {
                return tr("Passport control and baggage", "Паспортный контроль и багаж", "Pasport nazorati va bagaj", "Паспорт назорати ва багаж")
            }
            if containsAny(normalized, ["hotel_check", "checkin", "check-in", "засел", "joylash", "жойлаш"]) {
                return tr("Hotel check-in", "Заселение в отель", "Mehmonxonaga joylashish", "Меҳмонхонага жойлашиш")
            }
            if containsAny(normalized, ["hotel_transfer", "transfer_to_hotel", "трансфер в отель", "mehmonxonaga transfer", "меҳмонхонага трансфер"]) {
                return tr("Transfer to hotel", "Трансфер в отель", "Mehmonxonaga transfer", "Меҳмонхонага трансфер")
            }
            if containsAny(normalized, ["airport_transfer", "transfer_to_airport", "трансфер в аэропорт", "aeroportga transfer", "аэропортга трансфер"]) {
                return tr("Transfer to airport", "Трансфер в аэропорт", "Aeroportga transfer", "Аэропортга трансфер")
            }
            if containsAny(normalized, ["arrival", "прилёт", "прибыт", "saud", "yetib kel", "келиш"]) && !normalized.contains("departure") {
                return tr("Arrival in Saudi Arabia", "Прилёт в Саудовскую Аравию", "Saudiya Arabistoniga yetib kelish", "Саудия Арабистонига етиб келиш")
            }
            if containsAny(normalized, ["makkah_ziyar", "зияраты мек", "makka ziyor", "макка зиёрат"]) {
                return tr("Makkah ziyarat", "Зияраты Мекки", "Makka ziyoratlari", "Макка зиёратлари")
            }
            if containsAny(normalized, ["madinah_ziyar", "зияраты мед", "madina ziyor", "мадина зиёрат"]) {
                return tr("Madinah ziyarat", "Зияраты Медины", "Madina ziyoratlari", "Мадина зиёратлари")
            }
            if containsAny(normalized, ["to_makkah", "переезд в мек", "makkaga", "маккага"]) {
                return tr("Transfer to Makkah", "Переезд в Мекку", "Makkaga yo‘l", "Маккага йўл")
            }
            if containsAny(normalized, ["to_madinah", "переезд в мед", "madinaga", "мадинага"]) {
                return tr("Transfer to Madinah", "Переезд в Медину", "Madinaga yo‘l", "Мадинага йўл")
            }
            if containsAny(normalized, ["flight_home", "departure", "вылет домой", "уйга парвоз", "uyga parvoz"]) {
                return tr("Flight home", "Вылет домой", "Uyga parvoz", "Уйга парвоз")
            }
            if containsAny(normalized, ["free_day", "свободный день", "erkin kun", "эркин кун"]) {
                return tr("Free day", "Свободный день", "Erkin kun", "Эркин кун")
            }
            if containsAny(normalized, ["umrah", "умра", "umra", "умра"]) {
                return tr("Umrah", "Умра", "Umra", "Умра")
            }
            return title
        }()

        return BookingItineraryItem(
            id: item.id,
            bookingID: item.bookingID,
            dateLocal: item.dateLocal,
            sortOrder: item.sortOrder,
            title: localizedTitle,
            subtitle: localizedServerSubtitle(item.subtitle),
            icon: item.icon,
            location: localizedServerLocation(item.location),
            notes: item.notes,
            createdAt: item.createdAt,
            updatedAt: item.updatedAt,
            timeLocal: item.timeLocal,
            endTimeLocal: item.endTimeLocal,
            kind: item.kind, executionState: item.executionState
        )
    }

    private func localizedServerSubtitle(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if let minutes = numericMinutes(from: trimmed) {
            switch settings.language {
            case .russian: return "\(minutes) мин"
            case .turkish: return TurkishLocalization.phrase("\(minutes) min")
            case .arabic: return ArabicLocalization.phrase("\(minutes) min")
            case .indonesian, .malay, .english: return "\(minutes) min"
            case .uzbek: return "\(minutes) daq"
            case .uzbekCyrillic: return "\(minutes) дақ"
            }
        }
        return trimmed
    }

    private func localizedServerLocation(_ value: String) -> String {
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "медина", "madinah", "madina", "мадина": return tr("Madinah", "Медина", "Madina", "Мадина")
        case "мекка", "makkah", "makka", "макка": return tr("Makkah", "Мекка", "Makka", "Макка")
        case "джидда", "jeddah", "jidda", "жидда": return tr("Jeddah", "Джидда", "Jidda", "Жидда")
        default: return value
        }
    }

    private func numericMinutes(from value: String) -> Int? {
        let normalized = value.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let suffixes = [" min", " мин", " daq", " дақ"]
        for suffix in suffixes where normalized.hasSuffix(suffix) {
            let number = normalized.dropLast(suffix.count).trimmingCharacters(in: .whitespacesAndNewlines)
            return Int(number)
        }
        return nil
    }

    private func containsAny(_ value: String, _ needles: [String]) -> Bool {
        needles.contains { value.contains($0) }
    }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ cyrl: String) -> String {
        switch settings.language {
        case .russian: return ru
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian, .malay, .english: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return cyrl
        }
    }

    private func safeIcon(_ value: String) -> String {
        let icon = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return icon.isEmpty ? "calendar" : icon
    }

    private func preferredInitialDay(in values: [String]) -> String? {
        guard !values.isEmpty else { return nil }
        let today = Self.todaySaudiString()
        if values.contains(today) { return today }
        return values.first
    }

    private func fullDateTitle(_ day: String) -> String {
        guard let date = Self.parser.date(from: day) else { return day }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: settings.language.localeIdentifier)
        formatter.timeZone = Self.saudiTimeZone
        formatter.setLocalizedDateFormatFromTemplate("d MMMM EEEE")
        return formatter.string(from: date)
    }

    private var title: String {
        switch settings.language {
        case .russian: return "Расписание поездки"
        case .turkish: return TurkishLocalization.phrase("Trip schedule")
        case .arabic: return ArabicLocalization.phrase("Trip schedule")
        case .indonesian, .malay, .english: return "Trip schedule"
        case .uzbek: return "Safar jadvali"
        case .uzbekCyrillic: return "Сафар жадвали"
        }
    }

    private var subtitle: String {
        switch settings.language {
        case .russian: return "По времени — прилёт, контроль, трансферы, отели, Умра и вылет"
        case .turkish: return TurkishLocalization.phrase("Timed arrival, controls, transfers, hotels, Umrah and departure")
        case .arabic: return ArabicLocalization.phrase("Timed arrival, controls, transfers, hotels, Umrah and departure")
        case .indonesian, .malay, .english: return "Timed arrival, controls, transfers, hotels, Umrah and departure"
        case .uzbek: return "Vaqt bo‘yicha parvoz, nazorat, transfer, mehmonxona, Umra va jo‘nab ketish"
        case .uzbekCyrillic: return "Вақт бўйича парвоз, назорат, трансфер, меҳмонхона, Умра ва жўнаб кетиш"
        }
    }

    private var openButtonTitle: String {
        switch settings.language {
        case .russian: return "Полностью"
        case .turkish: return TurkishLocalization.phrase("Full")
        case .arabic: return ArabicLocalization.phrase("Full")
        case .indonesian, .malay, .english: return "Full"
        case .uzbek: return "To‘liq"
        case .uzbekCyrillic: return "Тўлиқ"
        }
    }

    private var currentDaySubtitle: String {
        switch settings.language {
        case .russian: return "Текущий день раскрыт по времени и подсвечивает активный этап поездки."
        case .turkish: return TurkishLocalization.phrase("Today is expanded by time and highlights the current journey stage.")
        case .arabic: return ArabicLocalization.phrase("Today is expanded by time and highlights the current journey stage.")
        case .indonesian, .malay, .english: return "Today is expanded by time and highlights the current journey stage."
        case .uzbek: return "Bugungi kun vaqt bo‘yicha ochilgan va joriy bosqichni ko‘rsatadi."
        case .uzbekCyrillic: return "Бугунги кун вақт бўйича очилган ва жорий босқични кўрсатади."
        }
    }

    private var ordinaryDaySubtitle: String {
        switch settings.language {
        case .russian: return "Для прошлых и предстоящих дней события показаны как запланированная цепочка."
        case .turkish: return TurkishLocalization.phrase("Past and upcoming days are shown as a planned chain of events.")
        case .arabic: return ArabicLocalization.phrase("Past and upcoming days are shown as a planned chain of events.")
        case .indonesian, .malay, .english: return "Past and upcoming days are shown as a planned chain of events."
        case .uzbek: return "O‘tgan va kelgusi kunlar rejalashtirilgan zanjir sifatida ko‘rsatiladi."
        case .uzbekCyrillic: return "Ўтган ва келгуси кунлар режалаштирилган занжир сифатида кўрсатилади."
        }
    }

    private var nowLabel: String {
        switch settings.language {
        case .russian: return "Сейчас"
        case .turkish: return TurkishLocalization.phrase("Now")
        case .arabic: return ArabicLocalization.phrase("Now")
        case .indonesian, .malay, .english: return "Now"
        case .uzbek: return "Hozir"
        case .uzbekCyrillic: return "Ҳозир"
        }
    }

    private var loadingText: String {
        switch settings.language {
        case .russian: return "Загружаем расписание…"
        case .turkish: return TurkishLocalization.phrase("Loading schedule…")
        case .arabic: return ArabicLocalization.phrase("Loading schedule…")
        case .indonesian, .malay, .english: return "Loading schedule…"
        case .uzbek: return "Jadval yuklanmoqda…"
        case .uzbekCyrillic: return "Жадвал юкланмоқда…"
        }
    }

    private var emptyText: String {
        switch settings.language {
        case .russian: return "На этот день пока нет запланированных событий."
        case .turkish: return TurkishLocalization.phrase("No scheduled events for this day yet.")
        case .arabic: return ArabicLocalization.phrase("No scheduled events for this day yet.")
        case .indonesian, .malay, .english: return "No scheduled events for this day yet."
        case .uzbek: return "Bu kun uchun hali rejalashtirilgan tadbir yo‘q."
        case .uzbekCyrillic: return "Бу кун учун ҳали режалаштирилган тадбир йўқ."
        }
    }

    private static func dayRange(from start: String, through end: String) -> [String] {
        guard let startDate = parser.date(from: start), let endDate = parser.date(from: end), startDate <= endDate else { return [] }
        var output: [String] = []
        var cursor = startDate
        let calendar = Calendar(identifier: .gregorian)
        while cursor <= endDate && output.count < 40 {
            output.append(parser.string(from: cursor))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return output
    }

    private static func dayNumber(_ day: String) -> String {
        guard let date = parser.date(from: day) else { return day }
        let formatter = DateFormatter()
        formatter.dateFormat = "dd"
        formatter.timeZone = saudiTimeZone
        return formatter.string(from: date)
    }

    private static func weekday(_ day: String, locale: String) -> String {
        guard let date = parser.date(from: day) else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.timeZone = saudiTimeZone
        formatter.dateFormat = "EE"
        return formatter.string(from: date).replacingOccurrences(of: ".", with: "")
    }

    private static func todaySaudiString() -> String {
        parser.string(from: Date())
    }

    private static let saudiTimeZone = TimeZone(secondsFromGMT: 3 * 3600) ?? .current

    private static let parser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = saudiTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let dateTimeParser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = saudiTimeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter
    }()
}
