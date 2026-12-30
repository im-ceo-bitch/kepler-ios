import SwiftUI

struct CareHomeView: View {
    private let directCarePhone = "+998508898845"
    @Environment(\.openURL) private var openURL
    @Environment(\.iumrahAdaptiveLayout) private var adaptiveLayout
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore

    @State private var showHeaderChat = false
    @State private var showDiscoveryCareRequest = false
    @State private var openedChatBookingID: String?
    @State private var lastHandledChatRoute: Int?
    @State private var careProfile: IumrahPublicProfile?
    @State private var isLoadingCareProfile = false
    @AppStorage("iumrah.care.cachedPhoneSA") private var cachedPhoneSA = ""
    @AppStorage("iumrah.care.cachedPhoneUZ") private var cachedPhoneUZ = "+998 50 889 88 45"
    @AppStorage("iumrah.care.cachedTelegram") private var cachedTelegram = "@saudiclub966"

    private var chatAvailable: Bool { bookings.defaultCareChatKey != nil }

    private func openDefaultChat() {
        guard let key = bookings.defaultCareChatKey else { return }
        openedChatBookingID = key
        showHeaderChat = true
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
            symbols: ["phone.fill", "paperplane.fill", "message.fill", "person.crop.circle"],
            enabled: [!preferredPhone.isEmpty, telegramURL != nil, chatAvailable, true]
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
        IumrahRootScrollingPage(onRefresh: { await refreshCare() }, helpContext: chatAvailable ? "support.active" : "support.no_booking", scrollingRefresh: true, header: {
            careActions
        }, content: {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.section) {
                if adaptiveLayout.isWide {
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
        })
        .background(Color.iumrahPageBackground.ignoresSafeArea(edges: .bottom))
        .navigationDestination(isPresented: $showDiscoveryCareRequest) { IumrahCareRequestView().toolbar(.hidden, for: .tabBar) }
        .navigationDestination(isPresented: $showHeaderChat) {
            if let key = openedChatBookingID, bookings.canUseCareChat(for: key) {
                BookingChatView(bookingID: key).id(key).toolbar(.hidden, for: .tabBar)
            } else {
                ContentUnavailableView("Чат будет доступен после бронирования", systemImage: "message")
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: chrome.chatRouteRevision) { _, _ in openRequestedChat() }
        .onAppear { openRequestedChat() }
        .onChange(of: bookings.defaultCareChatKey) { _, _ in openRequestedChat() }
        .onChange(of: bookings.sessions) { _, _ in
            if let key = openedChatBookingID, !bookings.canUseCareChat(for: key) {
                showHeaderChat = false; openedChatBookingID = nil
            }
            openRequestedChat()
        }
        .onChange(of: showHeaderChat) { _, shown in if !shown { openedChatBookingID = nil } }
        .task {
            await refreshCare()
        }
    }

    private func openRequestedChat() {
        guard chrome.currentTab == .care, lastHandledChatRoute != chrome.chatRouteRevision, let id = chrome.requestedChatBookingID, bookings.canUseCareChat(for: id) else { return }
        openedChatBookingID = bookings.careChatKey(for: id)
        lastHandledChatRoute = chrome.chatRouteRevision
        showHeaderChat = true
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

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("iumrah Care")
                        .font(IumrahType.sectionTitle)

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
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: "lock.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(Color.iumrahPageBackground, in: Circle())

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
        .padding(.horizontal, 2)
    }

    // MARK: - Topics

    private var helpTopics: some View {
        VStack(alignment: .leading, spacing: 15) {
            sectionTitle(
                tr("How we can help", "Чем мы можем помочь", "Nimada yordam bera olamiz", "Нимада ёрдам бера оламиз"),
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
                helpTopicRow(icon: "building.2.fill", title: tr("Hotel and accommodation", "Отель и размещение", "Mehmonxona va joylashish", "Меҳмонхона ва жойлашиш"))
                divider
                helpTopicRow(icon: "car.fill", title: tr("Transfer and services", "Трансфер и услуги", "Transfer va xizmatlar", "Трансфер ва хизматлар"))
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
        VStack(alignment: .leading, spacing: 15) {
            sectionTitle(
                tr("Quick answers", "Быстрые ответы", "Tezkor javoblar", "Тезкор жавоблар"),
                subtitle: tr(
                    "The essentials before you contact Care.",
                    "Самое важное до обращения в Care.",
                    "Care’ga murojaat qilishdan oldingi asosiy ma’lumotlar.",
                    "Care’га мурожаат қилишдан олдинги асосий маълумотлар."
                )
            )

            VStack(spacing: 0) {
                answerRow(
                    icon: "message.fill",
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
                    icon: "phone.fill",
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
                    icon: "checkmark.shield.fill",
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

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        IumrahFoundationSectionTitle(title: title, subtitle: subtitle)
    }

    // MARK: - Contact actions

    private var preferredPhone: String {
        directCarePhone
    }

    private var telegramURL: URL? {
        let live = careProfile?.telegram.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cached = cachedTelegram.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = live.isEmpty ? (cached.isEmpty ? "@saudiclub966" : cached) : live

        if raw.lowercased().hasPrefix("http") {
            return URL(string: raw)
        }

        let username = raw
            .replacingOccurrences(of: "@", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        guard !username.isEmpty else { return nil }
        return URL(string: "https://t.me/\(username)")
    }

    private func openPhone() {
        let digits = preferredPhone.filter { $0.isNumber || $0 == "+" }
        guard !digits.isEmpty, let url = URL(string: "tel:\(digits)") else { return }
        openURL(url)
    }

    private func openTelegram() {
        guard let telegramURL else { return }
        openURL(telegramURL)
    }

    @MainActor
    private func refreshCare() async {
        await bookings.refreshAll()

        guard !isLoadingCareProfile else { return }
        isLoadingCareProfile = true
        defer { isLoadingCareProfile = false }

        if let profile = try? await ChatService().loadCareProfile() {
            careProfile = profile
            if !profile.phoneSA.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                cachedPhoneSA = profile.phoneSA
            }
            if !profile.phoneUZ.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                cachedPhoneUZ = profile.phoneUZ
            }
            if !profile.telegram.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                cachedTelegram = profile.telegram
            }
        }
    }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ cyrl: String) -> String {
        switch settings.language {
        case .english, .turkish, .indonesian, .malay, .arabic: return en
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return cyrl
        }
    }
}
