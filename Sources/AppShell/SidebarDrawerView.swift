import SwiftUI

struct SidebarDrawerHost<Content: View>: View {
    @EnvironmentObject private var chrome: AppChromeStore
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                content
                    .allowsHitTesting(!chrome.isSidebarOpen)
                    .scaleEffect(chrome.isSidebarOpen ? 0.985 : 1, anchor: .trailing)

                if chrome.isSidebarOpen {
                    Color.black.opacity(0.28)
                        .ignoresSafeArea()
                        .transition(.opacity)
                        .onTapGesture { chrome.closeSidebar() }
                }

                SidebarDrawerView()
                    .frame(width: min(proxy.size.width * 0.74, 360))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .offset(x: chrome.isSidebarOpen ? 0 : -min(proxy.size.width * 0.78, 380))
                    .shadow(color: .black.opacity(chrome.isSidebarOpen ? 0.22 : 0), radius: 30, x: 12)
                    .allowsHitTesting(chrome.isSidebarOpen)
                    .accessibilityHidden(!chrome.isSidebarOpen)
            }
            .animation(.spring(response: 0.34, dampingFraction: 0.88), value: chrome.isSidebarOpen)
        }
    }
}

struct SidebarDrawerView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @State private var destination: Destination?
    private enum Destination: String, Identifiable {
        case saved, activity, balance, benefits, friends, language, appearance, security, data, about, advisor
        var id: String { rawValue }
    }
    private func t(_ r: String, _ e: String, _ u: String, _ c: String) -> String { IumrahServiceLabels.text(settings.language, r, e, u, c) }
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(colorScheme == .dark ? "HeaderWordmarkDark" : "HeaderWordmarkLight").resizable().scaledToFit().frame(width: 150, height: 44, alignment: .leading).accessibilityLabel("iumrah")
                Spacer()
                IumrahGlassIconButton(systemName: "xmark", size: 44, accessibilityLabel: L10n.text("cancel", settings.language)) { chrome.closeSidebar() }
            }.padding(.top, 16)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    Button { chrome.closeSidebar(); chrome.navigate(to: .account) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.circle").font(.system(size: 40))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(account.isAuthenticated ? t("Личный аккаунт", "Your account", "Shaxsiy hisob", "Шахсий ҳисоб") : t("Войти в аккаунт", "Sign in", "Hisobga kirish", "Ҳисобга кириш")).font(.headline)
                                Text("iumrah ID").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.secondary)
                        }.padding(14).background(Color.iumrahPageBackground, in: RoundedRectangle(cornerRadius: 24))
                    }.buttonStyle(.plain)
                    section("person", t("Личное пространство", "Personal space", "Shaxsiy makon", "Шахсий макон"))
                    row("bookmark", t("Сохранённые путешествия", "Saved journeys", "Saqlangan safarlar", "Сақланган сафарлар")) { open(.saved) }
                    row("clock", t("Недавние действия", "Recent activity", "So‘nggi harakatlar", "Сўнгги ҳаракатлар")) { chrome.closeSidebar(); chrome.openHomeActivity() }
                    row("clock.arrow.circlepath", t("Управление рекомендациями", "Manage recommendations", "Tavsiyalarni boshqarish", "Тавсияларни бошқариш")) { open(.activity) }
                    if account.isAuthenticated {
                        row("folder", t("Личные данные", "Personal data", "Shaxsiy ma’lumotlar", "Шахсий маълумотлар")) { open(.data) }
                        row("wallet.bifold", t("Баланс и платежи", "Balance and payments", "Balans va to‘lovlar", "Баланс ва тўловлар")) { open(.balance) }
                        row("gift", IumrahServiceLabels.rewards(settings.language)) { open(.benefits) }
                        row("person.2", t("Приглашения", "Referrals", "Takliflar", "Таклифлар")) { open(.friends) }
                    } else { row("gift", IumrahServiceLabels.rewards(settings.language)) { chrome.closeSidebar(); chrome.navigate(to: .account) } }
                    row("bell", t("Уведомления", "Notifications", "Bildirishnomalar", "Билдиришномалар")) { chrome.openNotifications() }
                    Divider()
                    section("gearshape", t("Настройки", "Settings", "Sozlamalar", "Созламалар"))
                    row("globe", t("Язык", "Language", "Til", "Тил")) { open(.language) }
                    row("circle.lefthalf.filled", t("Оформление", "Appearance", "Ko‘rinish", "Кўриниш")) { open(.appearance) }
                    if account.isAuthenticated { row("shield", t("Безопасность", "Security", "Xavfsizlik", "Хавфсизлик")) { open(.security) } }
                    Divider()
                    section("questionmark.circle", t("Помощь и информация", "Help and information", "Yordam va ma’lumot", "Ёрдам ва маълумот"))
                    row("headphones", IumrahServiceLabels.advisor(settings.language)) { open(.advisor) }
                    row("simcard", t("Мобильный интернет", "Mobile internet", "Mobil internet", "Мобил интернет")) { chrome.presentESIM() }
                    row("bubble.left.and.bubble.right", t("Связаться с нами", "Contact us", "Bog‘lanish", "Боғланиш")) { chrome.closeSidebar(); chrome.navigate(to: .care) }
                    row("info.circle", t("О проекте iumrah", "About iumrah", "iumrah haqida", "iumrah ҳақида")) { open(.about) }
                    if let url = URL(string: "https://iumrah.app") { ShareLink(item: url) { Label(t("Поделиться приложением", "Share app", "Ilovani ulashish", "Иловани улашиш"), systemImage: "square.and.arrow.up").font(.subheadline.weight(.medium)) }.padding(.vertical, 9) }
                    Text("iumrah").font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 16)
                }
            }
        }.padding(.horizontal, 18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.iumrahCardBackground.ignoresSafeArea())
            .sheet(item: $destination) { route in
                NavigationStack {
                    Group {
                        switch route {
                        case .saved: SavedJourneysView()
                        case .activity: ScrollView { HomeWhyAndPreferencesSection(showsWhy: false).padding(16) }.navigationTitle(t("Управление рекомендациями", "Manage recommendations", "Tavsiyalarni boshqarish", "Тавсияларни бошқариш"))
                        case .balance: IumrahBalanceVisualPage(language: settings.language)
                        case .benefits: IumrahRewardsVisualPage(language: settings.language)
                        case .friends: IumrahFriendsVisualPage(language: settings.language)
                        case .language: IumrahLanguageSelectionSheet(currentLanguage: settings.language)
                        case .appearance: IumrahAppearanceView()
                        case .security: IumrahAccountSecurityView()
                        case .data: IumrahUserDataView()
                        case .about: WhyIumrahView()
                        case .advisor: ScrollView { UmrahAdvisorHomeCard().padding(16) }.navigationTitle(IumrahServiceLabels.advisor(settings.language))
                        }
                    }.toolbar { ToolbarItem(placement: .topBarTrailing) { Button { destination = nil } label: { Image(systemName: "xmark") } } }
                }
            }
    }
    private func open(_ route: Destination) { destination = route }
    private func section(_ icon: String, _ title: String) -> some View { Label(title, systemImage: icon).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 8) }
    private func row(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 23)
                Text(title).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
            }.padding(.vertical, 9).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
