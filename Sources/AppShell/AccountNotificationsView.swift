import SwiftUI

struct AccountNotificationsView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var chrome: AppChromeStore
    @ObservedObject private var clientNotifications = ClientNotificationCenter.shared

    private enum SignalPage: String, CaseIterable, Identifiable {
        case signal
        case reminders
        case telegram
        var id: String { rawValue }
    }

    @State private var selectedPage: SignalPage = .signal
    @ObservedObject private var push = PushNotificationManager.shared
    @State private var pushTesting = false
    @State private var pushTestResult: String?
    @ObservedObject private var preferences = IumrahJourneyNotificationPreferences.shared
    @State private var categoryFilter: IumrahNotificationCategory?
    @State private var showingPreferences = false
    @State private var soundSaving = false
    @State private var soundPreviewFailed = false

    private static let isoFractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private var unreadNotifications: [ClientSystemNotification] {
        clientNotifications.inboxNotifications.filter { !$0.isRead && (categoryFilter == nil || $0.eventCategory == categoryFilter) }
    }

    private var readNotifications: [ClientSystemNotification] {
        clientNotifications.inboxNotifications.filter { $0.isRead && (categoryFilter == nil || $0.eventCategory == categoryFilter) }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                pageSwitcher

                switch selectedPage {
                case .signal:
                    signalPage
                case .reminders:
                    remindersPage
                case .telegram:
                    telegramPage
                }
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 12)
            .padding(.bottom, 44)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .background(Color.iumrahPageBackground)
        .navigationTitle(signalTitle)
        .navigationBarTitleDisplayMode(.inline)
        .iumrahInternalNavigation()
        
        .task {
            await IumrahJourneyReminderScheduler.syncDelivered()
            await clientNotifications.refresh(accountToken: account.bearerToken)
        }
    }

    private var pageSwitcher: some View {
        IumrahGlassGroup(spacing: 5) {
            HStack(spacing: 5) {
                pageSegment(
                    title: tr("Signal", "Сигнал", "Signal", "Сигнал"),
                    symbol: "bell.badge.fill",
                    page: .signal
                )
                pageSegment(
                    title: tr("Reminders", "Напоминания", "Eslatmalar", "Эслатмалар"),
                    symbol: "calendar.badge.clock",
                    page: .reminders
                )
                pageSegment(
                    title: "Telegram",
                    symbol: "paperplane.fill",
                    page: .telegram
                )
            }
        }
        .padding(5)
        .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func pageSegment(title: String, symbol: String, page: SignalPage) -> some View {
        let selected = selectedPage == page
        return Button {
            guard !selected else { return }
            IumrahHaptics.selection()
            withAnimation(.snappy(duration: 0.28)) { selectedPage = page }
        } label: {
            VStack(spacing: 3) {
                Group {
                    if page == .telegram { IumrahTelegramMark(size: 20) }
                    else {
                        Image(systemName: symbol)
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                }
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold, design: .default))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .foregroundStyle(selected ? Color.primary : Color.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 45)
            .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            .iumrahGlass(
                in: RoundedRectangle(cornerRadius: 17, style: .continuous),
                interactive: true,
                tint: selected ? Color.white.opacity(0.26) : nil,
                allowsStaticGlass: true,
                chrome: true
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var signalPage: some View {
        VStack(spacing: 22) {
            hero
            HStack {
                Menu {
                    Button("Все события") { categoryFilter = nil }
                    ForEach(IumrahNotificationCategory.allCases) { category in Button(category.title) { categoryFilter = category } }
                } label: { Text(categoryFilter?.title ?? "Все события").font(.subheadline.weight(.semibold)) }
                Spacer()
                Button("Прочитать все") {
                    let items = unreadNotifications, token = account.bearerToken, scope = clientNotifications.scopeRevision
                    Task {
                        for item in items {
                            guard clientNotifications.scopeRevision == scope else { return }
                            await clientNotifications.markOpened(item, accountToken: token)
                        }
                    }
                }.font(.subheadline).disabled(unreadNotifications.isEmpty)
            }
            Button("Настройки уведомлений") { showingPreferences.toggle() }.buttonStyle(IumrahSecondaryButtonStyle())
            if showingPreferences {
                notificationSoundCard
                notificationPreferencesCard
            }
            if account.isAuthenticated { pushDiagnosticCard }

            if unreadNotifications.isEmpty && readNotifications.isEmpty {
                emptyState
            } else {
                if !unreadNotifications.isEmpty {
                    notificationSection(
                        title: tr("New", "Новые", "Yangi", "Янги"),
                        subtitle: tr("Needs your attention", "То, что стоит посмотреть", "E’tibor berish kerak", "Эътибор бериш керак"),
                        notifications: unreadNotifications,
                        unreadSection: true
                    )
                }

                if !readNotifications.isEmpty {
                    notificationSection(
                        title: tr("Earlier", "Ранее", "Avvalgi", "Аввалги"),
                        subtitle: tr("Already opened", "Уже просмотрено", "Ko‘rib chiqilgan", "Кўриб чиқилган"),
                        notifications: readNotifications,
                        unreadSection: false
                    )
                }
            }
        }
    }

    private var notificationSoundCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(tr("Notification sound", "Звук уведомлений", "Bildirishnoma ovozi", "Билдиришнома овози"), systemImage: "speaker.wave.2")
                .font(.headline)
            Text("Фирменный звук iumrah применяется ко всем звуковым уведомлениям. Отключить звук можно в настройках iOS.")
                .font(.footnote).foregroundStyle(.secondary)
            if soundSaving { ProgressView().frame(maxWidth: .infinity) }
            if push.deviceToken != nil && clientNotifications.registeredSoundMode != IumrahNotificationSound.mode {
                Text("Звук push обновится после синхронизации устройства.").font(.caption).foregroundStyle(.secondary)
                Button("Синхронизировать звук") { Task { await syncSoundChoice() } }.disabled(soundSaving)
            }
            Button {
                Task { @MainActor in
                    soundPreviewFailed = !(await IumrahNotificationSound.preview(title: "iumrah", body: tr("Notification sound preview", "Проверка звука уведомлений", "Bildirishnoma ovozi sinovi", "Билдиришнома овози синови")))
                }
            } label: { Label(tr("Test sound", "Проверить звук", "Ovozni tekshirish", "Овозни текшириш"), systemImage: "play.circle") }
                .buttonStyle(.bordered)
            if soundPreviewFailed {
                Text(tr("Enable notification sounds in iOS settings.", "Разрешите звуки уведомлений в настройках iOS.", "iOS sozlamalarida bildirishnoma ovoziga ruxsat bering.", "iOS созламаларида билдиришнома овозига рухсат беринг."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.iumrahCard()

    }

    private var notificationPreferencesCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Персональные настройки").font(.headline)
            Text("Категории управляют карточками на главной; рейсы и аэропорт — новым серверным push, молитвы и маршрут — локальными напоминаниями. Старые каналы сохраняют собственные настройки.").font(.caption).foregroundStyle(.secondary)
            ForEach(IumrahNotificationCategory.allCases) { category in
                Toggle(category.title, isOn: Binding(get: { preferences.enabled(category) }, set: { value in
                    preferences.set(category, enabled: value)
                    Task {
                        if category == .prayer { _ = await IumrahPrayerNotifications.synchronize(state: IumrahPrayerState()) }
                        await updateJourneyPreferences()
                    }
                }))
            }
            Toggle("Тихие часы 22:00–07:00", isOn: Binding(get: { preferences.quietHours }, set: { value in
                preferences.quietHours = value
                Task { await updateJourneyPreferences() }
            }))
            Text("Для новых несрочных авиационных уведомлений и напоминаний о вылете. Срочные события сохраняются.").font(.caption).foregroundStyle(.secondary)
            NavigationLink("Напоминания о молитвах") { IumrahPrayerTimesView() }
        }.iumrahLiveInformationCard()
    }
    @MainActor private func updateJourneyPreferences() async {
        guard !bookings.journeySnapshot.presentation.isPreview else { return }
        let sessions = bookings.journeySessions(accountToken: account.bearerToken)
        let scope = clientNotifications.scopeRevision
        await IumrahJourneyReminderScheduler.synchronize(sessions, itineraries: bookings.reminderItineraries, operationalResults: bookings.travelOperationalResults)
        guard scope == clientNotifications.scopeRevision else { return }
        await IumrahJourneyNotificationSync.shared.synchronize(sessions: sessions, token: push.deviceToken, force: true)
    }

    @MainActor private func syncSoundChoice() async {
        guard !soundSaving else { return }
        soundSaving = true
        defer { soundSaving = false }
        await IumrahNotificationSound.refreshPendingCalendarSounds()
        await push.refreshAndRegisterIfAllowed()
        guard let token = push.deviceToken else { return }
        await clientNotifications.sync(deviceToken: token, accountToken: account.bearerToken, hasTrip: !bookings.sessions.isEmpty, locale: settings.language.rawValue)
        await bookings.syncPushSubscriptions(deviceToken: token, locale: settings.language.rawValue)
    }

    private var pushDiagnosticCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(tr("Push delivery", "Доставка push", "Push yetkazilishi", "Push етказилиши"), systemImage: "bell.badge")
                .font(.headline)
            Text(pushTestResult ?? tr("Test this device with Apple Push Notification service.", "Проверить доставку на это устройство через Apple APNs.", "Ushbu qurilmada pushni tekshiring.", "Ушбу қурилмада pushни текширинг."))
                .font(.footnote).foregroundStyle(.secondary)
            Button {
                Task { @MainActor in
                    guard !pushTesting, let owner = account.bearerToken else { return }
                    pushTesting = true
                    defer { pushTesting = false }
                    await push.ensureAuthorizationForClientNotifications()
                    guard push.isAuthorized else {
                        pushTestResult = tr("Notifications are disabled in iOS.", "Уведомления выключены в iOS.", "iOS bildirishnomalari o‘chirilgan.", "iOS билдиришномалари ўчирилган.")
                        return
                    }
                    for _ in 0..<20 {
                        if push.deviceToken != nil { break }
                        try? await Task.sleep(for: .milliseconds(250))
                    }
                    guard let device = push.deviceToken, owner == account.bearerToken else {
                        pushTestResult = push.lastError ?? "APNs: DEVICE_NOT_REGISTERED"
                        return
                    }
                    await clientNotifications.sync(deviceToken: device, accountToken: owner, hasTrip: !bookings.sessions.isEmpty, locale: settings.language.rawValue)
                    guard owner == account.bearerToken else { return }
                    do { pushTestResult = try await clientNotifications.testPush(accountToken: owner) }
                    catch { pushTestResult = error.localizedDescription }
                }
            } label: {
                HStack {
                    if pushTesting { ProgressView() }
                    Text(tr("Send test push", "Отправить тестовый push", "Sinov pushini yuborish", "Синов pushини юбориш"))
                }.frame(maxWidth: .infinity)
            }.buttonStyle(.bordered).disabled(pushTesting)
        }.iumrahCard()
    }

    private var remindersPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeading(
                title: tr("Next-trip reminders", "Напоминания о следующей поездке", "Keyingi safar eslatmalari", "Кейинги сафар эслатмалари"),
                body: tr(
                    "Plan your Umrah and choose exactly when iumrah should remind you as the journey gets closer.",
                    "Запланируйте Umrah и выберите, когда именно iumrah должен напоминать Вам по мере приближения поездки.",
                    "Umrani rejalashtiring va safar yaqinlashgani sari iumrah qachon eslatishini o‘zingiz belgilang.",
                    "Умрани режалаштиринг ва сафар яқинлашгани сари iumrah қачон эслатишини ўзингиз белгиланг."
                )
            )
            UmrahPlanReminderCenterView()
        }
    }

    @ViewBuilder
    private var telegramPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeading(title: telegramSignalTitle, body: telegramSignalBody)

            if let session = telegramSession {
                IumrahTelegramConnectCard(
                    session: session,
                    accountToken: account.bearerToken,
                    style: .standard
                )
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    IumrahTelegramMark(size: 58)
                    Text(tr("No booking to connect yet", "Пока нет бронирования для подключения", "Ulash uchun bron hali yo‘q", "Улаш учун брон ҳали йўқ"))
                        .font(.headline)
                    Text(tr(
                        "Create a booking first. Telegram linking will appear here automatically.",
                        "Сначала создайте бронирование. Подключение Telegram появится здесь автоматически.",
                        "Avval bron yarating. Telegram ulanishi bu yerda avtomatik paydo bo‘ladi.",
                        "Аввал брон яратинг. Telegram уланиши бу ерда автоматик пайдо бўлади."
                    ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .iumrahCard()
            }
        }
    }

    private func pageHeading(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 27, weight: .bold, design: .default))
                .tracking(-0.45)
                .fixedSize(horizontal: false, vertical: true)
            Text(body)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var telegramSession: StoredBookingSession? {
        bookings.sessions.first { !["COMPLETED", "CANCELLED"].contains($0.effectiveStatus.uppercased()) }
            ?? bookings.sessions.first
    }

    private var signalTitle: String {
        tr("iumrah Status Signal", "iumrah Status Signal", "iumrah Status Signal", "iumrah Status Signal")
    }

    private var telegramSignalTitle: String {
        tr(
            "Booking status in Telegram",
            "Получайте статус бронирования в Telegram",
            "Bron holatini Telegram’da oling",
            "Брон ҳолатини Telegram’да олинг"
        )
    }

    private var telegramSignalBody: String {
        tr(
            "Connect once and receive booking status, payment, confirmation and document updates directly in Telegram.",
            "Подключите один раз и получайте изменения статуса, оплаты, подтверждения и документов прямо в Telegram.",
            "Bir marta ulang va status, to‘lov, tasdiq hamda hujjat yangilanishlarini to‘g‘ridan-to‘g‘ri Telegram’da oling.",
            "Бир марта уланг ва статус, тўлов, тасдиқ ҳамда ҳужжат янгиланишларини тўғридан-тўғри Telegram’да олинг."
        )
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(signalTitle)
                        .font(.caption.weight(.bold))
                        .tracking(0.7)
                        .foregroundStyle(.white.opacity(0.72))

                    Text(tr(
                        "Everything important about your journey",
                        "Всё важное по вашей поездке",
                        "Safaringiz bo‘yicha barcha muhim xabarlar",
                        "Сафарингиз бўйича барча муҳим хабарлар"
                    ))
                    .font(.system(size: 29, weight: .bold, design: .default))
                    .tracking(-0.55)
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                    Text(tr(
                        "Booking changes, trip updates and reminders stay here even after a push notification disappears.",
                        "Изменения бронирования, новости поездки и напоминания остаются здесь, даже когда push уже исчез.",
                        "Bron o‘zgarishlari, safar yangiliklari va eslatmalar push yo‘qolgandan keyin ham shu yerda qoladi.",
                        "Брон ўзгаришлари, сафар янгиликлари ва эслатмалар push йўқолгандан кейин ҳам шу ерда қолади."
                    ))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .iumrahGlass(
                        in: RoundedRectangle(cornerRadius: 17, style: .continuous),
                        tint: .white.opacity(0.08),
                        allowsStaticGlass: true,
                        chrome: true
                    )
            }

            HStack(spacing: 10) {
                heroCountChip(
                    value: "\(clientNotifications.unreadCount)",
                    title: tr("new", "новых", "yangi", "янги"),
                    emphasized: clientNotifications.unreadCount > 0
                )
                heroCountChip(
                    value: "\(clientNotifications.inboxNotifications.count)",
                    title: tr("total", "всего", "jami", "жами"),
                    emphasized: false
                )
            }
        }
        .padding(22)
        .background(signalGradient, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
        }
        .shadow(color: signalBlue.opacity(0.18), radius: 22, y: 11)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            IumrahIconBadge(systemName: "bell.slash.fill", role: .notification, size: 48, symbolSize: 19, cornerRadius: 16)
            Text(tr("No notifications yet", "Пока нет уведомлений", "Hali bildirishnomalar yo‘q", "Ҳали билдиришномалар йўқ"))
                .font(.headline)
            Text(tr(
                "When iumrah sends a Signal, it will appear here and on the Home screen.",
                "Когда iumrah отправит Signal, он появится здесь и на главной странице.",
                "iumrah Signal yuborganda, u shu yerda va Asosiy sahifada ko‘rinadi.",
                "iumrah Signal юборганда, у шу ерда ва Асосий саҳифада кўринади."
            ))
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .iumrahCard()
    }

    private func notificationSection(
        title: String,
        subtitle: String,
        notifications: [ClientSystemNotification],
        unreadSection: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 24, weight: .bold, design: .default))
                        .tracking(-0.35)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(notifications.count)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(unreadSection ? signalBlue : .secondary)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background((unreadSection ? signalBlue.opacity(0.10) : Color.secondary.opacity(0.10)), in: Capsule())
            }
            .padding(.horizontal, 4)

            VStack(spacing: 12) {
                ForEach(notifications) { notification in
                    notificationRow(notification)
                }
            }
        }
    }

    private func notificationRow(_ notification: ClientSystemNotification) -> some View {
        let hiddenOnHome = clientNotifications.isDismissedFromHome(notification)
        let unread = !notification.isRead

        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(unread ? signalBlue.opacity(0.12) : Color.iumrahRaisedBackground)
                    Image(systemName: destinationIcon(notification))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(unread ? signalBlue : .secondary)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(notification.title)
                            .font(.system(size: 17, weight: unread ? .bold : .semibold, design: .default))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 6)
                        if unread {
                            Circle()
                                .fill(signalBlue)
                                .frame(width: 8, height: 8)
                                .padding(.top, 5)
                                .accessibilityHidden(true)
                        }
                    }

                    if notification.urgent == true { Text("Срочное событие").font(.caption.weight(.semibold)).foregroundStyle(.orange) }
                    Text(notification.eventCategory.title).font(.caption).foregroundStyle(.secondary)
                    Text(formattedDate(notification.sentAt ?? notification.createdAt))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(notification.body)
                .font(.subheadline)
                .foregroundStyle(unread ? Color.primary.opacity(0.78) : .secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Label(destinationTitle(notification), systemImage: "arrow.turn.down.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if hiddenOnHome {
                    Text(tr("Hidden on Home", "Скрыто на главной", "Asosiyda yashirilgan", "Асосийда яширилган"))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .background(Color.secondary.opacity(0.10), in: Capsule())
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 6)

                Button {
                    IumrahHaptics.selection()
                    if hiddenOnHome { clientNotifications.restoreToHome(notification) }
                    else { clientNotifications.dismissFromHome(notification) }
                } label: {
                    Image(systemName: hiddenOnHome ? "eye.fill" : "eye.slash.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .iumrahGlass(in: Circle(), interactive: true, chrome: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hiddenOnHome
                    ? tr("Show on Home", "Показать на главной", "Asosiyda ko‘rsatish", "Асосийда кўрсатиш")
                    : tr("Hide on Home", "Скрыть с главной", "Asosiydan yashirish", "Асосийдан яшириш"))
            }

            Button {
                open(notification)
            } label: {
                HStack(spacing: 8) {
                    Text(tr("Open", "Открыть", "Ochish", "Очиш"))
                    Spacer(minLength: 6)
                    Image(systemName: "arrow.up.right")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(unread ? Color.white : Color.primary)
                .padding(.horizontal, 15)
                .frame(height: 46)
                .background(
                    unread ? signalBlue : Color.iumrahRaisedBackground,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(
            unread ? signalBlue.opacity(0.065) : Color.iumrahCardBackground,
            in: RoundedRectangle(cornerRadius: 26, style: .continuous)
        )
        .overlay(alignment: .leading) {
            if unread {
                Capsule()
                    .fill(signalBlue)
                    .frame(width: 4)
                    .padding(.vertical, 22)
                    .padding(.leading, 1)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(unread ? signalBlue.opacity(0.18) : Color.primary.opacity(0.055), lineWidth: 1)
        }
        .shadow(color: unread ? signalBlue.opacity(0.08) : Color.black.opacity(0.03), radius: 16, y: 8)
    }

    private func heroCountChip(value: String, title: String, emphasized: Bool) -> some View {
        HStack(spacing: 6) {
            Text(value)
                .font(.headline.monospacedDigit())
            Text(title)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(.white.opacity(emphasized ? 1 : 0.78))
        .padding(.horizontal, 13)
        .frame(height: 36)
        .background(Color.white.opacity(emphasized ? 0.16 : 0.09), in: Capsule())
    }

    private var signalBlue: Color {
        Color(red: 0.35, green: 0.35, blue: 0.35)
    }

    private var signalGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.black,
                Color(white: 0.09),
                Color(white: 0.16)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func open(_ notification: ClientSystemNotification) {
        IumrahHaptics.selection()
        Task { await clientNotifications.markOpened(notification, accountToken: account.bearerToken) }
        switch notification.destination {
        case "hotels": chrome.navigate(to: .hotels)
        case "bookings": chrome.navigate(to: .booking)
        case "care", "chat":
            if let id = notification.destinationBookingID {
                guard bookings.canUseCareChat(for: id) else { return }
                chrome.openChat(bookingID: bookings.careChatKey(for: id))
            } else { chrome.navigate(to: .care) }
        case "account": chrome.navigate(to: .account)
        case "prayer": chrome.openPrayerNotificationsDestination()
        case "flights", "documents", "route":
            guard let id = notification.destinationBookingID, bookings.canOpenBookingFromPush(id: id), bookings.selectJourneyBooking(id: id) else { return }
            chrome.closeNotifications()
            if notification.destination == "flights" { chrome.navigate(to: .flights) }
            else if notification.destination == "documents" { chrome.navigate(to: .documents) }
            else { chrome.navigate(to: .booking) }
        case "booking":
            if let bookingID = notification.destinationBookingID,
               bookings.canOpenBookingFromPush(id: bookingID) {
                chrome.openBooking(id: bookingID)
            }
        default:
            chrome.navigate(to: .home)
        }
    }

    private func destinationIcon(_ notification: ClientSystemNotification) -> String {
        if notification.category != nil { return notification.eventCategory.symbol }
        switch notification.destination {
        case "hotels": return "building.2.fill"
        case "bookings", "booking": return "suitcase.fill"
        case "care": return "heart.fill"
        case "account": return "person.crop.circle.fill"
        default: return "house.fill"
        }
    }

    private func destinationTitle(_ notification: ClientSystemNotification) -> String {
        if notification.category != nil { return notification.eventCategory.title }
        switch notification.destination {
        case "hotels": return tr("Hotels", "Отели", "Mehmonxonalar", "Меҳмонхоналар")
        case "bookings": return tr("Trips", "Поездки", "Safarlar", "Сафарлар")
        case "booking": return tr("Trip details", "Детали поездки", "Safar tafsilotlari", "Сафар тафсилотлари")
        case "care": return "iumrah Care"
        case "account": return "Account"
        default: return tr("Home", "Главная", "Asosiy", "Асосий")
        }
    }

    private func formattedDate(_ value: String) -> String {
        guard let date = Self.isoFractionalFormatter.date(from: value) ?? Self.isoFormatter.date(from: value) else {
            return value
        }

        let calendar = Calendar.current
        let timeFormatter = DateFormatter()
        timeFormatter.locale = locale
        timeFormatter.timeStyle = .short
        timeFormatter.dateStyle = .none

        if calendar.isDateInToday(date) {
            return "\(tr("Today", "Сегодня", "Bugun", "Бугун")), \(timeFormatter.string(from: date))"
        }
        if calendar.isDateInYesterday(date) {
            return "\(tr("Yesterday", "Вчера", "Kecha", "Кеча")), \(timeFormatter.string(from: date))"
        }

        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "d MMM · HH:mm"
        return formatter.string(from: date)
    }

    private var locale: Locale {
        switch settings.language {
        case .turkish: return Locale(identifier: "tr_TR")
        case .arabic: return Locale(identifier: "ar_SA")
        case .indonesian, .malay, .english: return Locale(identifier: "en_US")
        case .russian: return Locale(identifier: "ru_RU")
        case .uzbek: return Locale(identifier: "uz_UZ")
        case .uzbekCyrillic: return Locale(identifier: "uz_Cyrl_UZ")
        }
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
}
