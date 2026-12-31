import SwiftUI

enum IumrahTelegramConnectCardStyle {
    case standard
    case compact
    case confirmation
}

struct IumrahTelegramConnectCard: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    let session: StoredBookingSession
    var accountToken: String? = nil
    var style: IumrahTelegramConnectCardStyle = .standard

    @State private var isConnecting = false
    @State private var errorMessage: String?
    @State private var openedTelegram = false
    @State private var isLinked = false
    private struct LinkScope: Equatable {
        let bookingID: String
        let headers: [String: String]
    }

    private var linkScope: LinkScope { .init(bookingID: session.id, headers: authorizationHeaders) }
    @State private var lastChecked: LinkScope?
    @State private var activeScope: LinkScope?
    @State private var checkingScope: LinkScope?
    @State private var waitingForReturn = false
    private var isCheckingLink: Bool { checkingScope == linkScope }

    private let service = TelegramBookingIntegrationService()

    var body: some View {
        Group {
            if style == .confirmation { confirmationRow }
            else { standardCard }
        }
        .task(id: linkScope) {
            if activeScope != linkScope {
                activeScope = linkScope
                lastChecked = nil
                errorMessage = nil
                isLinked = false
                openedTelegram = false
                waitingForReturn = false
                isConnecting = false
            }
            guard lastChecked != linkScope else { return }
            await refreshLinkedState()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, waitingForReturn else { return }
            waitingForReturn = false
            lastChecked = nil
            Task { await refreshLinkedState() }
        }
    }

    private var confirmationRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: "paperplane")
                    .font(.title3.weight(.medium))
                    .frame(width: 42, height: 42)
                    .background(Color.iumrahRaisedBackground, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("Telegram").font(.subheadline.weight(.semibold))
                    Text(isLinked ? connectedTitle : tr("All booking updates", "Все статусы бронирования", "Barcha bron holatlari", "Барча брон ҳолатлари"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if isCheckingLink || isConnecting {
                    ProgressView().controlSize(.small)
                } else if isLinked {
                    Image(systemName: "checkmark.circle").font(.title3)
                } else {
                    Button { Task { await connect() } } label: {
                        Text(tr("Connect", "Подключить", "Ulash", "Улаш"))
                    }
                    .buttonStyle(IumrahActionButtonStyle(appearance: .primary, fillsWidth: false, compact: true))
                }
            }
            if openedTelegram && !isLinked {
                Text(openedHint).font(.caption).foregroundStyle(.secondary)
            }
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }
        }
    }

    private var standardCard: some View {
        VStack(alignment: .leading, spacing: style == .compact ? 12 : 15) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(telegramBlue.opacity(0.12))
                    IumrahTelegramMark(size: style == .compact ? 31 : 36)
                }
                .frame(width: style == .compact ? 42 : 48, height: style == .compact ? 42 : 48)

                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(style == .compact ? .headline : IumrahType.cardTitle)
                        .foregroundStyle(Color.iumrahInk)
                    Text(bodyText)
                        .font(style == .compact ? .footnote : IumrahType.secondary)
                        .foregroundStyle(Color.iumrahMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            if openedTelegram {
                Label(openedHint, systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(IumrahIconRole.success.color)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(Color.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                Task { await connect() }
            } label: {
                HStack(spacing: 9) {
                    if isConnecting {
                        ProgressView()
                            .tint(.white)
                    } else {
                        IumrahTelegramMark(size: 21)
                    }
                    Text(isConnecting ? connectingTitle : (isLinked ? tr("Open Telegram", "Открыть Telegram", "Telegram’ni ochish", "Telegram’ни очиш") : connectTitle))
                    Spacer(minLength: 8)
                    if isLinked {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15, weight: .bold))
                    } else if !isConnecting {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .bold))
                    }
                }
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(isConnecting)
            if errorMessage != nil, let support = URL(string: "https://t.me/saudiclub966") {
                Link(destination: support) {
                    Label(tr("Open Telegram support", "Открыть поддержку в Telegram", "Telegram yordam", "Telegram ёрдам"), systemImage: "paperplane")
                        .font(.subheadline.weight(.medium))
                }
            }
        }
        .padding(IumrahDesign.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .iumrahSurface(radius: style == .compact ? IumrahDesign.compactRadius : IumrahDesign.cardRadius)
    }

    @MainActor
    private func connect() async {
        guard !isConnecting else { return }
        errorMessage = nil
        openedTelegram = false

        let headers = authorizationHeaders
        guard !headers.isEmpty else {
            errorMessage = authorizationMissingText
            IumrahHaptics.error()
            return
        }

        let scope = linkScope
        isConnecting = true
        defer { if activeScope == scope { isConnecting = false } }
        do {
            let url = try await service.createLink(
                bookingID: session.id,
                authorizationHeaders: headers,
                language: settings.language
            )
            guard !Task.isCancelled, activeScope == scope else { return }
            openedTelegram = true
            waitingForReturn = true
            IumrahHaptics.success()
            openURL(url)
        } catch {
            guard !Task.isCancelled, activeScope == scope else { return }
            errorMessage = connectErrorText
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func refreshLinkedState() async {
        let scope = linkScope
        guard activeScope == scope, !isCheckingLink, !scope.headers.isEmpty else { return }
        checkingScope = scope
        defer { if checkingScope == scope { checkingScope = nil } }
        guard let linked = try? await service.isLinked(bookingID: scope.bookingID, authorizationHeaders: scope.headers),
              !Task.isCancelled, activeScope == scope else { return }
        lastChecked = scope
        isLinked = linked
        if linked { openedTelegram = false }
    }

    private var authorizationHeaders: [String: String] {
        let trimmedBookingToken = session.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAccountToken = accountToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var headers: [String: String] = [:]
        if !trimmedBookingToken.isEmpty { headers["x-booking-token"] = trimmedBookingToken }
        if !trimmedAccountToken.isEmpty { headers["Authorization"] = "Bearer \(trimmedAccountToken)" }
        return headers
    }

    private var telegramBlue: Color { Color(red: 0.15, green: 0.64, blue: 0.91) }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ uzCy: String) -> String {
        switch settings.language {
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian, .malay, .english: return en
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return uzCy
        }
    }

    private var title: String {
        tr("Booking status in Telegram", "Статус бронирования в Telegram", "Bron holati Telegram’da", "Брон ҳолати Telegram’да")
    }

    private var bodyText: String {
        tr(
            "Connect this booking once. The iumrah bot will send status, payment, confirmation and document updates automatically.",
            "Подключите эту бронь один раз. Бот iumrah будет автоматически присылать изменения статуса, оплаты, подтверждения и документов.",
            "Bu bronni bir marta ulang. iumrah boti status, to‘lov, tasdiq va hujjatlardagi o‘zgarishlarni avtomatik yuboradi.",
            "Бу бронни бир марта уланг. iumrah боти статус, тўлов, тасдиқ ва ҳужжатлардаги ўзгаришларни автоматик юборади."
        )
    }

    private var connectTitle: String {
        tr("Connect Telegram", "Подключить Telegram", "Telegram’ni ulash", "Telegram’ни улаш")
    }

    private var connectedTitle: String {
        tr("Telegram connected", "Telegram подключен", "Telegram ulangan", "Telegram уланган")
    }

    private var connectingTitle: String {
        tr("Creating secure link…", "Создаём безопасную ссылку…", "Xavfsiz havola yaratilmoqda…", "Хавфсиз ҳавола яратилмоқда…")
    }

    private var openedHint: String {
        tr(
            "Telegram opened. Tap Start in the bot to finish linking this booking.",
            "Telegram открыт. Нажмите «Запустить» в боте, чтобы завершить привязку этой брони.",
            "Telegram ochildi. Bronni ulashni yakunlash uchun botda Start tugmasini bosing.",
            "Telegram очилди. Бронни улашни якунлаш учун ботда Start тугмасини босинг."
        )
    }

    private var authorizationMissingText: String {
        tr(
            "This restored booking has no local booking key. Sign in to your iumrah account and try again.",
            "У восстановленной брони нет локального ключа. Войдите в аккаунт iumrah и попробуйте снова.",
            "Tiklangan bronda lokal kalit yo‘q. iumrah akkauntiga kiring va qayta urinib ko‘ring.",
            "Тикланган бронда локал калит йўқ. iumrah аккаунтига киринг ва қайта уриниб кўринг."
        )
    }

    private var connectErrorText: String {
        tr(
            "Could not create the Telegram link. Try again in a moment.",
            "Не удалось создать ссылку Telegram. Попробуйте ещё раз через несколько секунд.",
            "Telegram havolasini yaratib bo‘lmadi. Bir necha soniyadan keyin qayta urinib ko‘ring.",
            "Telegram ҳаволасини яратиб бўлмади. Бир неча сониядан кейин қайта уриниб кўринг."
        )
    }
}

struct IumrahTelegramIntegrationView: View {
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore

    let preferredBookingID: String?
    @State private var selectedBookingID: String?

    init(preferredBookingID: String? = nil) {
        self.preferredBookingID = preferredBookingID
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                Image("TelegramIntegrationHero")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .iumrahSurface()

                VStack(alignment: .leading, spacing: 9) {
                    Text(pageTitle)
                        .font(IumrahType.screenTitle)
                    Text(pageBody)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 10) {
                    benefit(icon: "clock.arrow.circlepath", title: benefitStatusTitle, body: benefitStatusBody)
                    benefit(icon: "creditcard.fill", title: benefitPaymentTitle, body: benefitPaymentBody)
                    benefit(icon: "doc.text.fill", title: benefitDocsTitle, body: benefitDocsBody)
                }

                if scopedSessions.isEmpty {
                    noBookingCard
                } else {
                    if scopedSessions.count > 1 {
                        bookingPicker
                    }
                    if let session = selectedSession {
                        IumrahTelegramConnectCard(
                            session: session,
                            accountToken: account.bearerToken,
                            style: .standard
                        )
                    }
                }

                Text(securityNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 12)
            .padding(.bottom, 48)
        }
        .background(Color.iumrahPageBackground)
        .navigationTitle("Telegram")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear { chooseInitialBooking() }
        .onChange(of: scopedSessions.map(\.id)) { _, _ in chooseInitialBooking() }
    }

    private var scopedSessions: [StoredBookingSession] {
        bookings.journeySessions(accountToken: account.bearerToken)
    }

    private var selectedSession: StoredBookingSession? {
        guard let selectedBookingID else { return scopedSessions.first }
        return scopedSessions.first(where: { $0.id == selectedBookingID }) ?? scopedSessions.first
    }

    private var bookingPicker: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(bookingLabel)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            Picker(bookingLabel, selection: Binding(
                get: { selectedSession?.id ?? scopedSessions.first?.id ?? "" },
                set: { selectedBookingID = $0 }
            )) {
                ForEach(scopedSessions) { session in
                    Text("\(session.displayBookingNumber) · \(session.booking.route.originCode) → \(session.booking.route.outboundDestination)")
                        .tag(session.id)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .iumrahFieldSurface()
        }
    }

    private var noBookingCard: some View {
        HStack(alignment: .top, spacing: 12) {
            IumrahIconBadge(systemName: "suitcase.fill", role: .booking, size: 44, symbolSize: 17, cornerRadius: 15)
            VStack(alignment: .leading, spacing: 5) {
                Text(noBookingTitle)
                    .font(.headline)
                Text(noBookingBody)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .iumrahCard()
    }

    private func benefit(icon: String, title: String, body: String) -> some View {
        IumrahAccountRow(symbol: icon, title: title, detail: body, navigates: false)
            .iumrahLiveInformationCard()
    }

    private func chooseInitialBooking() {
        if let preferredBookingID, scopedSessions.contains(where: { $0.id == preferredBookingID }) {
            selectedBookingID = preferredBookingID
        } else if selectedBookingID == nil || !scopedSessions.contains(where: { $0.id == selectedBookingID }) {
            selectedBookingID = scopedSessions.first(where: { !["COMPLETED", "CANCELLED"].contains($0.effectiveStatus.uppercased()) })?.id
                ?? scopedSessions.first?.id
        }
    }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ uzCy: String) -> String {
        switch settings.language {
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian, .malay, .english: return en
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return uzCy
        }
    }

    private var pageTitle: String { tr("Your booking, now in Telegram", "Ваша бронь теперь и в Telegram", "Broningiz endi Telegram’da ham", "Бронингиз энди Telegram’да ҳам") }
    private var pageBody: String {
        tr(
            "Link a booking once and the iumrah bot will keep its live status close at hand. The bot uses the same booking state as the app.",
            "Привяжите бронь один раз — бот iumrah будет держать актуальный статус под рукой. Бот использует то же состояние бронирования, что и приложение.",
            "Bronni bir marta ulang — iumrah boti uning joriy holatini doim qo‘l ostida saqlaydi. Bot ilovadagi ayni bron holatidan foydalanadi.",
            "Бронни бир марта уланг — iumrah боти унинг жорий ҳолатини доим қўл остида сақлайди. Бот иловадаги айни брон ҳолатидан фойдаланади."
        )
    }
    private var benefitStatusTitle: String { tr("Live booking status", "Живой статус бронирования", "Jonli bron holati", "Жонли брон ҳолати") }
    private var benefitStatusBody: String { tr("Availability, confirmation, travel-ready and trip stages.", "Проверка наличия, подтверждение, готовность к поездке и этапы путешествия.", "Mavjudlik, tasdiq, safarga tayyorlik va safar bosqichlari.", "Мавжудлик, тасдиқ, сафарга тайёрлик ва сафар босқичлари.") }
    private var benefitPaymentTitle: String { tr("Payment updates", "Изменения по оплате", "To‘lov yangilanishlari", "Тўлов янгиланишлари") }
    private var benefitPaymentBody: String { tr("See when payment is expected, received or confirmed.", "Узнавайте, когда ожидается, получена или подтверждена оплата.", "To‘lov qachon kutilayotgani, qabul qilingani yoki tasdiqlanganini ko‘ring.", "Тўлов қачон кутилаётгани, қабул қилингани ёки тасдиқланганини кўринг.") }
    private var benefitDocsTitle: String { tr("Documents and readiness", "Документы и готовность", "Hujjatlar va tayyorgarlik", "Ҳужжатлар ва тайёргарлик") }
    private var benefitDocsBody: String { tr("Get notified when confirmations and travel documents are ready.", "Получайте уведомление, когда подтверждения и документы к поездке готовы.", "Tasdiqlar va safar hujjatlari tayyor bo‘lganda xabar oling.", "Тасдиқлар ва сафар ҳужжатлари тайёр бўлганда хабар олинг.") }
    private var bookingLabel: String { tr("Booking to connect", "Бронь для подключения", "Ulanadigan bron", "Уланадиган брон") }
    private var noBookingTitle: String { tr("Create a booking first", "Сначала создайте бронирование", "Avval bron yarating", "Аввал брон яратинг") }
    private var noBookingBody: String { tr("Telegram linking becomes available as soon as Hotel First, Flight First or Configurator creates a booking.", "Подключение Telegram появится сразу после создания брони через Hotel First, Flight First или Configurator.", "Telegram ulanishi Hotel First, Flight First yoki Configurator bron yaratishi bilan paydo bo‘ladi.", "Telegram уланиши Hotel First, Flight First ёки Configurator брон яратиши билан пайдо бўлади.") }
    private var securityNote: String { tr("The connection link is one-time and expires after 10 minutes. The bot receives access only to the booking you link.", "Ссылка подключения одноразовая и действует 10 минут. Бот получает доступ только к той брони, которую Вы привязываете.", "Ulash havolasi bir martalik va 10 daqiqa amal qiladi. Bot faqat siz ulagan bronga kirish oladi.", "Улаш ҳаволаси бир марталик ва 10 дақиқа амал қилади. Бот фақат сиз улаган бронга кириш олади.") }
}
