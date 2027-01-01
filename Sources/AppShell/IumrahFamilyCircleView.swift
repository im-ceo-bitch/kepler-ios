import SwiftUI
import MapKit
import CoreLocation
import AVFoundation
import UIKit
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(NearbyInteraction)
import NearbyInteraction
#endif

// Coordinates live in memory only; never persist another person's position.
private final class IumrahFamilyLocation: NSObject, ObservableObject, CLLocationManagerDelegate {
    private var manager: CLLocationManager?
    @Published private(set) var location: CLLocation?
    @Published private(set) var message: String?
    func request() {
        // Opening the invitation page alone never needs a location manager.
        if manager == nil {
            let service = CLLocationManager()
            service.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            service.delegate = self
            manager = service
        }
        guard let manager else { return }
        location = nil; message = nil
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default: message = "Разрешите геопозицию в настройках iOS."
        }
    }
    func cancel() { manager?.stopUpdatingLocation(); location = nil }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted { location = nil; message = "Доступ к геопозиции отключён." } }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { location = locations.last(where: { $0.horizontalAccuracy >= 0 && abs($0.timestamp.timeIntervalSinceNow) <= 120 }) }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { message = "Не удалось определить позицию."; location = nil }
}

struct IumrahFamilyEntryCard: View {
    static func invitationSummary(_ language: AppSettingsStore.Language) -> String {
        IumrahNavigationCopy.text(language, "Путешествие, местоположение и помощь — по приглашению.", "Travel, location and help by invitation.", "Taklif orqali safar, joylashuv va yordam.", "Таклиф орқали сафар, жойлашув ва ёрдам.", "السفر والموقع والمساعدة عبر الدعوة.", "Davetle seyahat, konum ve yardım.", "Perjalanan, lokasi, dan bantuan melalui undangan.", "Perjalanan, lokasi dan bantuan melalui jemputan.")
    }

    @EnvironmentObject private var settings: AppSettingsStore
    var body: some View {
        NavigationLink { IumrahFamilyCircleView().toolbar(.hidden, for: .tabBar) } label: {
            HStack(alignment: .top, spacing: IumrahFoundation.Space.sm) {
                Image(systemName: "person.2.fill").font(.title2)
                    .frame(width: 44, height: 44).background(Color.iumrahRaisedBackground, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                    Text(IumrahNavigationCopy.text(settings.language, "Ваши близкие", "Your loved ones", "Yaqinlaringiz", "Яқинларингиз", "أحباؤك", "Sevdikleriniz", "Orang terdekat", "Orang tersayang"))
                        .font(IumrahType.cardTitle)
                    Text(IumrahFamilyEntryCard.invitationSummary(settings.language))
                        .font(IumrahType.secondary).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .foregroundStyle(Color.primary)
            .iumrahLiveInformationCard()
        }.buttonStyle(.plain)
    }
}

struct IumrahFamilyCircleView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var locator = IumrahFamilyLocation()
    @State private var links: [IumrahFamilyLink] = []
    @State private var bookingID = ""
    @State private var target = ""
    @State private var invite = ""
    @State private var issuedCode: String?
    @State private var adult = false
    @State private var busy = false
    @State private var scopeGeneration = UUID()
    @State private var message: String?
    @State private var loaded = false
    @State private var selected: String?
    @State private var duration = 3600
    @State private var sound = false
    @State private var camera: MapCameraPosition = .automatic
    @State private var publishID: String?
    @State private var meeting = false
    @State private var player: AVAudioPlayer?
    @State private var soundRequest: IumrahFamilySignal?
    @State private var soundLink: String?
    @State private var showNearby = false
    @State private var showBluetooth = false
    @State private var shareBattery = false
    @State private var arrivalAlerts = false
    @State private var meetingConsent: Double?
    @State private var showObserver = false
    let observerSection: IumrahFamilyObserverSection?
    let embedded: Bool
    @State private var refreshID = UUID()

    init(observerSection: IumrahFamilyObserverSection? = nil, embedded: Bool = false) {
        self.observerSection = observerSection
        self.embedded = embedded
    }
    @State private var automaticID: String?
    @ObservedObject private var push = PushNotificationManager.shared
    @ObservedObject private var background = IumrahFamilyLocationSession.shared
    #if IUMRAH_LOCATION_PUSH_ENABLED && os(iOS) && !targetEnvironment(macCatalyst)
    @ObservedObject private var locationPush = IumrahFamilyLocationPushEnrollment.shared
    #endif
    @State private var familyPushEnabled = false
    private var trips: [StoredBookingSession] { bookings.journeySessions(accountToken: account.bearerToken).filter { IumrahFamilyPolicy.active($0.effectiveStatus.uppercased()) } }
    private var current: IumrahFamilyLink? { links.first { $0.id == selected } }
    private var scope: String? { account.isAuthenticated && !bookings.journeySnapshot.presentation.isPreview ? account.bearerToken : nil }
    private var language: AppSettingsStore.Language { settings.language }

    @ViewBuilder private var accessPanel: some View {
        if bookings.journeySnapshot.presentation.isPreview {
            Text(IumrahNavigationCopy.text(language, "Выйдите из режима просмотра, чтобы открыть данные близких.",
                "Leave preview to access your loved ones’ data.", "Yaqinlaringiz ma’lumotlarini ko‘rish uchun namoyishdan chiqing.",
                "Яқинларингиз маълумотларини кўриш учун намойишдан чиқинг.", "غادر المعاينة لعرض بيانات أحبائك.",
                "Yakınlarınızın bilgileri için önizlemeden çıkın.", "Keluar dari pratinjau untuk melihat data orang terdekat.",
                "Keluar daripada pratonton untuk melihat data orang tersayang.")).iumrahLiveInformationCard()
        } else if scope == nil {
            VStack(alignment: .leading, spacing: 14) {
                Text(IumrahNavigationCopy.text(language, "Чтобы принять приглашение, войдите в аккаунт. Бронирование не требуется.",
                    "Sign in to accept an invitation. No booking is required.", "Taklifni qabul qilish uchun kiring. Bron shart emas.",
                    "Таклифни қабул қилиш учун киринг. Брон шарт эмас.", "سجّل الدخول لقبول الدعوة. لا يلزم الحجز.",
                    "Daveti kabul etmek için giriş yapın. Rezervasyon gerekmez.", "Masuk untuk menerima undangan. Tidak perlu pemesanan.",
                    "Log masuk untuk menerima jemputan. Tempahan tidak diperlukan."))
                Button(IumrahNavigationCopy.text(language, "Войти в аккаунт", "Sign in", "Hisobga kirish", "Ҳисобга кириш",
                    "تسجيل الدخول", "Giriş yap", "Masuk", "Log masuk")) {
                    if !embedded { dismiss() }
                    chrome.navigate(to: .account)
                }.buttonStyle(IumrahPrimaryButtonStyle())
            }.iumrahLiveInformationCard()
        }
    }

    private var unavailable: some View {
        Text(IumrahNavigationCopy.text(language, "Приглашения и обмен геопозицией пока недоступны.",
            "Invitations and location sharing are currently unavailable.", "Taklif va joylashuvni ulashish hozircha mavjud emas.",
            "Таклиф ва жойлашувни улашиш ҳозирча мавжуд эмас.", "الدعوات ومشاركة الموقع غير متاحة حاليًا.",
            "Davetler ve konum paylaşımı şu anda kullanılamıyor.", "Undangan dan berbagi lokasi belum tersedia.",
            "Jemputan dan perkongsian lokasi belum tersedia.")).iumrahLiveInformationCard()
    }

    private var familyContent: some View {
        VStack(alignment: .leading, spacing: IumrahDesign.pagePadding) {
            Text(observerSection == .locator ? "Локатор" : IumrahNavigationCopy.text(language,
                "Ваши близкие", "Your loved ones", "Yaqinlaringiz", "Яқинларингиз", "أحباؤك", "Sevdikleriniz",
                "Orang terdekat", "Orang tersayang")).font(IumrahType.sectionTitle)
            Text(IumrahFamilyEntryCard.invitationSummary(language)).foregroundStyle(.secondary)
            if scope == nil {
                accessPanel
            } else {
                if let id = account.iumrahID { Text(verbatim: "iumrah ID · " + id).font(.subheadline.monospacedDigit()) }
                if observerSection == nil {
                    Button(IumrahNavigationCopy.text(language, "Открыть режим наблюдателя", "Open observer mode",
                        "Kuzatuvchi rejimini ochish", "Кузатувчи режимини очиш", "فتح وضع المتابعة", "İzleyici modunu aç",
                        "Buka mode pengamat", "Buka mod pemerhati")) { showObserver = true }.buttonStyle(IumrahPrimaryButtonStyle())
                }
            }
            if !IumrahClientReleasePolicy.familyEnabled {
                unavailable
            } else if scope != nil {
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary).iumrahLiveInformationCard() }
                if let warning = background.message { Text(warning).font(.caption).foregroundStyle(.secondary) }
                if let error = locator.message { Text(error).font(.caption).foregroundStyle(.secondary) }
                if !loaded && busy { IumrahDiscoveryStatus(kind: .loading, title: "Загружаем семейные сведения") }
                if loaded && links.isEmpty { IumrahDiscoveryStatus(kind: .empty, title: "Нет подключённых близких", symbol: "person.2") }
                ForEach(links) { link in
                    Button { if selected != link.id { shareBattery = false; arrivalAlerts = false; meetingConsent = nil; automaticID = nil; publishID = nil; locator.cancel() }; selected = link.id; camera = .automatic; player?.stop() } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(link.isOwner ? "Вы делитесь с № \(link.otherID)" : "Близкий № \(link.otherID)").font(.headline)
                            Text(link.accepted ? (IumrahJourneyBookingStatus(link.trip.status).phase?.title ?? "Статус уточняется") : "Ожидает принятия приглашения").font(.subheadline)
                            if let route = link.trip.route { Text(route.origin + " → " + route.destination).font(.caption).foregroundStyle(.secondary) }
                        }.frame(maxWidth: .infinity, alignment: .leading).iumrahLiveInformationCard(selected: selected == link.id)
                    }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected == link.id ? .isSelected : [])
                }
                if let current { relationship(current) }
                if observerSection != .locator && observerSection != .overview { invitationPanel }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Семейные уведомления").font(.headline)
                    Text("Запросы помощи, контрольные отметки, изменения статуса, запросы позиции и звука. Системная доставка зависит от APNs.").font(.caption).foregroundStyle(.secondary)
                    Button("Разрешить семейные push на 7 дней") { Task { await enablePush() } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy)
                    Button("Отключить семейные push") { if let device = push.deviceToken { Task { await command(.init(action: "stopDevice", deviceToken: device)); familyPushEnabled = false } } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy || push.deviceToken == nil)
                    if familyPushEnabled { Text("Регистрация подтверждена сервером.").font(.caption) }
                }.iumrahLiveInformationCard()
                Button("Обновить сведения") { Task { await refresh() } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy)
                Text("Сервис не заменяет экстренные службы. Позиция может быть недоступна, особенно в помещении или при отсутствии сети.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, IumrahDesign.pagePadding)
        .padding(.top, embedded ? 0 : IumrahDesign.pagePadding)
        .padding(.bottom, IumrahDesign.pagePadding)
    }

    var body: some View {
        Group {
            if embedded {
                familyContent
                    .tripServiceRefresh(.lovedOnes, id: refreshID,
                                        enabled: scope != nil && scenePhase == .active && IumrahClientReleasePolicy.familyEnabled,
                                        action: refresh)
            } else {
                ScrollView { familyContent }
                    .background(Color.iumrahPageBackground)
                    .navigationTitle(IumrahNavigationCopy.family(language))
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
        .task(id: "\(scope ?? "")|\(scenePhase == .active)") {
            reset(); guard IumrahClientReleasePolicy.familyEnabled, scope != nil, scenePhase == .active else { return }
            while !Task.isCancelled {
                await refresh()
                guard !embedded || !links.isEmpty else { return }
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
            }
        }
        .task(id: automaticID) {
            guard let id = automaticID else { return }
            while !Task.isCancelled && automaticID == id && scenePhase == .active && scope != nil {
                if links.first(where: { $0.id == id })?.mySharing() != true { automaticID = nil; break }
                if !busy && publishID == nil && background.activeID == nil { publishID = id; meeting = false; locator.request() }
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .onChange(of: scope) { _, _ in reset() }
        .onChange(of: scenePhase) { _, value in if value != .active { reset() } }
        .onDisappear { reset() }
        .onChange(of: locator.message) { _, value in if value != nil { publishID = nil; meeting = false } }
        .onChange(of: locator.location) { _, value in
            guard let value, let id = publishID, scenePhase == .active else { return }
            let isMeeting = meeting; publishID = nil; meeting = false
            Task { await command(.init(action: isMeeting ? "meeting" : "position", id: id, latitude: value.coordinate.latitude, longitude: value.coordinate.longitude, accuracy: value.horizontalAccuracy, observed: value.timestamp.timeIntervalSince1970 * 1000, battery: !isMeeting && shareBattery ? IumrahFamilyBatteryReading.percent() : nil, arrivalAlerts: !isMeeting && arrivalAlerts, meetingObserved: !isMeeting && arrivalAlerts ? meetingConsent : nil)) }
        }
        .fullScreenCover(isPresented: $showObserver) { IumrahFamilyObserverWorkspace() }
        .sheet(isPresented: $showBluetooth) {
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreBluetooth)
            if let current, let token = scope { NavigationStack { IumrahFamilyBluetoothView(linkID: current.id, token: token) }.id(current.id) }
            #else
            Text("Bluetooth-поиск недоступен на этом устройстве.").padding()
            #endif
        }
        .sheet(isPresented: $showNearby) {
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(NearbyInteraction)
            if let current, let token = scope { NavigationStack { IumrahFamilyNearbyView(linkID: current.id, token: token) }.id(current.id) }
            #else
            Text("Точный поиск на этом устройстве недоступен.").padding()
            #endif
        }
    }
    private var invitationPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Подключить близкого").font(.headline)
            Toggle("Подтверждаю, что мне исполнилось 18 лет", isOn: $adult)
            Text("Приглашение не даёт права на координаты. Их нужно разрешить отдельно.").font(.caption).foregroundStyle(.secondary)
            if !trips.isEmpty {
                Picker("Поездка", selection: $bookingID) {
                    Text("Выберите поездку").tag("")
                    ForEach(trips) { trip in Text(trip.displayBookingNumber + " · " + trip.booking.input.startDate).tag(trip.id) }
                }
                TextField("Восьмизначный ID близкого", text: $target).keyboardType(.numberPad).iumrahField()
                Button("Создать приглашение") { Task { await command(.init(action: "invite", bookingID: bookingID, targetID: target, adultConsent: adult)) } }.buttonStyle(IumrahPrimaryButtonStyle()).disabled(busy || !adult || !IumrahFamilyPolicy.target(target) || !trips.contains { $0.id == bookingID })
                if let issuedCode {
                    Text("Код действует 24 часа и только для выбранного аккаунта.").font(.caption)
                    ShareLink(item: issuedCode) { Text("Поделиться кодом") }.buttonStyle(IumrahSecondaryButtonStyle())
                }
            }
            TextField("Код приглашения", text: $invite).textInputAutocapitalization(.never).autocorrectionDisabled().iumrahField()
            Button("Принять приглашение") { Task { await command(.init(action: "accept", code: invite.trimmingCharacters(in: .whitespacesAndNewlines), adultConsent: adult)) } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy || !adult || !IumrahFamilyPolicy.invite(invite.trimmingCharacters(in: .whitespacesAndNewlines)))
        }.iumrahLiveInformationCard()
    }
    private func relationship(_ link: IumrahFamilyLink) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Путешествие близкого").font(.title2.bold())
            Text(IumrahJourneyBookingStatus(link.trip.status).phase?.title ?? "Статус уточняется").font(.headline)
            if let start = link.trip.startDate, let end = link.trip.endDate { Text(start + " — " + end).font(.subheadline) }
            if let updated = link.trip.updatedAt { Text("Обновление статуса: " + updated).font(.caption).foregroundStyle(.secondary) }
            if let flights = link.trip.flights, !flights.isEmpty {
                Text("Ближайшие перелёты").font(.headline)
                ForEach(Array(flights.enumerated()), id: \.offset) { _, flight in
                    Text(flight.number + " · " + flight.origin + " → " + flight.destination).font(.subheadline.bold())
                    Text(Date(timeIntervalSince1970: flight.departure / 1000).formatted(date: .abbreviated, time: .shortened)).font(.caption)
                    if let observed = flight.observed, Date().timeIntervalSince1970 * 1000 - observed < 900000, let status = flight.status {
                        Text(IumrahFlightIntelligencePolicy.status(status)).font(.caption)
                    } else { Text("Плановое расписание · оперативные данные недоступны").font(.caption).foregroundStyle(.secondary) }
                }
            }
            if observerSection != .overview && link.accepted && IumrahFamilyPolicy.active(link.trip.status) {
                TimelineView(.periodic(from: .now, by: 15)) { t in
                    let position = link.visiblePosition(now: t.date), place = link.visibleMeeting(now: t.date)
                    if position != nil || place != nil {
                        Map(position: $camera) {
                            if let position { Marker(position.recent(now: t.date) ? "Последняя позиция" : "Устаревшая позиция", coordinate: coord(position)); if let accuracy = position.accuracy { MapCircle(center: coord(position), radius: accuracy).foregroundStyle(Color.blue.opacity(0.13)) } }
                            if let place { Marker("Место встречи", coordinate: coord(place)) }
                        }.frame(height: 280).clipShape(RoundedRectangle(cornerRadius: 20))
                        if let position {
                            Text("Получено: " + position.date.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                            if let battery = link.visibleBattery(now: t.date) {
                                Label("Заряд при обновлении: \(battery.percent)%", systemImage: "battery.100").font(.caption)
                            }
                            if let accuracy = position.accuracy { Text("Точность около \(Int(accuracy)) м").font(.caption) }
                            Button("Маршрут к последней позиции") { MKMapItem(placemark: MKPlacemark(coordinate: coord(position))).openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking]) }.buttonStyle(IumrahSecondaryButtonStyle())
                        }
                    } else { Text("Нет разрешённой актуальной позиции.").font(.footnote).foregroundStyle(.secondary) }
                }
                Group {
                    if let arrival = link.visibleArrival() {
                        Text("Близкий обнаружен в зоне встречи (100 м) · " + Date(timeIntervalSince1970: arrival.at / 1000).formatted(date: .omitted, time: .shortened)).font(.caption)
                    }
                    if link.mySharing() {
                        Toggle("Передавать заряд вместе с позицией", isOn: $shareBattery).disabled(background.activeID != nil)
                        Toggle("Сообщать о попадании в зону встречи", isOn: $arrivalAlerts).disabled(background.activeID != nil || link.visibleMeeting() == nil)
                            .onChange(of: arrivalAlerts) { _, value in meetingConsent = value ? link.visibleMeeting()?.observed : nil }
                        Text("Автоотметка зоны встречи работает только при разрешённой передаче свежей точной позиции. Не гарантирует физическую встречу.").font(.caption).foregroundStyle(.secondary)
                        Text("Обмен разрешён до " + Date(timeIntervalSince1970: link.myShareUntil / 1000).formatted(date: .abbreviated, time: .shortened)).font(.caption)
                        Button("Передать мою позицию") { publishID = link.id; meeting = false; locator.request() }.buttonStyle(IumrahPrimaryButtonStyle()).disabled(busy || background.activeID != nil)
                        Button(automaticID == link.id ? "Приостановить автообновление" : "Обновлять позицию, пока открыт локатор") {
                            if automaticID == link.id { automaticID = nil; publishID = nil; locator.cancel() } else { automaticID = link.id }
                        }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(background.activeID != nil)
                        #if os(iOS) && !targetEnvironment(macCatalyst)
                        Button(background.activeID == link.id ? "Остановить фоновое обновление" : "Передавать позицию в фоне до 1 часа") {
                            if background.activeID == link.id { background.stop() }
                            else if let token = scope { automaticID = nil; publishID = nil; locator.cancel(); background.start(link: link, token: token, shareBattery: shareBattery, arrivalAlerts: arrivalAlerts) }
                        }.buttonStyle(IumrahSecondaryButtonStyle())
                        #endif
                        #if IUMRAH_LOCATION_PUSH_ENABLED && os(iOS) && !targetEnvironment(macCatalyst)
                        Button(locationPush.activeLink == link.id || link.myLocationPushAvailable == true ? "Отключить удалённые запросы" : "Разрешить удалённые запросы позиции на 1 час") {
                            if locationPush.activeLink == link.id || link.myLocationPushAvailable == true { locationPush.stop(); Task { await command(.init(action: "stopLocationDevice", id: link.id)) } }
                            else if let token = scope { locationPush.start(link: link, token: token) }
                        }.buttonStyle(IumrahSecondaryButtonStyle())
                        if let message = locationPush.message { Text(message).font(.caption) }
                        #endif
                        Button("Прекратить обмен") { if background.activeID == link.id { background.stop() }; Task { await command(.init(action: "stop", id: link.id)) } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy)
                    } else {
                        Picker("Разрешить обмен на", selection: $duration) { Text("1 час").tag(3600); Text("24 часа").tag(86400) }.pickerStyle(.segmented)
                        Toggle("Разрешить запрос звука", isOn: $sound)
                        Button("Разрешить выбранному близкому") { Task { await command(.init(action: "share", id: link.id, duration: duration, sound: sound)) } }.buttonStyle(IumrahPrimaryButtonStyle()).disabled(busy)
                    }
                    ForEach([("arrived", "Я на месте"), ("safe", "Со мной всё хорошо"), ("help", "Запросить помощь")], id: \.0) { kind, title in
                        Button(title) { Task { await command(.init(action: "signal", id: link.id, kind: kind)) } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy)
                    }
                    if let request = soundRequest, soundLink == link.id, link.mySharing(), link.mySound {
                        Text("Близкий просит подать звук.").font(.headline)
                        Button("Подать фирменный звук") { Task { await playSound(link: link, signal: request) } }.buttonStyle(IumrahPrimaryButtonStyle())
                        Button("Остановить звук") { player?.stop() }.buttonStyle(IumrahSecondaryButtonStyle())
                    }
                }
                Group {
                    if let signal = link.signal, signal.kind != "sound" {
                        Text(signal.kind == "help" ? "Близкий просит помощи" : signal.kind == "arrived" ? "Близкий сообщил: я на месте" : signal.kind == "location" ? "Близкий просит обновить вашу позицию" : "Близкий сообщил: всё хорошо").font(.headline)
                    }
                    if link.sharing() && link.locationPushAvailable == true {
                        Button("Запросить позицию через Location Push") { Task { await command(.init(action: "queryLocation", id: link.id)) } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy)
                        Text("Запрос не гарантирует получение координат.").font(.caption).foregroundStyle(.secondary)
                    }
                    if link.sharing() { Button("Запросить актуальную позицию") { Task { await command(.init(action: "signal", id: link.id, kind: "location")) } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy) }
                    if link.sharing() && link.sound { Button("Запросить звуковой сигнал") { Task { await command(.init(action: "signal", id: link.id, kind: "sound")) } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy) }
                }
                if link.sharing() && link.mySharing() {
                    Button("Точный поиск поблизости") { showNearby = true }.buttonStyle(IumrahSecondaryButtonStyle())
                    Button("Bluetooth-поиск поблизости") { showBluetooth = true }.buttonStyle(IumrahSecondaryButtonStyle())
                }
                Button("Назначить мою текущую позицию местом встречи") { publishID = link.id; meeting = true; locator.request() }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy)
                Text("Позиция передаётся только после явного разрешения. Фоновый сеанс ограничен одним часом; iOS может остановить его, а после выключения телефона или принудительного закрытия приложения новые позиции не гарантируются.").font(.caption).foregroundStyle(.secondary)
            }
            if observerSection != .overview { Button("Отозвать доступ и удалить связь", role: .destructive) { if background.activeID == link.id { background.stop() }; Task { await command(.init(action: "revoke", id: link.id)) } }.buttonStyle(IumrahSecondaryButtonStyle()).disabled(busy) }
        }.iumrahLiveInformationCard()
    }
    private func coord(_ p: IumrahFamilyPosition) -> CLLocationCoordinate2D { .init(latitude: p.latitude, longitude: p.longitude) }
    private func reset() { scopeGeneration = UUID(); busy = false; automaticID = nil; familyPushEnabled = false; links = []; loaded = false; selected = nil; issuedCode = nil; invite = ""; target = ""; bookingID = ""; adult = false; sound = false; duration = 3600; publishID = nil; meeting = false; locator.cancel(); player?.stop(); player = nil; soundRequest = nil; soundLink = nil; showNearby = false; showBluetooth = false; shareBattery = false; arrivalAlerts = false; meetingConsent = nil; message = nil }
    @MainActor private func refresh() async {
        guard IumrahClientReleasePolicy.familyEnabled else { return }
        guard let token = scope, scenePhase == .active, !busy else { return }
        let generation = scopeGeneration
        busy = true; defer { if generation == scopeGeneration { busy = false } }
        do {
            let fresh = try await IumrahFamilyService.list(token: token)
            guard generation == scopeGeneration, IumrahFamilyPolicy.mayDisplay(token, current: scope, active: scenePhase == .active), !Task.isCancelled else { return }
            links = fresh; loaded = true; message = nil
            if selected == nil && observerSection == .overview { selected = fresh.first(where: { $0.accepted })?.id }
            if arrivalAlerts && current?.visibleMeeting()?.observed != meetingConsent { arrivalAlerts = false; meetingConsent = nil }
            #if IUMRAH_LOCATION_PUSH_ENABLED && os(iOS) && !targetEnvironment(macCatalyst)
            if let id = locationPush.activeLink, !fresh.contains(where: { $0.id == id && $0.mySharing() }) { locationPush.stop() }
            #endif
            if let id = background.activeID, !fresh.contains(where: { $0.id == id && $0.mySharing() }) { background.stop() }
            if let selected, !fresh.contains(where: { $0.id == selected }) { self.selected = nil; showNearby = false; showBluetooth = false }
            if let current, !(current.sharing() && current.mySharing()) { showNearby = false; showBluetooth = false }; if current?.mySharing() != true { player?.stop() }; if let id = automaticID, !fresh.contains(where: { $0.id == id && $0.mySharing() }) { automaticID = nil; publishID = nil; locator.cancel() }
            let incoming = fresh.first(where: { $0.mySharing() && $0.mySound && $0.signal?.kind == "sound" })
            soundRequest = incoming?.signal; soundLink = incoming?.id
        } catch { if generation == scopeGeneration && token == scope && !Task.isCancelled { background.stop(); links = []; selected = nil; loaded = false; automaticID = nil; publishID = nil; locator.cancel(); showNearby = false; showBluetooth = false; player?.stop(); soundRequest = nil; soundLink = nil; message = "Семейный сервис недоступен. Частные координаты скрыты." } }
    }
    @MainActor private func command(_ command: IumrahFamilyCommand) async {
        guard let token = scope, scenePhase == .active, !busy else { return }
        let generation = scopeGeneration
        busy = true
        do {
            let result = try await IumrahFamilyService.send(command, token: token)
            guard generation == scopeGeneration, token == scope, scenePhase == .active, !Task.isCancelled else { if generation == scopeGeneration { busy = false }; return }
            if let code = result.code, IumrahFamilyPolicy.invite(code) { issuedCode = code }
            if command.action == "accept" { invite = "" }
            #if IUMRAH_LOCATION_PUSH_ENABLED && os(iOS) && !targetEnvironment(macCatalyst)
            if (command.action == "stop" || command.action == "revoke") && locationPush.activeLink == command.id { locationPush.stop() }
            #endif
            if command.action == "queryLocation" { message = "Запрос принят APNs. Ожидайте доступную позицию." }
            if command.action == "stop" || command.action == "revoke" { automaticID = nil; publishID = nil; locator.cancel(); links = []; selected = nil; player?.stop(); showNearby = false; showBluetooth = false; shareBattery = false; arrivalAlerts = false }
            busy = false; await refresh()
        } catch { if generation == scopeGeneration { busy = false }; if generation == scopeGeneration && token == scope { automaticID = nil; publishID = nil; locator.cancel(); links = []; selected = nil; player?.stop(); soundRequest = nil; soundLink = nil; message = "Не удалось подтвердить действие. Проверьте соединение и доступ. При отзыве без сети серверное разрешение может действовать до истечения срока." } }
    }
    @MainActor private func enablePush() async {
        guard let token = scope else { return }
        await push.ensureAuthorizationForClientNotifications()
        guard token == scope, scenePhase == .active, push.isAuthorized, let device = push.deviceToken else { message = "Разрешите уведомления в iOS и повторите после регистрации устройства."; return }
        do { _ = try await IumrahFamilyService.send(.init(action: "device", deviceToken: device), token: token); if token == scope && scenePhase == .active { familyPushEnabled = true } }
        catch { if token == scope { message = "Серверная доставка семейных push пока недоступна." } }
    }
    @MainActor private func playSound(link: IumrahFamilyLink, signal: IumrahFamilySignal) async {
        guard let token = scope, scenePhase == .active, !busy, link.mySharing(), link.mySound, let url = Bundle.main.url(forResource: "iumrah-notification", withExtension: "wav") else { return }
        busy = true; defer { busy = false }
        do {
            _ = try await IumrahFamilyService.send(.init(action: "ackSound", id: link.id, signalID: signal.id), token: token)
            guard token == scope, scenePhase == .active, current?.id == link.id, !Task.isCancelled else { return }
            soundRequest = nil; soundLink = nil
            let audio = try AVAudioPlayer(contentsOf: url); audio.numberOfLoops = 4; player = audio; audio.play()
        } catch { message = "Не удалось подтвердить запрос звука." }
    }
}

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(NearbyInteraction)
private final class IumrahFamilyNearbySession: NSObject, ObservableObject, NISessionDelegate {
    private var session: NISession?
    private var runningPeer: String?
    var connected: Bool { runningPeer != nil }
    @Published var distance: Float?
    @Published var direction: SIMD3<Float>?
    @Published var message = "Откройте точный поиск на обоих iPhone."
    func start() -> String? {
        guard NISession.deviceCapabilities.supportsPreciseDistanceMeasurement else { message = "Точный поиск недоступен на устройстве или в этом регионе."; return nil }
        let value = NISession(); value.delegate = self; session = value
        guard let token = value.discoveryToken, let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true) else { return nil }; return data.base64EncodedString()
    }
    func connect(_ peer: String) {
        guard runningPeer != peer, let data = Data(base64Encoded: peer), data.count <= 9000, let remote = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NIDiscoveryToken.self, from: data), let session else { return }
        runningPeer = peer; session.run(NINearbyPeerConfiguration(peerToken: remote)); message = "Ищем совместимое устройство поблизости."
    }
    func clear() { distance = nil; direction = nil }
    func stop() { session?.invalidate(); session = nil; runningPeer = nil; clear() }
    func session(_ session: NISession, didUpdate nearbyObjects: [NINearbyObject]) { guard session === self.session else { return }; distance = nearbyObjects.first?.distance; direction = nearbyObjects.first?.direction }
    func session(_ session: NISession, didRemove nearbyObjects: [NINearbyObject], reason: NINearbyObject.RemovalReason) { guard session === self.session else { return }; clear(); message = "Сигнал потерян. Проверьте расстояние и разрешения."; runningPeer = nil }
    func sessionWasSuspended(_ session: NISession) { guard session === self.session else { return }; clear(); message = "Поиск приостановлен." }
    func sessionSuspensionEnded(_ session: NISession) { guard session === self.session else { return }; runningPeer = nil }
    func session(_ session: NISession, didInvalidateWith error: Error) { guard session === self.session else { return }; clear(); message = "Точный поиск недоступен. Используйте карту."; self.session = nil; runningPeer = nil }
}
private struct IumrahFamilyNearbyView: View {
    let linkID: String
    let token: String
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.scenePhase) private var phase
    @StateObject private var nearby = IumrahFamilyNearbySession()
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "location.north.circle").font(.system(size: 110, weight: .thin)).rotationEffect(.radians(nearby.direction.map { Double(atan2($0.x, $0.z * -1)) } ?? 0)).opacity(nearby.direction == nil ? 0.3 : 1)
            if let d = nearby.distance, d.isFinite, d >= 0 { Text(String(format: "%.1f м", d)).font(.system(size: 48, weight: .bold, design: .default)) } else { Text("Расстояние не определено").font(.headline) }
            Text(nearby.message).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if nearby.direction == nil { Text("Направление недоступно").font(.caption) }
            Text("Оба человека должны открыть поиск и оставаться рядом. UWB зависит от модели, региона и разрешений.").font(.footnote).multilineTextAlignment(.center)
        }.padding(24).navigationTitle("Поиск поблизости")
        .task(id: phase == .active && account.bearerToken == token) {
            guard phase == .active, account.bearerToken == token, let own = nearby.start() else { return }
            defer { nearby.stop() }
            while !Task.isCancelled && account.bearerToken == token && phase == .active {
                do {
                    _ = try await IumrahFamilyService.send(.init(action: "peer", id: linkID, peer: own), token: token)
                    let links = try await IumrahFamilyService.list(token: token)
                    guard !Task.isCancelled, account.bearerToken == token, phase == .active, let link = links.first(where: { $0.id == linkID }), link.sharing(), link.mySharing() else { break }
                    if let peer = link.peer { nearby.connect(peer) } else if nearby.connected { nearby.stop(); break }
                } catch { nearby.message = "Не удалось подтвердить разрешение поиска."; break }
                try? await Task.sleep(for: .seconds(5))
            }
            _ = try? await IumrahFamilyService.send(.init(action: "endPeer", id: linkID, peer: own), token: token)
        }
        .onDisappear { nearby.stop() }
        .onChange(of: phase) { _, value in if value != .active { nearby.stop() } }
    }
}
#endif

struct IumrahFamilyTrackingIndicator: View {
    @ObservedObject private var tracking = IumrahFamilyLocationSession.shared
    var body: some View {
        if tracking.activeID != nil {
            Button("Остановить фоновый обмен геопозицией") { tracking.stop() }.buttonStyle(IumrahSecondaryButtonStyle())
        }
    }
}
