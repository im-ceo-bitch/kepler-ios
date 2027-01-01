import SwiftUI

/// Home sections use the app’s existing navigation and supplier models.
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
                            IumrahHomeStorefrontCard(image: "IumrahFlightsShowcaseHero", eyebrow: c.t("Ваша поездка", "Your journey", "Safaringiz", "Сафарингиз"), title: "\(booking.booking.input.originCode) → \(booking.booking.input.arrivalAirportCode)", subtitle: L10n.status(booking.effectiveStatus, settings.language) + " · " + booking.displayBookingNumber, compact: true)
                        }.buttonStyle(.plain)
                    }
                    if let draft = data.smart {
                        Button { resumeSmart(draft) } label: {
                            IumrahHomeStorefrontCard(image: "IumrahConfiguratorHero", eyebrow: c.t("Продолжить сборку", "Resume planning", "Tuzishni davom ettirish", "Тузишни давом эттириш"), title: IumrahServiceLabels.smart(settings.language), subtitle: c.month(draft.preferences.month) + " · " + String(draft.preferences.duration) + " " + c.t("дн.", "days", "kun", "кун"), compact: true)
                        }.buttonStyle(.plain)
                    }
                    if let trip = data.flightSearch {
                        Button { repeatFlight(trip) } label: {
                            IumrahHomeStorefrontCard(image: "IumrahFlightsHomeCard", eyebrow: c.t("Недавний поиск", "Recent search", "So‘nggi qidiruv", "Сўнгги қидирув"), title: "\(trip.originCode) → \(trip.outboundDestinationCode)", subtitle: c.date(trip.departureDate), compact: true)
                        }.buttonStyle(.plain)
                    }
                    ForEach(data.hotels.prefix(4)) { visit in
                        NavigationLink { HomeRecentHotelDestination(visit: visit) } label: {
                            IumrahHomeEditorialCard(eyebrow: c.t("Просмотренный отель", "Viewed hotel", "Ko‘rilgan mehmonxona", "Кўрилган меҳмонхона"), title: visit.hotel.name, subtitle: String(repeating: "★", count: max(0, visit.hotel.roundedStars)), compact: true) {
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
    @EnvironmentObject private var journey: JourneyStore
    let onFlight: (TripDraft) -> Void

    var body: some View {
        let language = settings.language
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            IumrahHomeSectionHeader(title: IumrahNavigationCopy.text(language,
                "Ваше следующее путешествие", "Your next journey", "Keyingi safaringiz", "Кейинги сафарингиз",
                "رحلتك القادمة", "Bir sonraki seyahatiniz", "Perjalanan Anda berikutnya", "Perjalanan anda seterusnya"))
            IumrahHomeStorefrontShelf {
                city("makkah", image: "MakkahBackground", title: IumrahNavigationCopy.text(language,
                    "Мекка", "Makkah", "Makka", "Макка", "مكة", "Mekke", "Makkah", "Makkah"))
                city("madinah", image: "ZiyaratQuba1", title: IumrahNavigationCopy.text(language,
                    "Медина", "Madinah", "Madina", "Мадина", "المدينة المنورة", "Medine", "Madinah", "Madinah"))
                city("jeddah", image: "IumrahServicesFlightHero", title: IumrahNavigationCopy.text(language,
                    "Джидда", "Jeddah", "Jidda", "Жидда", "جدة", "Cidde", "Jeddah", "Jeddah"))
            }
        }
        .accessibilityIdentifier("iumrah.home.destinations")
    }

    private func city(_ city: String, image: String, title: String) -> some View {
        let language = settings.language
        let subtitle = city == "jeddah"
            ? IumrahNavigationCopy.text(language, "Подобрать рейс в Джидду", "Find a flight to Jeddah",
                "Jiddaga reys tanlash", "Жиддага рейс танлаш", "ابحث عن رحلة إلى جدة", "Cidde uçuşu bul",
                "Cari penerbangan ke Jeddah", "Cari penerbangan ke Jeddah")
            : IumrahNavigationCopy.text(language, "Выбрать отель", "Find a hotel", "Mehmonxona tanlash",
                "Меҳмонхона танлаш", "اختر فندقاً", "Otel seç", "Pilih hotel", "Pilih hotel")
        return Button {
            // Jeddah is a flight gateway. Sending it to the two-city hotel
            // supplier would silently open results for the wrong city.
            if city == "jeddah" {
                var trip = journey.trip
                trip.arrivalAirport = .jeddah
                trip.saudiArrivalDate = nil
                if trip.scope == .makkahOnly || trip.isWeekendUmrah { trip.selectedReturnAirport = .jeddah }
                onFlight(trip)
            } else {
                let day = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
                chrome.findHotels(.init(city: city, checkin: day, nights: 7, adults: 2))
            }
        } label: {
            IumrahHomeStorefrontCard(image: image, eyebrow: IumrahNavigationCopy.text(language,
                "Направления", "Destinations", "Yo‘nalishlar", "Йўналишлар", "الوجهات", "Destinasyonlar",
                "Destinasi", "Destinasi"), title: title, subtitle: subtitle, destination: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("iumrah.home.destination.\(city)")
    }
}

struct HomeActivityPreferences: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @ObservedObject private var history = HomePersonalizationStore.shared
    @State private var expanded = false
    private var c: HomeSectionCopy { .init(language: settings.language) }
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 14) {
                Toggle(c.t("Персональные рекомендации", "Personal recommendations", "Shaxsiy tavsiyalar", "Шахсий тавсиялар"), isOn: Binding(get: { history.enabled }, set: { history.setEnabled($0) }))
                Text(c.t("Недавние действия хранятся на этом устройстве. Отключение очищает историю рекомендаций, но не удаляет бронирования.", "Recent activity stays on this device. Turning it off clears recommendation history, not bookings.", "Tarix shu qurilmada saqlanadi. O‘chirish bronlarni emas, tavsiyalar tarixini tozalaydi.", "Тарих шу қурилмада сақланади. Ўчириш бронларни эмас, тавсиялар тарихини тозалайди.")).font(.caption).foregroundStyle(.secondary)
                Button(c.t("Очистить недавние действия", "Clear recent activity", "So‘nggi harakatlarni tozalash", "Сўнгги ҳаракатларни тозалаш")) { history.clear(owner: HomePersonalizationStore.owner(account)) }.buttonStyle(IumrahSecondaryButtonStyle())
            }.padding(.top, 12)
        } label: {
            Label(c.t("Управление рекомендациями", "Manage recommendations", "Tavsiyalarni boshqarish", "Тавсияларни бошқариш"), systemImage: "slider.horizontal.3").font(.subheadline.weight(.semibold))
        }.tint(.primary).padding(16).iumrahSurface()
    }
}
