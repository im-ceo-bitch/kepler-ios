import SwiftUI

extension IumrahCareContacts {
    static let shared = IumrahCareContacts(supportPhone: IumrahQuickActionCenter.shared.supportPhoneNumber) {
        guard let profile = try await ChatService().loadCareProfile() else { return nil }
        return Channels(phone: profile.phoneUZ, telegram: profile.telegram, whatsApp: profile.whatsapp)
    }
}

struct CareHomeView: View {
    @Environment(\.iumrahTabIsActive) private var activeTab
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL
    @Environment(\.iumrahAdaptiveLayout) private var adaptiveLayout
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore

    private var contacts: IumrahCareContacts { .shared }
    @State private var showDiscoveryCareRequest = false
    @State private var openedChatBookingID: String?
    @State private var lastHandledChatRoute: Int?

    private var chatAvailable: Bool { bookings.canUseCareChat }

    private func openDefaultChat() {
        guard let key = bookings.defaultCareChatKey else { return }
        openedChatBookingID = key
    }

    // An incoming route can arrive before its authorizing booking is restored.
    // Compare only the route/access state, not every field of every booking.
    private var requestedChatRevision: Int? {
        guard activeTab, !observer, chrome.currentTab == .care,
              lastHandledChatRoute != chrome.chatRouteRevision,
              let id = chrome.requestedChatBookingID, bookings.canUseCareChat(for: id) else { return nil }
        return chrome.chatRouteRevision
    }

    private var chatAccessRevoked: Bool {
        guard let key = openedChatBookingID else { return false }
        return !bookings.canUseCareChat(for: key)
    }

    private var careActions: some View {
        let language = settings.language
        let labels = [
            IumrahNavigationCopy.text(language, "Позвонить", "Call", "Qo‘ng‘iroq", "Қўнғироқ", "اتصال", "Ara", "Telepon", "Panggil"),
            "Telegram",
            IumrahNavigationCopy.text(language, "Чат", "Chat", "Chat", "Чат", "المحادثة", "Sohbet", "Obrolan", "Sembang"),
            IumrahNavigationCopy.text(language, "Консультант", "Consultant", "Maslahatchi", "Маслаҳатчи", "المستشار", "Danışman", "Konsultan", "Perunding")
        ]
        return IumrahHeaderPills(
            labels: labels,
            symbols: ["phone", "paperplane", "message", "person.crop.circle"],
            enabled: [contacts.phoneURL != nil, contacts.telegramURL != nil, chatAvailable, true]
        ) { index in
            switch index {
            case 0: openPhone()
            case 1: openTelegram()
            case 2: openDefaultChat()
            case 3: showDiscoveryCareRequest = true
            default: break
            }
        }
    }

    var body: some View {
        IumrahNativeTabPage(.support, onRefresh: { await refreshCare() },
                            helpContext: chatAvailable ? "support.active" : "support.no_booking",
                            header: { careActions }) {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.section) {
                if contacts.failed {
                    IumrahDiscoveryStatus(
                        kind: .failed, title: IumrahNavigationCopy.text(
                            settings.language, "Не удалось обновить контакты", "Couldn’t update contact details",
                            "Kontaktlar yangilanmadi", "Контактлар янгиланмади", "تعذر تحديث بيانات الاتصال",
                            "İletişim bilgileri güncellenemedi", "Kontak gagal diperbarui", "Maklumat hubungan gagal dikemas kini"
                        ), symbol: "arrow.clockwise", actionTitle: L10n.text("retry", settings.language)
                    ) {
                        Task { await contacts.load(refresh: true) }
                    }
                }
                if adaptiveLayout.isWide && !typeSize.isAccessibilitySize {
                    HStack(alignment: .top, spacing: IumrahFoundation.Space.section) {
                        careHero.frame(maxWidth: 470)
                        VStack(alignment: .leading, spacing: IumrahFoundation.Space.section) {
                            helpTopics
                            quickAnswers
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    careHero
                    helpTopics
                    quickAnswers
                }
                IumrahSloganCard()
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.bottom, IumrahFoundation.Space.section)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .navigationDestination(isPresented: $showDiscoveryCareRequest) {
            IumrahCareRequestView().toolbar(.hidden, for: .tabBar)
        }
        .navigationDestination(item: $openedChatBookingID) { key in
            if bookings.canUseCareChat(for: key) {
                BookingChatView(bookingID: key).id(key).toolbar(.hidden, for: .tabBar)
            } else {
                ContentUnavailableView(
                    tr("Chat available after booking", "Чат доступен после бронирования", "Chat brondan keyin", "Чат брондан кейин"),
                    systemImage: "message"
                )
            }
        }
        .onChange(of: account.iumrahID) { _, _ in
            // An unsent request may contain the previous user's private contacts.
            showDiscoveryCareRequest = false
        }
        .onChange(of: chatAccessRevoked) { _, revoked in
            if revoked { openedChatBookingID = nil }
        }
        .onChange(of: requestedChatRevision, initial: true) { _, revision in
            guard let revision, let id = chrome.requestedChatBookingID, bookings.canUseCareChat(for: id) else { return }
            lastHandledChatRoute = revision
            openedChatBookingID = bookings.careChatKey(for: id)
        }
        .task(id: activeTab) {
            guard activeTab || observer else { return }
            await contacts.load()
        }
    }

    // MARK: - Care hero

    private var careHero: some View {
        VStack(spacing: 0) {
            Color.clear
                .aspectRatio(1.75, contentMode: .fit)
                .overlay {
                    Image("IumrahCareTeamHero").resizable().scaledToFill().accessibilityHidden(true)
                }
                .clipped()

            VStack(alignment: .leading, spacing: IumrahFoundation.Space.section) {
                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                    Text("iumrah Care")
                        .font(IumrahType.sectionTitle)
                        .accessibilityAddTraits(.isHeader)

                    Text(tr(
                        "Help before, during and after your journey",
                        "Помощь до, во время и после поездки",
                        "Safardan oldin, davomida va undan keyin yordam",
                        "Сафардан олдин, давомида ва ундан кейин ёрдам"
                    ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }

                if chatAvailable {
                    Button(action: openDefaultChat) {
                        Text(tr("Open Care chat", "Открыть чат Care", "Care chatini ochish", "Care чатини очиш"))
                    }.buttonStyle(IumrahPrimaryButtonStyle())
                } else {
                    lockedChatNote
                    Button(tr("Request help planning", "Оставить заявку", "So‘rov qoldirish", "Сўров қолдириш")) {
                        showDiscoveryCareRequest = true
                    }.buttonStyle(IumrahPrimaryButtonStyle())
                }
            }
            .padding(IumrahDesign.cardPadding)
        }
        .iumrahSurface()
    }

    private var lockedChatNote: some View {
        HStack(alignment: .top, spacing: IumrahFoundation.Space.sm) {
            Image(systemName: "lock")
                .font(.body.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text(tr(
                "One-to-one Care chat opens automatically when you have an active booking. Until then, you can call us or write in Telegram.",
                "Личный чат с iumrah Care откроется автоматически, когда появится активное бронирование. До этого можно позвонить или написать в Telegram.",
                "iumrah Care bilan shaxsiy chat faol bron paydo bo‘lganda avtomatik ochiladi. Ungacha qo‘ng‘iroq qilishingiz yoki Telegram’da yozishingiz mumkin.",
                "iumrah Care билан шахсий чат фаол брон пайдо бўлганда автоматик очилади. Унгача қўнғироқ қилишингиз ёки Telegram’da ёзишингиз мумкин."
            ))
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Topics

    private var helpTopics: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            IumrahFoundationSectionTitle(
                title: tr("How we can help", "Чем мы можем помочь", "Nimada yordam bera olamiz", "Нимада ёрдам бера оламиз"),
                subtitle: tr(
                    "One place for the practical parts of your journey.",
                    "Один контакт для практических вопросов по вашей поездке.",
                    "Safaringizdagi amaliy savollar uchun bitta aloqa nuqtasi.",
                    "Сафарингиздаги амалий саволлар учун битта алоқа нуқтаси."
                )
            )

            VStack(spacing: 0) {
                helpTopicRow(icon: "airplane", title: tr("Flights and route", "Перелёт и маршрут", "Parvoz va yo‘nalish", "Парвоз ва йўналиш"))
                divider
                helpTopicRow(icon: "building.2", title: tr("Hotel and accommodation", "Отель и размещение", "Mehmonxona va joylashish", "Меҳмонхона ва жойлашиш"))
                divider
                helpTopicRow(icon: "car", title: tr("Transfer and services", "Трансфер и услуги", "Transfer va xizmatlar", "Трансфер ва хизматлар"))
                divider
                helpTopicRow(icon: "arrow.triangle.2.circlepath", title: tr("Booking changes", "Изменения бронирования", "Bronni o‘zgartirish", "Бронни ўзгартириш"))
            }
            .padding(.horizontal, IumrahDesign.cardPadding)
            .iumrahSurface()
        }
    }

    private func helpTopicRow(icon: String, title: String) -> some View {
        IumrahAccountRow(symbol: icon, title: title, navigates: false)
    }

    private var divider: some View { IumrahAccountDivider() }

    // MARK: - Quick answers

    private var quickAnswers: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            IumrahFoundationSectionTitle(
                title: tr("Quick answers", "Быстрые ответы", "Tezkor javoblar", "Тезкор жавоблар"),
                subtitle: tr(
                    "The essentials before you contact Care.",
                    "Самое важное до обращения в Care.",
                    "Care’ga murojaat qilishdan oldingi asosiy ma’lumotlar.",
                    "Care’га мурожаат қилишдан олдинги асосий маълумотлар."
                )
            )

            VStack(spacing: 0) {
                answerRow(
                    icon: "message",
                    title: tr("When does personal chat open?", "Когда откроется личный чат?", "Shaxsiy chat qachon ochiladi?", "Шахсий чат қачон очилади?"),
                    body: tr(
                        "It opens automatically for an active booking, so the conversation stays linked to the correct trip.",
                        "Он открывается автоматически для активного бронирования, чтобы переписка всегда была привязана к конкретной поездке.",
                        "U faol bron uchun avtomatik ochiladi, shunda yozishmalar aynan shu safarga bog‘langan bo‘ladi.",
                        "У фаол брон учун автоматик очилади, шунда ёзишмалар айнан шу сафарга боғланган бўлади."
                    )
                )
                divider
                answerRow(
                    icon: "phone",
                    title: tr("Can I ask before booking?", "Можно обратиться до бронирования?", "Brondan oldin murojaat qilsa bo‘ladimi?", "Брондан олдин мурожаат қилса бўладими?"),
                    body: tr(
                        "Yes. Call us or write in Telegram and we will help you understand the options before you create a booking.",
                        "Да. Позвоните или напишите в Telegram — поможем разобраться с вариантами ещё до создания бронирования.",
                        "Ha. Qo‘ng‘iroq qiling yoki Telegram’da yozing — bron yaratishdan oldin variantlarni tushunishga yordam beramiz.",
                        "Ҳа. Қўнғироқ қилинг ёки Telegram’da ёзинг — брон яратишдан олдин вариантларни тушунишга ёрдам берамиз."
                    )
                )
                divider
                answerRow(
                    icon: "checkmark.shield",
                    title: tr("What can Care handle?", "С чем поможет Care?", "Care nimalarda yordam beradi?", "Care нималарда ёрдам беради?"),
                    body: tr(
                        "Route, hotel, transfer, services, booking questions and practical changes connected to your journey.",
                        "Маршрут, отель, трансфер, услуги, вопросы по бронированию и практические изменения, связанные с поездкой.",
                        "Yo‘nalish, mehmonxona, transfer, xizmatlar, bron savollari va safarga bog‘liq amaliy o‘zgarishlar.",
                        "Йўналиш, меҳмонхона, трансфер, хизматлар, брон саволлари ва сафарга боғлиқ амалий ўзгаришлар."
                    )
                )
            }
            .padding(.horizontal, IumrahDesign.cardPadding)
            .iumrahSurface()
        }
    }

    private func answerRow(icon: String, title: String, body: String) -> some View {
        IumrahAccountRow(symbol: icon, title: title, detail: body, navigates: false)
    }

    // MARK: - Contact actions

    private func openPhone() {
        if let url = contacts.phoneURL { openURL(url) }
    }

    private func openTelegram() {
        if let url = contacts.telegramURL { openURL(url) }
    }

    @MainActor
    private func refreshCare() async {
        // Refresh chat eligibility only on pull. A full booking refresh would
        // also refresh hotels, submit reports and sync unrelated profile data.
        async let directory: Void = contacts.load(refresh: true)
        if !observer && (bookings.hasCareAccount || !bookings.journeyScopedSessions.isEmpty) {
            await bookings.refreshJourneyStatuses(restoringAccount: true)
        }
        await directory
    }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ cyrl: String) -> String {
        IumrahServiceLabels.text(settings.language, ru, en, uz, cyrl)
    }
}
