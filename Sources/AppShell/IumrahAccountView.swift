import AuthenticationServices
import SwiftUI
import UserNotifications
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins
import PassKit

private enum IumrahGuestAccountMode: String, CaseIterable, Identifiable {
    case register
    case signIn
    var id: String { rawValue }
}

private enum IumrahGuestAuthMethod: String, CaseIterable, Identifiable {
    case sms
    case email
    var id: String { rawValue }
}

private enum IumrahAccountTripScope: String, CaseIterable, Identifiable {
    case active
    case past
    var id: String { rawValue }
}

private enum IumrahFieldIssueTone {
    case warning
    case error

    var color: Color {
        switch self {
        case .warning: return .orange
        case .error: return .red
        }
    }
}

private struct IumrahFieldIssue {
    let message: String
    let tone: IumrahFieldIssueTone
}

struct IumrahAccountView: View {
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.iumrahTabIsActive) private var activeTab
    @AppStorage("iumrah.autoPageHelp") private var automaticPageHelp = true
    @ObservedObject private var homeHistory = HomePersonalizationStore.shared
    @State private var showClearRecentConfirmation = false
    @State private var showDeleteAccountConfirmation = false
    @State private var accountDeleteError: String?
    @State private var deletingAccount = false
    @State private var identityLinkOwner: String?
    @State private var identityLinkDate: Date?
    @ObservedObject private var clientNotifications = ClientNotificationCenter.shared
    @ObservedObject private var push = PushNotificationManager.shared

    @State private var guestAccountMode: IumrahGuestAccountMode = .signIn
    @State private var guestAuthMethod: IumrahGuestAuthMethod = .sms
    @State private var loginEmail = ""
    @State private var loginPhone = "+998"
    @State private var loginSMSCode = ""
    @State private var loginSMSChallengeID = ""
    @State private var loginEmailServerIssue: IumrahFieldIssue?
    @State private var registrationFirstName = ""
    @State private var registrationLastName = ""
    @State private var registrationEmail = ""
    @State private var registrationEmailCode = ""
    @State private var registrationEmailIssue: IumrahFieldIssue?
    @State private var loginEmailChallengeID = ""
    @State private var loginEmailCode = ""
    @State private var registrationEmailChallengeID = ""
    @State private var registrationPhone = "+998"
    @State private var registrationSMSCode = ""
    @State private var registrationSMSChallengeID = ""
    @State private var registrationPassword = ""
    @State private var registrationPasswordConfirm = ""
    @State private var isRegistering = false
    @State private var showSignOutConfirmation = false
    @State private var isLoggingIn = false
    @State private var loginError: String?
    @State private var appleNonce = ""
    @State private var isAppleSigningIn = false
    @State private var isGoogleSigningIn = false

    @State private var firstName = ""
    @State private var lastName = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var telegram = ""
    @State private var whatsapp = ""
    @State private var isSavingProfile = false
    @State private var profileMessage: String?
    @State private var profileLoadedForID: String?
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var showProfileEditor = false
    @State private var identityCardFlipped = false
    @State private var showIdentityFullscreen = false
    @State private var showLanguageSheet = false
    @State private var showIdentityUnlockSheet = false
    @State private var identityRevealProgress: CGFloat = 0
    @State private var loginScrollNonce = 0
    @State private var settingsScrollNonce = 0
    private enum DiscoveryProfileDestination: String, Identifiable { case data, family, settings, saved; var id: String { rawValue } }
    @State private var discoveryProfileDestination: DiscoveryProfileDestination?
    @State private var walletPass: PKPass?
    @State private var showWalletPassSheet = false
    @State private var isLoadingWalletPass = false
    @State private var walletAlertMessage: String?
    @State private var identityPublicURL: String?
    @State private var identityCopyMessage: String?
    var body: some View {
        ScrollViewReader { proxy in
            IumrahRootScrollingPage(onRefresh: { await refreshAccountContent() }, helpContext: account.account == nil ? "account.guest" : "account.signed_in", scrollingRefresh: true, header: {
                profileHeaderActions
            }, content: {
                LazyVStack(spacing: 16) {
                    if let profile = account.account {
                        compactAccountContent(profile)
                    } else {
                        seamlessGuestProfile
                        loginCard.id("account-login")
                        compactGuestActions
                        compactGuestSettings.id("account-settings")
                    }
                    IumrahSloganCard()
                }
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.bottom, 46)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            })
            .onChange(of: guestAccountMode) { _, _ in
                loginError = nil
                loginEmailServerIssue = nil
                resetPhoneLoginState()
                resetPhoneRegistrationState()
                registrationEmailChallengeID = ""
                registrationEmailCode = ""
                registrationEmailIssue = nil
            }
            .onChange(of: loginScrollNonce) { _, _ in
                withAnimation(.spring(response: 0.55, dampingFraction: 0.90)) {
                    proxy.scrollTo("account-login", anchor: .top)
                }
            }
            .onChange(of: settingsScrollNonce) { _, _ in
                withAnimation(.snappy) { proxy.scrollTo("account-settings", anchor: .top) }
            }
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea(edges: .bottom))
        .modifier(IumrahPerformanceHost())
        .task(id: activeTab) {
            guard activeTab else { return }
            loadProfileDraftIfNeeded(force: false)
            prepareIdentityRevealIfNeeded(account.iumrahID)
            await refreshNotificationStatus()
            // RootView owns trip restoration, push registration and synchronization.
            // Opening Account must not repeat that work.
            await refreshPublicIdentityLink()
        }
        .onChange(of: account.iumrahID) { oldValue, newValue in
            loadProfileDraftIfNeeded(force: true)
            if oldValue != newValue {
                prepareIdentityRevealIfNeeded(newValue, force: newValue != nil && oldValue != newValue)
                Task { await refreshPublicIdentityLink() }
            }
        }
        .navigationDestination(item: $discoveryProfileDestination) { destination in
            switch destination {
            case .data: if account.isAuthenticated { IumrahUserDataView() }
            case .family: IumrahFamilyCircleView()
            case .settings: IumrahAppearanceView()
            case .saved: SavedJourneysView()
            }
        }
        .sheet(isPresented: $showProfileEditor) {
            profileEditorSheet
        }
        .fullScreenCover(isPresented: $showLanguageSheet) {
            NavigationStack { IumrahLanguageSelectionSheet(currentLanguage: settings.language) }
                .environmentObject(settings)
        }
        .sheet(isPresented: $showIdentityUnlockSheet) {
            IumrahIdentityUnlockSheet(language: settings.language) {
                loginScrollNonce += 1
            }
        }
        .sheet(isPresented: $showWalletPassSheet) {
            if let walletPass {
                IumrahAddPassesView(pass: walletPass, isPresented: $showWalletPassSheet)
                    .ignoresSafeArea()
            }
        }
        .fullScreenCover(isPresented: $showIdentityFullscreen) {
            identityFullscreenView
        }
        .alert("Apple Wallet", isPresented: Binding(
            get: { walletAlertMessage != nil },
            set: { if !$0 { walletAlertMessage = nil } }
        )) {
            Button(tr("OK", "OK", "OK", "OK"), role: .cancel) {
                walletAlertMessage = nil
            }
        } message: {
            Text(walletAlertMessage ?? "")
        }
        .confirmationDialog(tr("Delete account permanently?", "Удалить аккаунт навсегда?", "Akkaunt butunlay o‘chirilsinmi?", "Аккаунт бутунлай ўчирилсинми?"), isPresented: $showDeleteAccountConfirmation, titleVisibility: .visible) {
            Button(tr("Delete account", "Удалить аккаунт", "Akkauntni o‘chirish", "Аккаунтни ўчириш"), role: .destructive) {
                Task { deletingAccount = true; defer { deletingAccount = false }; do { try await account.deleteAccount(); bookings.setAccountToken(nil); accountDeleteError = nil } catch {
                    let code = error.localizedDescription.uppercased()
                    if code.contains("ACCOUNT_HAS_TRIPS") || code.contains("ACCOUNT_HAS_FINANCIAL_HISTORY") || code.contains("ACCOUNT_SECURITY_REVIEW_REQUIRED") {
                        accountDeleteError = tr("Contact support to close your existing trips or financial and security obligations before deleting the account.", "Для удаления аккаунта с поездками или финансовыми обязательствами обратитесь в поддержку.", "Safarlar yoki moliyaviy majburiyatlar mavjud bo‘lsa, yordamga murojaat qiling.", "Сафарлар ёки молиявий мажбуриятлар мавжуд бўлса, ёрдамга мурожаат қилинг.")
                    } else { accountDeleteError = error.localizedDescription }
                } }
            }
            Button(tr("Cancel", "Отмена", "Bekor qilish", "Бекор қилиш"), role: .cancel) { }
        } message: { Text(tr("Your account access will be deleted. Existing trips must be resolved first.", "Доступ к аккаунту будет удалён. Сначала необходимо урегулировать существующие поездки.", "Akkaunt o‘chiriladi. Avval mavjud safarlarni yakunlang.", "Аккаунт ўчирилади. Аввал мавжуд сафарларни якунланг.")) }
        .confirmationDialog(
            tr("Clear recent activity?", "Очистить недавние действия?", "So‘nggi harakatlar tozalansinmi?", "Сўнгги ҳаракатлар тозалансинми?"),
            isPresented: $showClearRecentConfirmation,
            titleVisibility: .visible
        ) {
            Button(tr("Clear activity", "Очистить историю", "Tarixni tozalash", "Тарихни тозалаш"), role: .destructive) {
                homeHistory.clear(owner: HomePersonalizationStore.owner(account))
            }
            Button(tr("Cancel", "Отмена", "Bekor qilish", "Бекор қилиш"), role: .cancel) { }
        }
        .sheet(isPresented: $showSignOutConfirmation) {
            IumrahActionConfirmationSheet(
                title: tr("Sign out of iumrah?", "Выйти из iumrah?", "iumrah akkauntidan chiqasizmi?", "iumrah аккаунтидан чиқасизми?"),
                message: tr(
                    "Your trips stay safely linked to your iumrah account. You will need to sign in again on this device.",
                    "Ваши поездки останутся безопасно привязаны к аккаунту iumrah. На этом устройстве потребуется войти снова.",
                    "Safarlaringiz iumrah akkauntingizga xavfsiz bog‘langan holda qoladi. Bu qurilmada qayta kirishingiz kerak bo‘ladi.",
                    "Сафарларингиз iumrah аккаунтингизга хавфсиз боғланган ҳолда қолади. Бу қурилмада қайта киришингиз керак бўлади."
                ),
                confirmTitle: tr("Sign out", "Выйти", "Chiqish", "Чиқиш"),
                cancelTitle: tr("Cancel", "Отмена", "Bekor qilish", "Бекор қилиш"),
                confirmColor: .red
            ) {
                Task {
                    bookings.setAccountToken(nil)
                    await account.logout()
                    IumrahHaptics.soft()
                }
            }
        }
    }

    private var profileHeaderActions: some View {
        VStack(spacing: 12) {
            if account.account != nil {
                IumrahHeaderPills(labels: [tr("Profile", "Профиль", "Profil", "Профил"), tr("Family", "Семья", "Oila", "Оила"), "iumrah ID", tr("Settings", "Настройки", "Sozlamalar", "Созламалар")],
                    symbols: ["person.crop.circle", "person.2", "person.text.rectangle", "gearshape"], onSelect: { index in
                        switch index {
                        case 0: discoveryProfileDestination = .data
                        case 1: discoveryProfileDestination = .family
                        case 2: showIdentityFullscreen = true
                        case 3: settingsScrollNonce &+= 1
                        default: break
                        }
                    })
            } else {
                IumrahHeaderPills(labels: [tr("Sign in", "Войти", "Kirish", "Кириш"), tr("Saved", "Сохранённое", "Saqlangan", "Сақланган"), tr("Settings", "Настройки", "Sozlamalar", "Созламалар")],
                    symbols: ["person.crop.circle", "bookmark", "gearshape"], onSelect: { index in
                        switch index {
                        case 0: guestAccountMode = .signIn; loginScrollNonce &+= 1
                        case 1: discoveryProfileDestination = .saved
                        case 2: settingsScrollNonce &+= 1
                        default: break
                        }
                    })
            }
        }
    }

    private func compactAccountContent(_ profile: IumrahAccountProfile) -> some View {
        VStack(spacing: IumrahDesign.pagePadding) {
            NavigationLink { IumrahUserDataView() } label: {
                IumrahAccountRow(
                    symbol: "person.crop.circle",
                    title: displayName(profile),
                    detail: tr("Manage your account", "Управление аккаунтом", "Akkauntni boshqarish", "Аккаунтни бошқариш")
                )
                .padding(.horizontal, IumrahDesign.cardPadding)
                .iumrahSurface()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("iumrah.account.header.profile")

            IumrahDashboardIdentityCard { showIdentityFullscreen = true }

            compactAccountGroup(tr("Personal details", "Личные данные", "Shaxsiy ma’lumotlar", "Шахсий маълумотлар")) {
                NavigationLink { IumrahUserDataView() } label: {
                    compactAccountRow("person.crop.circle", tr("Profile details", "Данные профиля", "Profil ma’lumotlari", "Профил маълумотлари"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahTravelCompanionsView() } label: {
                    compactAccountRow("person.2", tr("My pilgrims", "Мои паломники", "Ziyoratchilarim", "Зиёратчиларим"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahFamilyCircleView() } label: {
                    compactAccountRow("location.circle", tr("Loved ones & locator", "Близкие и локатор", "Yaqinlar va lokator", "Яқинлар ва локатор"),
                        tr("Sharing by invitation", "Доступ по приглашению", "Taklif orqali", "Таклиф орқали"))
                }.buttonStyle(.plain)
            }

            compactAccountGroup(tr("Your journeys", "Ваши путешествия", "Safarlaringiz", "Сафарларингиз")) {
                Button { chrome.navigate(to: .booking) } label: {
                    compactAccountRow("suitcase.rolling", tr("Bookings", "Бронирования", "Bronlar", "Бронлар"),
                        tr("Current and past trips", "Активные и прошлые поездки", "Faol va oldingi safarlar", "Фаол ва олдинги сафарлар"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahWalletTripsView() } label: {
                    compactAccountRow("wallet.pass", tr("Travel documents", "Документы путешествий", "Safar hujjatlari", "Сафар ҳужжатлари"), tr("Protected wallet and archive", "Защищённый кошелёк и архив", "Himoyalangan hamyon va arxiv", "Ҳимояланган ҳамён ва архив"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { SavedJourneysView() } label: {
                    compactAccountRow("bookmark", tr("Saved journeys", "Сохранённые путешествия", "Saqlangan safarlar", "Сақланган сафарлар"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink {
                    ScrollView {
                        NuiteeHotelsCatalogView(refreshSignal: 0, favoritesOnly: true)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                    }
                    .navigationTitle(tr("Saved hotels", "Избранные отели", "Saqlangan mehmonxonalar", "Сақланган меҳмонхоналар"))
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    compactAccountRow("heart", tr("Saved hotels", "Избранные отели", "Saqlangan mehmonxonalar", "Сақланган меҳмонхоналар"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahFindBookingView() } label: {
                    compactAccountRow("magnifyingglass", tr("Find booking", "Найти бронирование", "Bronni topish", "Бронни топиш"),
                        tr("Access a trip without an account", "Доступ к поездке без аккаунта", "Akkauntsiz bronni topish", "Аккаунтсиз бронни топиш"))
                }.buttonStyle(.plain)
            }

            compactAccountGroup(tr("Settings", "Настройки", "Sozlamalar", "Созламалар")) {
                Button {
                    IumrahHaptics.soft()
                    showLanguageSheet = true
                } label: {
                    compactAccountRow("globe", tr("Language", "Язык", "Til", "Тил"), settings.language.title)
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahAppearanceView() } label: {
                    compactAccountRow("circle.lefthalf.filled", tr("Appearance", "Оформление", "Ko‘rinish", "Кўриниш"), settings.appearance.title(settings.language))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { AccountNotificationsView() } label: {
                    compactAccountRow("bell", tr("Notifications", "Уведомления", "Bildirishnomalar", "Билдиришномалар"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahAccountSecurityView() } label: {
                    compactAccountRow("lock.shield", tr("Account security", "Безопасность", "Xavfsizlik", "Хавфсизлик"))
                }.buttonStyle(.plain)
                compactAccountDivider
                Toggle(isOn: $automaticPageHelp) {
                    Label(tr("Automatic tips", "Подсказки", "Maslahatlar", "Маслаҳатлар"), systemImage: "questionmark.circle")
                        .font(.subheadline.weight(.medium))
                }
                .tint(.green)
                .padding(.vertical, 12)
                compactAccountDivider
                Toggle(isOn: Binding(
                    get: { homeHistory.enabled },
                    set: { homeHistory.setEnabled($0) }
                )) {
                    Label(tr("Personal recommendations", "Персональные рекомендации", "Shaxsiy tavsiyalar", "Шахсий тавсиялар"), systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.medium))
                }
                .tint(.green)
                .padding(.vertical, 12)
                compactAccountDivider
                Button { showClearRecentConfirmation = true } label: {
                    compactAccountRow("clock.arrow.circlepath", tr("Clear recent activity", "Очистить недавние действия", "So‘nggi tarixni tozalash", "Сўнгги тарихни тозалаш"))
                }
                .buttonStyle(.plain)
            }.id("account-settings")

            compactAccountGroup(tr("Help & information", "Помощь и информация", "Yordam va ma’lumot", "Ёрдам ва маълумот")) {
                Button { chrome.navigate(to: .care) } label: {
                    compactAccountRow("headphones", tr("iumrah Support", "Поддержка iumrah", "iumrah Yordam", "iumrah Ёрдам"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahTelegramIntegrationView(preferredBookingID: activeTrip?.id) } label: {
                    compactAccountRow("paperplane", "Telegram")
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahPolicyDetailView(kind: .paymentSecurity) } label: {
                    compactAccountRow("creditcard", tr("Payment", "Оплата", "To‘lov", "Тўлов"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahPolicyDetailView(kind: .refund) } label: {
                    compactAccountRow("arrow.uturn.backward", tr("Refunds", "Возвраты", "Qaytarish", "Қайтариш"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahPolicyDetailView(kind: .privacy) } label: {
                    compactAccountRow("hand.raised", tr("Privacy", "Конфиденциальность", "Maxfiylik", "Махфийлик"))
                }.buttonStyle(.plain)
            }

            compactAccountGroup(tr("Services", "Сервисы", "Xizmatlar", "Хизматлар")) {
                Button { chrome.openHotels(board: .guide) } label: {
                    compactAccountRow("person.2", tr("Guides & team", "Гиды и команда iumrah", "Gidlar va jamoa", "Гидлар ва жамоа"))
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { IumrahFlightsView(preferredBookingID: activeTrip?.id) } label: {
                    compactAccountRow("airplane", "iumrah Flights")
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { ZiyaratJourneyView() } label: {
                    compactAccountRow("map", "iumrah Ziyarats")
                }.buttonStyle(.plain)
                compactAccountDivider
                NavigationLink { ESIMView() } label: {
                    compactAccountRow("simcard", "iumrah eSIM")
                }.buttonStyle(.plain)
            }

            signOutButton
            deleteAccountButton
        }
    }

    private var compactGuestActions: some View {
        compactAccountGroup(tr("Your journeys", "Ваши путешествия", "Safarlaringiz", "Сафарларингиз")) {
            NavigationLink { SavedJourneysView() } label: {
                compactAccountRow("bookmark", tr("Saved journeys", "Сохранённые путешествия", "Saqlangan safarlar", "Сақланган сафарлар"))
            }.buttonStyle(.plain)
            compactAccountDivider
            NavigationLink { IumrahFindBookingView() } label: {
                compactAccountRow("magnifyingglass", tr("Find booking", "Найти бронирование", "Bronni topish", "Бронни топиш"))
            }.buttonStyle(.plain)
        }
    }

    private var compactGuestSettings: some View {
        compactAccountGroup(tr("Settings", "Настройки", "Sozlamalar", "Созламалар")) {
            Button { showLanguageSheet = true } label: {
                compactAccountRow("globe", tr("Language", "Язык", "Til", "Тил"), settings.language.title)
            }.buttonStyle(.plain)
            compactAccountDivider
            NavigationLink { IumrahAppearanceView() } label: {
                compactAccountRow("circle.lefthalf.filled", tr("Appearance", "Оформление", "Ko‘rinish", "Кўриниш"))
            }.buttonStyle(.plain)
            compactAccountDivider
            NavigationLink { AccountNotificationsView() } label: {
                compactAccountRow("bell", tr("Notifications", "Уведомления", "Bildirishnomalar", "Билдиришномалар"))
            }.buttonStyle(.plain)
            compactAccountDivider
            Toggle(isOn: $automaticPageHelp) {
                Label(tr("Automatic tips", "Подсказки", "Maslahatlar", "Маслаҳатлар"), systemImage: "questionmark.circle")
                    .font(.subheadline.weight(.medium))
            }
            .tint(.green).padding(.vertical, 10)
        }
    }

    private func compactAccountGroup<Content: View>(
        _ title: String, @ViewBuilder content: () -> Content
    ) -> some View {
        IumrahAccountGroup(title: title, content: content)
    }

    private var compactAccountDivider: some View { IumrahAccountDivider() }

    private func compactAccountRow(_ icon: String, _ title: String, _ detail: String? = nil) -> some View {
        IumrahAccountRow(symbol: icon, title: title, detail: detail)
    }

    private var seamlessGuestProfile: some View {
        let trip = bookings.journeySessions(accountToken: account.bearerToken).first
        let pilgrimID = (trip?.displayPilgrimID).map { "iumrah ID " + $0 }
        let detail = [trip?.travelerName, pilgrimID].compactMap { $0 }.joined(separator: " · ")
        return Button { chrome.navigate(to: .booking) } label: {
            IumrahAccountRow(
                symbol: "ticket",
                title: tr("My bookings", "Мои бронирования", "Bronlarim", "Бронларим"),
                detail: detail.isEmpty ? nil : detail
            )
            .padding(.horizontal, IumrahDesign.cardPadding)
            .iumrahSurface()
        }
        .buttonStyle(.plain)
    }

    private func identityFront(_ profile: IumrahAccountProfile) -> some View {
        let fullName = displayName(profile).split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let first = fullName.first.map(String.init) ?? profile.firstName
        let last = fullName.dropFirst().first.map(String.init) ?? profile.lastName
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous)
                .fill(Color.white)

            LinearGradient(
                colors: [Color.black.opacity(0.05), .clear, Color.black.opacity(0.02)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous))

            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("iumrah ID")
                            .font(IumrahType.sectionTitle)
                            .foregroundStyle(.black)
                        Text(tr("PERMANENT PILGRIM ACCOUNT", "ПОСТОЯННЫЙ АККАУНТ ПАЛОМНИКА", "DOIMIY ZIYORATCHI AKKAUNTI", "ДОИМИЙ ЗИЁРАТЧИ АККАУНТИ"))
                            .font(.system(size: 9, weight: .bold))
                            .tracking(1.4)
                            .foregroundStyle(.black.opacity(0.45))
                    }
                    Spacer()
                    Image(systemName: "wave.3.right")
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.42))
                }

                VStack(alignment: .leading, spacing: 12) {
                    identityFact(title: tr("First name", "Имя", "Ism", "Исм"), value: nonBlank(first) ?? nonBlank(profile.firstName) ?? tr("Pilgrim", "Паломник", "Ziyoratchi", "Зиёратчи"))
                    identityFact(title: tr("Last name", "Фамилия", "Familiya", "Фамилия"), value: nonBlank(last) ?? nonBlank(profile.lastName) ?? "—")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("UMR ID")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.black.opacity(0.48))
                    HStack(alignment: .center, spacing: 12) {
                        Text(normalizedID(profile.iumrahID))
                            .font(.system(size: 28, weight: .bold, design: .monospaced))
                            .foregroundStyle(.black)
                            .tracking(1.6)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 8)
                        Button {
                            copyIdentityID(profile)
                        } label: {
                            Label(tr("Copy", "Копировать", "Nusxalash", "Нусхалаш"), systemImage: "doc.on.doc")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(Color.black.opacity(0.06), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(22)
        }
        .clipShape(RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous)
                .strokeBorder(Color.black.opacity(0.07), lineWidth: 1)
        }
    }

    private func identityBack(_ profile: IumrahAccountProfile) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous)
                .fill(Color.white)

            LinearGradient(
                colors: [Color.black.opacity(0.05), .clear, Color.black.opacity(0.02)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous))

            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("iumrah ID")
                        .font(IumrahType.sectionTitle)
                        .foregroundStyle(.black)
                    Text(tr("Digital pilgrim identity", "Цифровая ID-карта паломника", "Raqamli ziyoratchi ID", "Рақамли зиёратчи ID"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.black.opacity(0.54))
                    Spacer(minLength: 6)
                    Text("UMR ID")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.black.opacity(0.45))
                    Text(normalizedID(profile.iumrahID))
                        .font(.system(size: 22, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                    Text("iumrah.app")
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(.black.opacity(0.48))
                }

                Spacer(minLength: 6)

                qrCodeView(identityPublicURL ?? fallbackIdentityURL(profile.iumrahID), size: 116)
                    .padding(10)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.8)
                    }
            }
            .padding(22)
        }
        .clipShape(RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous)
                .strokeBorder(Color.black.opacity(0.07), lineWidth: 1)
        }
    }

    private var identityFullscreenView: some View {
        ZStack {
            Rectangle()
                .fill(colorScheme == .dark ? Color.black.opacity(0.52) : Color.white.opacity(0.52))
                .background(Color.iumrahPageBackground)
                .ignoresSafeArea()
            if let profile = account.account {
                VStack(spacing: 22) {
                    HStack {
                        if !identityCardFlipped {
                            Button {
                                copyIdentityID(profile)
                            } label: {
                                Label(tr("Copy ID", "Скопировать ID", "ID ni nusxalash", "ID ни нусхалаш"), systemImage: "doc.on.doc")
                                    .font(.system(size: 14, weight: .semibold))
                                    .padding(.horizontal, 14)
                                    .frame(height: 44)
                                    .iumrahControlSurface(in: Capsule(), tint: colorScheme == .dark ? .white.opacity(0.12) : .white.opacity(0.58))
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        IumrahIconButton(systemName: "xmark", size: 46,
                            accessibilityLabel: tr("Close", "Закрыть", "Yopish", "Ёпиш")) {
                            showIdentityFullscreen = false
                        }
                    }

                    Spacer()

                    ZStack {
                        identityFront(profile).opacity(identityCardFlipped ? 0 : 1)
                        identityBack(profile)
                            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                            .opacity(identityCardFlipped ? 1 : 0)
                    }
                    .frame(height: 248)
                    .rotation3DEffect(.degrees(identityCardFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.72)
                    .animation(.spring(response: 0.52, dampingFraction: 0.82), value: identityCardFlipped)
                    .onTapGesture {
                        IumrahHaptics.selection()
                        identityCardFlipped.toggle()
                    }

                    Text(identityCopyMessage ?? tr("Tap the card to flip it", "Нажмите на карту, чтобы перевернуть", "Kartani aylantirish uchun bosing", "Картани айлантириш учун босинг"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle((identityCopyMessage == nil ? Color.secondary : Color.green).opacity(0.9))

                    if PKPassLibrary.isPassLibraryAvailable() {
                        Button {
                            Task { await addIdentityToWallet() }
                        } label: {
                            Label(isLoadingWalletPass
                                ? tr("Preparing Wallet", "Подготавливаем Wallet", "Wallet tayyorlanmoqda", "Wallet тайёрланмоқда")
                                : tr("Add to Apple Wallet", "Добавить в Apple Wallet", "Apple Wallet’ga qo‘shish", "Apple Wallet’га қўшиш"),
                                systemImage: "wallet.pass")

                        }
                        .buttonStyle(IumrahPrimaryButtonStyle())
                        .disabled(isLoadingWalletPass)
                    }

                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
        }
    }

    private func identityFact(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.black.opacity(0.46))
            Text(value)
                .font(IumrahType.cardTitle)
                .foregroundStyle(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    @ViewBuilder
    private func qrCodeView(_ value: String, size: CGFloat) -> some View {
        if let image = makeQRCode(value) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: "qrcode")
                .font(.system(size: size * 0.66, weight: .medium))
                .frame(width: size, height: size)
                .foregroundStyle(.black)
        }
    }

    private func makeQRCode(_ value: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(value.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let context = CIContext(options: nil)
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    private var profileEditorSheet: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(tr("Account details", "Данные аккаунта", "Akkaunt ma’lumotlari", "Аккаунт маълумотлари"))
                            .font(IumrahType.display)
                        Text(tr("These details are reused for future iumrah trips.", "Эти данные будут использоваться для Ваших следующих поездок iumrah.", "Bu ma’lumotlar keyingi iumrah safarlarida ishlatiladi.", "Бу маълумотлар кейинги iumrah сафарларида ишлатилади."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(spacing: 12) {
                        accountField(tr("First name", "Имя", "Ism", "Исм"), text: $firstName, contentType: .givenName)
                        accountField(tr("Last name", "Фамилия", "Familiya", "Фамилия"), text: $lastName, contentType: .familyName)
                        accountField(tr("Phone", "Телефон", "Telefon", "Телефон"), text: $phone, keyboard: .phonePad, contentType: .telephoneNumber)
                        accountField("Email", text: $email, keyboard: .emailAddress, contentType: .emailAddress, autocapitalization: .never)
                        accountField("Telegram", text: $telegram, autocapitalization: .never)
                        accountField("WhatsApp", text: $whatsapp, keyboard: .phonePad, contentType: .telephoneNumber)
                    }
                    .padding(16)
                    .iumrahSurface()

                    if let profileMessage {
                        Text(profileMessage)
                            .font(.footnote)
                            .foregroundStyle(profileMessage == savedText ? Color.green : Color.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Button {
                        Task { await saveProfile(dismissAfterSave: true) }
                    } label: {
                        HStack(spacing: 10) {
                            if isSavingProfile { ProgressView().tint(.white) }

                            Text(tr("Save account details", "Сохранить данные аккаунта", "Akkaunt ma’lumotlarini saqlash", "Аккаунт маълумотларини сақлаш"))

                        }
                    }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .disabled(firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSavingProfile)
                }
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.top, 18)
                .padding(.bottom, 36)
            }
            .background(Color.iumrahPageBackground)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(tr("Close", "Закрыть", "Yopish", "Ёпиш")) { showProfileEditor = false }
                }
            }
        }
    }

    private var signOutButton: some View {
        Button(role: .destructive) {
            showSignOutConfirmation = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                Text(tr("Sign out", "Выйти из аккаунта", "Akkauntdan chiqish", "Аккаунтдан чиқиш"))
                Spacer()
            }
            .padding(.horizontal, 18)
            .frame(height: 56)
            .foregroundStyle(.primary)
            .background(Color.primary.opacity(0.055), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var deleteAccountButton: some View {
        VStack(spacing: 8) {
            Button(role: .destructive) { showDeleteAccountConfirmation = true } label: {
                Label(tr("Delete account", "Удалить аккаунт", "Akkauntni o‘chirish", "Аккаунтни ўчириш"), systemImage: "trash")
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(16)
                    .foregroundStyle(.red).overlay(Capsule().strokeBorder(Color.red.opacity(0.5)))
            }.buttonStyle(.plain).disabled(deletingAccount)
            if let accountDeleteError { Text(accountDeleteError).font(.footnote).foregroundStyle(.red) }
        }
    }
    private var loginCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                icon: guestAccountMode == .signIn ? "key.fill" : "person.badge.plus",
                title: guestAccountMode == .signIn
                    ? tr("Sign in", "Вход", "Kirish", "Кириш")
                    : tr("Create account", "Регистрация", "Ro‘yxatdan o‘tish", "Рўйхатдан ўтиш"),
                subtitle: guestAccountMode == .signIn
                    ? tr("Use the method linked to your permanent iumrah account", "Используйте способ, привязанный к Вашему постоянному аккаунту iumrah", "Doimiy iumrah akkauntingizga ulangan usuldan foydalaning", "Доимий iumrah аккаунтингизга уланган усулдан фойдаланинг")
                    : tr("Create one permanent account for all future trips", "Создайте один постоянный аккаунт для всех будущих поездок", "Barcha keyingi safarlar uchun bitta doimiy akkaunt yarating", "Барча кейинги сафарлар учун битта доимий аккаунт яратинг")
            )

            IumrahPillSelector<IumrahGuestAccountMode>(
                options: [.init(.signIn, tr("Sign in", "Войти", "Kirish", "Кириш")),
                          .init(.register, tr("Create account", "Создать аккаунт", "Akkaunt yaratish", "Аккаунт яратиш"))],
                selection: guestAccountMode, onSelect: { guestAccountMode = $0 })
                .accessibilityLabel(tr("Account action", "Действие с аккаунтом", "Akkaunt amali", "Аккаунт амали"))

            Picker("", selection: $guestAuthMethod) {
                Text("SMS").tag(IumrahGuestAuthMethod.sms)
                Text("Email").tag(IumrahGuestAuthMethod.email)
            }
            .pickerStyle(.segmented)
            .onChange(of: guestAuthMethod) { _, _ in
                loginError = nil
                loginEmailServerIssue = nil
                resetPhoneLoginState()
                resetPhoneRegistrationState()
            }

            if guestAccountMode == .signIn {
                guestSignInFields
            } else {
                guestRegistrationFields
            }

            if let loginError {
                Text(loginError)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 12) {
                Rectangle().fill(Color.secondary.opacity(0.20)).frame(height: 1)
                Text(tr("or", "или", "yoki", "ёки"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Rectangle().fill(Color.secondary.opacity(0.20)).frame(height: 1)
            }

            IumrahLocalizedAppleAuthButton(
                title: guestAccountMode == .signIn
                    ? tr("Sign in with Apple", "Войти с Apple", "Apple orqali kirish", "Apple орқали кириш")
                    : tr("Continue with Apple", "Продолжить с Apple", "Apple bilan davom etish", "Apple билан давом этиш"),
                isDisabled: isAppleSigningIn || isGoogleSigningIn || isLoggingIn || isRegistering,
                onRequest: prepareAppleSignIn,
                onCompletion: completeAppleSignIn
            )

            IumrahGoogleAuthButton(
                title: guestAccountMode == .signIn
                    ? tr("Sign in with Google", "Войти с Google", "Google orqali kirish", "Google орқали кириш")
                    : tr("Continue with Google", "Продолжить с Google", "Google bilan davom etish", "Google билан давом этиш"),
                isDisabled: isGoogleSigningIn || isAppleSigningIn || isLoggingIn || isRegistering
            ) {
                startGoogleSignIn()
            }

            Text(tr(
                "Apple and Google use the same permanent iumrah account; they do not create a separate trip profile.",
                "Apple и Google используют тот же постоянный аккаунт iumrah и не создают отдельный профиль поездки.",
                "Apple va Google aynan shu doimiy iumrah akkauntidan foydalanadi va alohida safar profili yaratmaydi.",
                "Apple ва Google айнан шу доимий iumrah аккаунтидан фойдаланади ва алоҳида сафар профили яратмайди."
            ))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .iumrahCard()
    }

    @ViewBuilder
    private var guestSignInFields: some View {
        switch guestAuthMethod {
        case .email:
            accountInputField(symbol: "envelope.fill", placeholder: "name@example.com", text: $loginEmail, keyboard: .emailAddress, contentType: .emailAddress) { raw in
                loginEmail = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                loginEmailServerIssue = nil
            }
            .disabled(!loginEmailChallengeID.isEmpty)
            if let issue = loginEmailFieldIssue { fieldIssueView(issue) }
            if !loginEmailChallengeID.isEmpty {
                accountInputField(symbol: "number.square.fill", placeholder: tr("6-digit code", "Код из 6 цифр", "6 xonali kod", "6 хонали код"), text: $loginEmailCode, keyboard: .numberPad, contentType: .oneTimeCode) { raw in
                    loginEmailCode = String(raw.filter(\.isNumber).prefix(6))
                }
                Button(tr("Change email", "Изменить email", "Emailni o‘zgartirish", "Emailни ўзгартириш")) {
                    loginEmailChallengeID = ""; loginEmailCode = ""
                }
            }
            Button { Task { await login() } } label: {
                Text(loginEmailChallengeID.isEmpty
                    ? tr("Send code", "Отправить код", "Kodni yuborish", "Кодни юбориш")
                    : tr("Confirm and sign in", "Подтвердить и войти", "Tasdiqlab kirish", "Тасдиқлаб кириш"))
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(!guestLoginReady || isLoggingIn || isAppleSigningIn || isGoogleSigningIn)

        case .sms:
            accountInputField(symbol: "phone.fill", placeholder: "+998 90 123 45 67", text: $loginPhone, keyboard: .phonePad, contentType: .telephoneNumber) { raw in
                let formatted = normalizedUZPhoneInput(raw)
                if formatted != raw { loginPhone = formatted }
            }
            if !loginPhone.isEmpty && !normalizedUZPhoneInput(loginPhone).hasPrefix("+998") {
                unsupportedSMSNotice
            } else {
                Text(loginSMSChallengeID.isEmpty
                     ? tr(
                        "We will send a 6-digit sign-in code to your Uzbekistan number through DevSMS.",
                        "Мы отправим 6-значный код входа на Ваш номер Узбекистана через DevSMS.",
                        "DevSMS orqali O‘zbekiston raqamingizga 6 xonali kirish kodi yuboramiz.",
                        "DevSMS орқали Ўзбекистон рақамингизга 6 хонали кириш коди юборамиз."
                     )
                     : tr(
                        "Enter the code from SMS. It is valid for 10 minutes.",
                        "Введите код из SMS. Он действует 10 минут.",
                        "SMS dagi kodni kiriting. U 10 daqiqa amal qiladi.",
                        "SMS даги кодни киритинг. У 10 дақиқа амал қилади."
                     ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !loginSMSChallengeID.isEmpty {
                accountInputField(symbol: "number.square.fill", placeholder: tr("6-digit code", "Код из 6 цифр", "6 xonali kod", "6 хонали код"), text: $loginSMSCode, keyboard: .numberPad, contentType: .oneTimeCode) { raw in
                    let digits = String(raw.filter(\.isNumber).prefix(6))
                    if digits != raw { loginSMSCode = digits }
                }
            }

            Button {
                Task {
                    if loginSMSChallengeID.isEmpty { await startPhoneLogin() }
                    else { await confirmPhoneLogin() }
                }
            } label: {
                HStack(spacing: 10) {
                    if isLoggingIn { ProgressView().tint(.white) }

                    Text(loginSMSChallengeID.isEmpty
                         ? tr("Send SMS code", "Отправить SMS-код", "SMS kodni yuborish", "SMS кодни юбориш")
                         : tr("Confirm and sign in", "Подтвердить и войти", "Tasdiqlab kirish", "Тасдиқлаб кириш"))


                }
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(!guestLoginReady || isLoggingIn || isAppleSigningIn || isGoogleSigningIn)
        }
    }

    @ViewBuilder
    private var guestRegistrationFields: some View {
        switch guestAuthMethod {
        case .email:
            HStack(spacing: 10) {
                accountInputField(symbol: "person.fill", placeholder: tr("First name", "Имя", "Ism", "Исм"), text: $registrationFirstName, keyboard: .default, contentType: .givenName)
                accountInputField(symbol: "person.fill", placeholder: tr("Last name", "Фамилия", "Familiya", "Фамилия"), text: $registrationLastName, keyboard: .default, contentType: .familyName)
            }

            accountInputField(symbol: "envelope.fill", placeholder: "name@example.com", text: $registrationEmail, keyboard: .emailAddress, contentType: .emailAddress) { raw in
                let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if cleaned != raw { registrationEmail = cleaned }
                registrationEmailIssue = nil
            }
            .disabled(!registrationEmailChallengeID.isEmpty)

            if let issue = registrationEmailFieldIssue {
                fieldIssueView(issue)
            }

            if !registrationEmailChallengeID.isEmpty {
                accountInputField(symbol: "number.square.fill", placeholder: tr("6-digit code", "Код из 6 цифр", "6 xonali kod", "6 хонали код"), text: $registrationEmailCode, keyboard: .numberPad, contentType: .oneTimeCode) { raw in
                    let digits = String(raw.filter(\.isNumber).prefix(6))
                    if digits != raw { registrationEmailCode = digits }
                }


            }

            Button {
                Task {
                    if registrationEmailChallengeID.isEmpty { await startGuestEmailRegistration() }
                    else { await confirmGuestEmailRegistration() }
                }
            } label: {
                HStack {
                    if isRegistering { ProgressView().tint(.white) }
                    Text(registrationEmailChallengeID.isEmpty
                         ? tr("Send verification code", "Отправить код", "Tasdiqlash kodini yuborish", "Тасдиқлаш кодини юбориш")
                         : tr("Create iumrah account", "Создать аккаунт iumrah", "iumrah akkauntini yaratish", "iumrah аккаунтини яратиш"))


                }
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(!guestEmailRegistrationReady || isRegistering || isAppleSigningIn || isGoogleSigningIn)

        case .sms:
            HStack(spacing: 10) {
                accountInputField(
                    symbol: "person.fill",
                    placeholder: tr("First name", "Имя", "Ism", "Исм"),
                    text: $registrationFirstName,
                    keyboard: .default,
                    contentType: .givenName
                )
                .disabled(!registrationSMSChallengeID.isEmpty)

                accountInputField(
                    symbol: "person.fill",
                    placeholder: tr("Last name", "Фамилия", "Familiya", "Фамилия"),
                    text: $registrationLastName,
                    keyboard: .default,
                    contentType: .familyName
                )
                .disabled(!registrationSMSChallengeID.isEmpty)
            }

            accountInputField(
                symbol: "phone.fill",
                placeholder: "+998 90 123 45 67",
                text: $registrationPhone,
                keyboard: .phonePad,
                contentType: .telephoneNumber
            ) { raw in
                let formatted = normalizedUZPhoneInput(raw)
                if formatted != raw { registrationPhone = formatted }
            }
            .disabled(!registrationSMSChallengeID.isEmpty)

            if !registrationPhone.isEmpty && !normalizedUZPhoneInput(registrationPhone).hasPrefix("+998") {
                unsupportedSMSNotice
            } else {
                Text(registrationSMSChallengeID.isEmpty
                     ? tr(
                        "Create your permanent iumrah account with a 6-digit SMS code. Uzbekistan +998 numbers are supported.",
                        "Создайте постоянный аккаунт iumrah по 6-значному SMS-коду. Поддерживаются номера Узбекистана +998.",
                        "Doimiy iumrah akkauntingizni 6 xonali SMS kodi bilan yarating. +998 O‘zbekiston raqamlari qo‘llanadi.",
                        "Доимий iumrah аккаунтингизни 6 хонали SMS коди билан яратинг. +998 Ўзбекистон рақамлари қўлланади."
                     )
                     : tr(
                        "Enter the SMS code, then create a password for iumrah ID sign-in as a backup.",
                        "Введите SMS-код, затем создайте пароль для резервного входа по iumrah ID.",
                        "Akkauntni tasdiqlash uchun SMS kodni kiriting.",
                        "Аккаунтни тасдиқлаш учун SMS кодни киритинг."
                     ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !registrationSMSChallengeID.isEmpty {
                accountInputField(
                    symbol: "number.square.fill",
                    placeholder: tr("6-digit code", "Код из 6 цифр", "6 xonali kod", "6 хонали код"),
                    text: $registrationSMSCode,
                    keyboard: .numberPad,
                    contentType: .oneTimeCode
                ) { raw in
                    let digits = String(raw.filter(\.isNumber).prefix(6))
                    if digits != raw { registrationSMSCode = digits }
                }


            }

            Button {
                Task {
                    if registrationSMSChallengeID.isEmpty {
                        await startGuestSMSRegistration()
                    } else {
                        await confirmGuestSMSRegistration()
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    if isRegistering { ProgressView().tint(.white) }

                    Text(registrationSMSChallengeID.isEmpty
                         ? tr("Send SMS code", "Отправить SMS-код", "SMS kodni yuborish", "SMS кодни юбориш")
                         : tr("Create iumrah account", "Создать аккаунт iumrah", "iumrah akkauntini yaratish", "iumrah аккаунтини яратиш"))


                }
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(!guestSMSRegistrationReady || isRegistering || isAppleSigningIn || isGoogleSigningIn)

        }
    }

    private var unsupportedSMSNotice: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.bubble.fill")
                .foregroundStyle(.orange)
            Text(tr(
                "SMS is temporarily unavailable for this country. Continue by Email or use Google or Apple. SMS currently supports Uzbekistan numbers beginning with +998.",
                "SMS для этой страны временно недоступны. Продолжите по Email или используйте Google либо Apple. Сейчас SMS поддерживает номера Узбекистана, начинающиеся с +998.",
                "Bu davlat uchun SMS vaqtincha mavjud emas. Email orqali davom eting yoki Google/Apple’dan foydalaning. Hozir SMS faqat +998 bilan boshlanuvchi O‘zbekiston raqamlarini qo‘llaydi.",
                "Бу давлат учун SMS вақтинча мавжуд эмас. Email орқали давом этинг ёки Google/Apple’дан фойдаланинг. Ҳозир SMS фақат +998 билан бошланувчи Ўзбекистон рақамларини қўллайди."
            ))
            .font(.caption.weight(.medium))
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.orange.opacity(0.18), lineWidth: 0.8) }
    }

    private func accountInputField(
        symbol: String,
        placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType,
        contentType: UITextContentType?,
        onChange: ((String) -> Void)? = nil
    ) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .textContentType(contentType)
            .textInputAutocapitalization(keyboard == .emailAddress ? .never : .words)
            .autocorrectionDisabled(keyboard == .emailAddress)
            .onChange(of: text.wrappedValue) { _, raw in onChange?(raw) }
            .iumrahField(contentType == .oneTimeCode ? .oneTimeCode : .standard, symbol: symbol)
    }

    private var guestLoginReady: Bool {
        switch guestAuthMethod {
        case .email:
            return loginEmailFieldIssue == nil && !loginEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (loginEmailChallengeID.isEmpty || loginEmailCode.count == 6)
        case .sms:
            let phoneReady = normalizedUZPhoneInput(loginPhone).count == 13 && normalizedUZPhoneInput(loginPhone).hasPrefix("+998")
            if !phoneReady { return false }
            if loginSMSChallengeID.isEmpty { return true }
            return loginSMSCode.count == 6
        }
    }

    private var guestEmailRegistrationReady: Bool {
        let mail = registrationEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard registrationEmailFieldIssue == nil,
              !mail.isEmpty,
              !registrationFirstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !registrationLastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if registrationEmailChallengeID.isEmpty { return true }
        return registrationEmailCode.count == 6
    }


    private var guestSMSRegistrationReady: Bool {
        let phone = normalizedUZPhoneInput(registrationPhone)
        guard phone.hasPrefix("+998"), phone.count == 13,
              !registrationFirstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !registrationLastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if registrationSMSChallengeID.isEmpty { return true }
        return registrationSMSCode.count == 6
    }

    private func sectionHeader(icon: String, title: String, subtitle: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IumrahIconBadge(systemName: icon, size: 40, symbolSize: 16, cornerRadius: 13)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func accountField(
        _ title: String,
        text: Binding<String>,
        keyboard: UIKeyboardType = .default,
        contentType: UITextContentType? = nil,
        autocapitalization: TextInputAutocapitalization = .words
    ) -> some View {
        TextField(title, text: text)
            .keyboardType(keyboard)
            .textContentType(contentType)
            .textInputAutocapitalization(autocapitalization)
            .autocorrectionDisabled(keyboard == .emailAddress)
            .iumrahField(contentType == .oneTimeCode ? .oneTimeCode : .standard)
    }

    private var activeTrip: StoredBookingSession? {
        allTrips
            .filter { !["COMPLETED", "CANCELLED"].contains($0.effectiveStatus.uppercased()) }
            .sorted { tripPriority($0) < tripPriority($1) }
            .first
    }

    private var allTrips: [StoredBookingSession] {
        bookings.journeySessions(accountToken: account.bearerToken).sorted { lhs, rhs in
            let l = lhs.booking.input.startDate
            let r = rhs.booking.input.startDate
            if l == r { return lhs.booking.createdAt > rhs.booking.createdAt }
            return l > r
        }
    }

    private func tripPriority(_ session: StoredBookingSession) -> String {
        let status = session.effectiveStatus.uppercased()
        let rank: Int
        switch status {
        case "IN_TRIP": rank = 0
        case "READY_TO_TRAVEL": rank = 1
        case "BOOKING_CONFIRMED": rank = 2
        case "PAYMENT_PENDING": rank = 3
        case "AVAILABILITY_CHECK": rank = 4
        default: rank = 9
        }
        return "\(rank)-\(session.booking.input.startDate)"
    }

    @MainActor
    private func login() async {
        guard !isLoggingIn, guestLoginReady else { return }
        isLoggingIn = true
        loginError = nil
        defer { isLoggingIn = false }
        do {
            if loginEmailChallengeID.isEmpty {
                let response = try await account.startEmailLogin(email: loginEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), locale: settings.language.rawValue)
                loginEmailChallengeID = response.challengeID
            } else {
                let profile = try await account.confirmEmailLogin(challengeID: loginEmailChallengeID, code: loginEmailCode, locale: settings.language.rawValue)
                await completeAuthenticatedLogin(profile)
                loginEmailChallengeID = ""; loginEmailCode = ""
            }
            IumrahHaptics.success()
        } catch {
            loginError = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func startPhoneLogin() async {
        isLoggingIn = true
        loginError = nil
        defer { isLoggingIn = false }
        do {
            let response = try await account.startPhoneLogin(phone: normalizedUZPhoneInput(loginPhone), locale: settings.language.rawValue)
            loginSMSChallengeID = response.challengeID
            loginSMSCode = ""
            loginPhone = normalizedUZPhoneInput(response.phone)
            IumrahHaptics.success()
        } catch {
            loginError = smartLoginError(error)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func confirmPhoneLogin() async {
        guard !loginSMSChallengeID.isEmpty else { return }
        isLoggingIn = true
        loginError = nil
        defer { isLoggingIn = false }
        do {
            let profile = try await account.confirmPhoneLogin(
                challengeID: loginSMSChallengeID,
                code: loginSMSCode,
                locale: settings.language.rawValue
            )
            await completeAuthenticatedLogin(profile)
            resetPhoneLoginState()
            IumrahHaptics.success()
        } catch {
            loginError = smartLoginError(error)
            IumrahHaptics.error()
        }
    }


    @MainActor
    private func startGuestSMSRegistration() async {
        isRegistering = true
        loginError = nil
        defer { isRegistering = false }
        do {
            let response = try await account.startPhoneRegistration(
                phone: normalizedUZPhoneInput(registrationPhone),
                firstName: registrationFirstName.trimmingCharacters(in: .whitespacesAndNewlines),
                lastName: registrationLastName.trimmingCharacters(in: .whitespacesAndNewlines),
                locale: settings.language.rawValue
            )
            registrationSMSChallengeID = response.challengeID
            registrationSMSCode = ""
            registrationPhone = normalizedUZPhoneInput(response.phone)
            IumrahHaptics.success()
        } catch {
            loginError = smartLoginError(error)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func confirmGuestSMSRegistration() async {
        guard !registrationSMSChallengeID.isEmpty else { return }
        isRegistering = true
        loginError = nil
        defer { isRegistering = false }
        do {
            let profile = try await account.confirmPhoneRegistration(
                challengeID: registrationSMSChallengeID,
                code: registrationSMSCode,
                locale: settings.language.rawValue
            )
            await completeAuthenticatedLogin(profile)
            registrationPassword = ""
            registrationPasswordConfirm = ""
            resetPhoneRegistrationState()
            IumrahHaptics.success()
        } catch {
            loginError = smartLoginError(error)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func startGuestEmailRegistration() async {
        isRegistering = true
        loginError = nil
        registrationEmailIssue = nil
        defer { isRegistering = false }
        do {
            let response = try await IumrahAccountActivationBridge().startEmailRegistration(
                email: registrationEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                locale: settings.language.rawValue
            )
            registrationEmailChallengeID = response.challengeID
            registrationEmailCode = ""
            IumrahHaptics.success()
        } catch {
            if let issue = serverIssueForRegistrationEmail(error) {
                registrationEmailIssue = issue
                loginError = nil
            } else {
                loginError = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
            }
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func confirmGuestEmailRegistration() async {
        guard !registrationEmailChallengeID.isEmpty else { return }
        isRegistering = true
        loginError = nil
        registrationEmailIssue = nil
        defer { isRegistering = false }
        do {
            let response = try await IumrahAccountActivationBridge().confirmEmailRegistration(
                challengeID: registrationEmailChallengeID,
                code: registrationEmailCode,
                firstName: registrationFirstName.trimmingCharacters(in: .whitespacesAndNewlines),
                lastName: registrationLastName.trimmingCharacters(in: .whitespacesAndNewlines),
                locale: settings.language.rawValue
            )
            // Establish the normal app session through IumrahAccountStore so Keychain,
            // push registration and trip restore follow the same path as every login.
            let profile = await account.acceptVerifiedSession(response, locale: settings.language.rawValue)
            await completeAuthenticatedLogin(profile)
            registrationPassword = ""
            registrationPasswordConfirm = ""
            registrationEmailCode = ""
            IumrahHaptics.success()
        } catch {
            loginError = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
            IumrahHaptics.error()
        }
    }

    private func prepareAppleSignIn(_ request: ASAuthorizationAppleIDRequest) {
        do {
            appleNonce = try IumrahAppleSignInSupport.prepare(request)
            isAppleSigningIn = true
            loginError = nil
        } catch {
            loginError = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
        }
    }

    private func completeAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        Task { @MainActor in
            defer { isAppleSigningIn = false }
            do {
                let authorization = try result.get()
                let credential = try IumrahAppleSignInSupport.credential(from: authorization, nonce: appleNonce)
                let profile = try await account.signInWithApple(credential, locale: settings.language.rawValue)
                await completeAuthenticatedLogin(profile)
                IumrahHaptics.success()
            } catch let error as ASAuthorizationError where error.code == .canceled {
                loginError = nil
            } catch {
                loginError = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
                IumrahHaptics.error()
            }
        }
    }

    private func startGoogleSignIn() {
        guard !isGoogleSigningIn, !isAppleSigningIn, !isLoggingIn else { return }
        isGoogleSigningIn = true
        loginError = nil
        Task { @MainActor in
            defer { isGoogleSigningIn = false }
            do {
                let credential = try await IumrahGoogleSignInSupport.signIn()
                let profile = try await account.signInWithGoogle(credential, locale: settings.language.rawValue)
                await completeAuthenticatedLogin(profile)
                IumrahHaptics.success()
            } catch where IumrahGoogleSignInSupport.isCancellation(error) {
                loginError = nil
            } catch {
                loginError = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
                IumrahHaptics.error()
            }
        }
    }

    @MainActor
    private func completeAuthenticatedLogin(_ profile: IumrahAccountProfile) async {
        bookings.setAccountToken(account.bearerToken, owner: account.iumrahID)
        if let token = account.bearerToken {
            await bookings.restoreAccountTrips(token: token)
            await bookings.refreshAll()
        }
        applyProfileToLocalSettings(profile)
        loadProfileDraftIfNeeded(force: true, profile: profile)
        await refreshPublicIdentityLink()
    }

    @MainActor
    private func refreshPublicIdentityLink() async {
        guard account.isAuthenticated, let profile = account.account, let token = account.bearerToken else {
            identityPublicURL = nil
            identityLinkOwner = nil
            identityLinkDate = nil
            return
        }
        if identityLinkOwner == token, let date = identityLinkDate, Date().timeIntervalSince(date) < 60 { return }
        if identityLinkOwner != token { identityPublicURL = nil }
        do {
            let link = try await account.publicIdentityLink()
            guard account.bearerToken == token, !Task.isCancelled else { return }
            identityPublicURL = link.url
            identityLinkOwner = token
            identityLinkDate = Date()
        } catch {
            guard account.bearerToken == token, !Task.isCancelled else { return }
            // The signed link is a convenience layer. Keep the identity card usable even
            // if this endpoint is temporarily unavailable; the fallback page itself does
            // not expose private trip data without a valid signature.
            identityPublicURL = fallbackIdentityURL(profile.iumrahID)
        }
    }

    @MainActor
    private func saveProfile(dismissAfterSave: Bool = false) async {
        isSavingProfile = true
        profileMessage = nil
        defer { isSavingProfile = false }
        do {
            let profile = try await account.updateProfile(
                firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                phone: phone.trimmingCharacters(in: .whitespacesAndNewlines),
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                telegram: telegram.trimmingCharacters(in: .whitespacesAndNewlines),
                whatsapp: whatsapp.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            applyProfileToLocalSettings(profile)
            profileMessage = savedText
            IumrahHaptics.success()
            if dismissAfterSave { showProfileEditor = false }
        } catch {
            profileMessage = L10n.error(error, settings.language)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func refreshAccountContent() async {
        bookings.setAccountToken(account.bearerToken, owner: account.iumrahID)
        if let token = account.bearerToken {
            await bookings.restoreAccountTrips(token: token)
            await bookings.refreshAll()
        }

        // Revalidate the entire push chain instead of checking only the iOS permission.
        // This catches the common "notifications enabled but nothing arrives" case where
        // APNs has a token but the booking/provider registration is not ready.
        await push.refreshAndRegisterIfAllowed()
        if let deviceToken = push.deviceToken, !deviceToken.isEmpty {
            await bookings.syncPushSubscriptions(deviceToken: deviceToken, locale: settings.language.rawValue)
        }
        await clientNotifications.sync(
            deviceToken: push.deviceToken,
            accountToken: account.bearerToken,
            hasTrip: !bookings.sessions.isEmpty,
            locale: settings.language.rawValue
        )
    }

    @MainActor
    private func loadProfileDraftIfNeeded(force: Bool, profile explicit: IumrahAccountProfile? = nil) {
        guard let profile = explicit ?? account.account else { return }
        if !force, profileLoadedForID == profile.iumrahID { return }
        profileLoadedForID = profile.iumrahID
        firstName = profile.firstName
        lastName = profile.lastName
        phone = profile.phone
        email = profile.email
        telegram = profile.telegram
        whatsapp = profile.whatsapp
    }

    @MainActor
    private func applyProfileToLocalSettings(_ profile: IumrahAccountProfile) {
        settings.firstName = profile.firstName
        settings.lastName = profile.lastName
        settings.phone = profile.phone
        settings.email = profile.email
        settings.telegram = profile.telegram
        settings.whatsapp = profile.whatsapp.isEmpty ? profile.phone : profile.whatsapp
    }

    @MainActor
    private func refreshNotificationStatus() async {
        let value = await UNUserNotificationCenter.current().notificationSettings()
        notificationStatus = value.authorizationStatus
    }

    private var savedText: String { tr("Saved", "Сохранено", "Saqlandi", "Сақланди") }

    private func displayName(_ profile: IumrahAccountProfile) -> String {
        let value = profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty { return value }
        let fallback = [profile.firstName, profile.lastName].filter { !$0.isEmpty }.joined(separator: " ")
        return fallback.isEmpty ? tr("Pilgrim", "Паломник", "Ziyoratchi", "Зиёратчи") : fallback
    }

    private func normalizedID(_ value: String) -> String {
        let digits = value.filter(\.isNumber)
        guard !digits.isEmpty else { return value }
        if digits.count >= 8 { return digits }
        return String(repeating: "0", count: 8 - digits.count) + digits
    }

    private func nonBlank(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func normalizedUZPhoneInput(_ raw: String) -> String {
        let digits = String(raw.filter(\.isNumber).prefix(12))
        return digits.isEmpty ? "" : "+" + digits
    }

    @ViewBuilder
    private func fieldIssueView(_ issue: IumrahFieldIssue) -> some View {
        Text(issue.message)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(issue.tone.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var loginEmailFieldIssue: IumrahFieldIssue? {
        if let loginEmailServerIssue { return loginEmailServerIssue }
        return emailFieldIssue(for: loginEmail)
    }

    private var registrationEmailFieldIssue: IumrahFieldIssue? {
        if let registrationEmailIssue { return registrationEmailIssue }
        return emailFieldIssue(for: registrationEmail)
    }

    private func emailFieldIssue(for raw: String) -> IumrahFieldIssue? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return nil }
        if value.contains(" ") {
            return IumrahFieldIssue(
                message: tr(
                    "Email must not contain spaces.",
                    "Email не должен содержать пробелы.",
                    "Email ichida bo‘sh joy bo‘lmasligi kerak.",
                    "Email ичида бўш жой бўлмаслиги керак."
                ),
                tone: .error
            )
        }
        if !value.contains("@") {
            return IumrahFieldIssue(
                message: tr(
                    "Add @ to the email address.",
                    "Добавьте @ в адрес email.",
                    "Email manziliga @ qo‘shing.",
                    "Email манзилига @ қўшинг."
                ),
                tone: .warning
            )
        }
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        if parts.count != 2 || parts[0].isEmpty || parts[1].isEmpty {
            return IumrahFieldIssue(
                message: tr(
                    "Check the email format.",
                    "Проверьте формат email.",
                    "Email formatini tekshiring.",
                    "Email форматини текширинг."
                ),
                tone: .error
            )
        }
        if !parts[1].contains(".") {
            return IumrahFieldIssue(
                message: tr(
                    "Add a domain such as .com or .uz.",
                    "Добавьте домен, например .com или .uz.",
                    "Masalan .com yoki .uz domenini qo‘shing.",
                    "Масалан .com ёки .uz доменини қўшинг."
                ),
                tone: .warning
            )
        }
        let domainPieces = parts[1].split(separator: ".")
        if domainPieces.last?.count ?? 0 < 2 {
            return IumrahFieldIssue(
                message: tr(
                    "The email domain looks incomplete.",
                    "Домен email выглядит неполным.",
                    "Email domeni to‘liq emasga o‘xshaydi.",
                    "Email домени тўлиқ эмасга ўхшайди."
                ),
                tone: .error
            )
        }
        return nil
    }

    private func smartLoginError(_ error: Error) -> String {
        if case APIError.server(_, let message) = error {
            let code = message.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            switch code {
            case "INVALID_CREDENTIALS":
                if guestAuthMethod == .sms {
                    return tr(
                        "We could not verify this phone sign-in. Check the number or code and try again.",
                        "Не удалось подтвердить вход по телефону. Проверьте номер или код и попробуйте снова.",
                        "Telefon orqali kirishni tasdiqlab bo‘lmadi. Raqam yoki kodni tekshirib, qayta urinib ko‘ring.",
                        "Телефон орқали киришни тасдиқлаб бўлмади. Рақам ёки кодни текшириб, қайта уриниб кўринг."
                    )
                }
                return tr(
                    "The account was not found or the password is incorrect.",
                    "Аккаунт не найден или пароль введён неверно.",
                    "Akkaunt topilmadi yoki parol noto‘g‘ri kiritildi.",
                    "Аккаунт топилмади ёки парол нотўғри киритилди."
                )
            case "VERIFICATION_CODE_INVALID":
                return tr(
                    "The SMS code is incorrect or has expired.",
                    "SMS-код неверный или уже истёк.",
                    "SMS kod noto‘g‘ri yoki muddati tugagan.",
                    "SMS код нотўғри ёки муддати тугаган."
                )
            case "PHONE_INVALID":
                return tr(
                    "Enter a valid Uzbekistan phone number.",
                    "Введите корректный номер Узбекистана.",
                    "To‘g‘ri O‘zbekiston telefon raqamini kiriting.",
                    "Тўғри Ўзбекистон телефон рақамини киритинг."
                )
            case "SMS_RATE_LIMITED":
                return tr(
                    "Too many SMS attempts. Please wait a little and try again.",
                    "Слишком много попыток по SMS. Подождите немного и попробуйте снова.",
                    "SMS urinishlari juda ko‘p bo‘ldi. Biroz kutib, yana urinib ko‘ring.",
                    "SMS уринишлари жуда кўп бўлди. Бироз кутиб, яна уриниб кўринг."
                )
            case "PHONE_ACCOUNT_NOT_FOUND":
                return tr(
                    "No iumrah account is linked to this phone yet. Switch to Register to create one.",
                    "К этому номеру пока не привязан аккаунт iumrah. Переключитесь на «Регистрация», чтобы создать его.",
                    "Bu raqamga hali iumrah akkaunti ulanmagan. Akkaunt yaratish uchun Ro‘yxatdan o‘tishga o‘ting.",
                    "Бу рақамга ҳали iumrah аккаунти уланмаган. Аккаунт яратиш учун Рўйхатдан ўтишга ўтинг."
                )
            case "PHONE_ALREADY_CONNECTED", "ACCOUNT_ALREADY_ACTIVE":
                return tr(
                    "This phone already belongs to an iumrah account. Switch to Sign in and use the SMS code.",
                    "Этот номер уже привязан к аккаунту iumrah. Переключитесь на «Вход» и войдите по SMS-коду.",
                    "Bu raqam allaqachon iumrah akkauntiga ulangan. Kirish bo‘limiga o‘tib SMS kodi bilan kiring.",
                    "Бу рақам аллақачон iumrah аккаунтига уланган. Кириш бўлимига ўтиб SMS коди билан киринг."
                )
            case "SMS_DELIVERY_NOT_CONFIGURED", "SMS_DELIVERY_UNAVAILABLE":
                return tr(
                    "The SMS service could not send the code right now. Please try again shortly.",
                    "Сейчас SMS-сервис не смог отправить код. Попробуйте ещё раз через некоторое время.",
                    "SMS xizmati hozir kodni yubora olmadi. Birozdan so‘ng yana urinib ko‘ring.",
                    "SMS хизмати ҳозир кодни юбора олмади. Бироздан сўнг яна уриниб кўринг."
                )
            case "PASSWORD_TOO_WEAK":
                return tr(
                    "Create a password with at least 8 characters.",
                    "Создайте пароль минимум из 8 символов.",
                    "Kamida 8 ta belgidan iborat parol yarating.",
                    "Камида 8 та белгидан иборат парол яратинг."
                )
            default:
                break
            }
        }
        return IumrahAccountSecurityCopy.message(for: error, language: settings.language)
    }

    private func serverIssueForRegistrationEmail(_ error: Error) -> IumrahFieldIssue? {
        guard case APIError.server(_, let message) = error else { return nil }
        let code = message.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch code {
        case "EMAIL_INVALID":
            return IumrahFieldIssue(
                message: tr(
                    "Enter a real email address to continue.",
                    "Введите реальный email-адрес, чтобы продолжить.",
                    "Davom etish uchun haqiqiy email manzilini kiriting.",
                    "Давом этиш учун ҳақиқий email манзилини киритинг."
                ),
                tone: .error
            )
        case "EMAIL_ALREADY_CONNECTED":
            return IumrahFieldIssue(
                message: tr(
                    "This email is already linked to another iumrah account.",
                    "Этот email уже привязан к другому аккаунту iumrah.",
                    "Bu email allaqachon boshqa iumrah akkauntiga ulangan.",
                    "Бу email аллақачон бошқа iumrah аккаунтига уланган."
                ),
                tone: .error
            )
        default:
            return nil
        }
    }

    private func resetPhoneLoginState() {
        loginSMSChallengeID = ""
        loginSMSCode = ""
    }


    private func resetPhoneRegistrationState() {
        registrationSMSChallengeID = ""
        registrationSMSCode = ""
    }

    private func copyIdentityID(_ profile: IumrahAccountProfile) {
        let message = tr("iumrah ID copied.", "iumrah ID скопирован.", "iumrah ID nusxalandi.", "iumrah ID нусхаланди.")
        UIPasteboard.general.string = normalizedID(profile.iumrahID)
        identityCopyMessage = message
        IumrahHaptics.success()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            if identityCopyMessage == message {
                identityCopyMessage = nil
            }
        }
    }

    private func fallbackIdentityURL(_ value: String) -> String {
        "https://iumrah.app/id/\(normalizedID(value))"
    }

    private func prepareIdentityRevealIfNeeded(_ rawID: String?, force: Bool = false) {
        guard let rawID, !rawID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            identityRevealProgress = 0
            return
        }

        let id = normalizedID(rawID)
        let key = "iumrah.identity-card.revealed.\(id)"
        if !force, UserDefaults.standard.bool(forKey: key) {
            identityRevealProgress = 1
            return
        }

        identityCardFlipped = false
        identityRevealProgress = 0

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            withAnimation(.easeInOut(duration: 1.45)) {
                identityRevealProgress = 1
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) {
                IumrahHaptics.success()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.55) {
                UserDefaults.standard.set(true, forKey: key)
            }
        }
    }

    @MainActor
    private func addIdentityToWallet() async {
        guard !isLoadingWalletPass else { return }
        guard PKPassLibrary.isPassLibraryAvailable() else {
            walletAlertMessage = tr(
                "Apple Wallet is not available on this device.",
                "Apple Wallet недоступен на этом устройстве.",
                "Apple Wallet bu qurilmada mavjud emas.",
                "Apple Wallet бу қурилмада мавжуд эмас."
            )
            return
        }

        isLoadingWalletPass = true
        defer { isLoadingWalletPass = false }

        do {
            let data = try await account.walletPassData()
            let pass = try PKPass(data: data)
            walletPass = pass
            showWalletPassSheet = true
            IumrahHaptics.soft()
        } catch {
            walletAlertMessage = walletErrorText(error)
            IumrahHaptics.error()
        }
    }

    private func walletErrorText(_ error: Error) -> String {
        if case APIError.server(_, let message) = error,
           message == "WALLET_PASS_NOT_CONFIGURED" {
            return tr(
                "iumrah ID for Apple Wallet is being activated on the server. Please try again later.",
                "iumrah ID для Apple Wallet ещё активируется на сервере. Попробуйте немного позже.",
                "Apple Wallet uchun iumrah ID serverda faollashtirilmoqda. Birozdan keyin qayta urinib ko‘ring.",
                "Apple Wallet учун iumrah ID серверда фаоллаштирилмоқда. Бироздан кейин қайта уриниб кўринг."
            )
        }
        return tr(
            "We could not prepare the Wallet pass right now. Please try again.",
            "Сейчас не удалось подготовить карту для Wallet. Попробуйте ещё раз.",
            "Hozir Wallet kartasini tayyorlab bo‘lmadi. Qayta urinib ko‘ring.",
            "Ҳозир Wallet картасини тайёрлаб бўлмади. Қайта уриниб кўринг."
        )
    }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ cyrl: String) -> String {
        switch settings.language {
        case .russian: return ru
        case .english, .turkish, .indonesian, .malay, .arabic: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return cyrl
        }
    }
}
