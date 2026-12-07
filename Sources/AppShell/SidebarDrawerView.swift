import SwiftUI
import NavigationOverlayKit

/// One persistent overlay around all five compact root tabs. The library owns motion,
/// blur, edge gestures, accessibility focus and dismissal. No replacement TabView.
struct SidebarDrawerHost<Content: View>: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @State private var destination: SidebarDestination?
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    private var configuration: OverlayConfiguration {
        var value = OverlayConfiguration.reference
        // Leave native interactive Back and immersive ritual controls alone.
        value.edgeSwipeEnabled = !chrome.isInternalNavigationActive && !chrome.isImmersiveMode
        return value
    }

    var body: some View {
        NavigationOverlay(isPresented: $chrome.isSidebarOpen, configuration: configuration) {
            content
        } menu: {
            SidebarDrawerView(open: present)
        } closedControls: {
            EmptyView() // Existing native TabView retains ownership of its bar.
        } openControls: {
            SidebarBottomControls()
                .padding(.horizontal, 20).padding(.bottom, 8)
        }
        .onChange(of: chrome.currentTab) { _, _ in chrome.closeSidebar() }
        .onChange(of: chrome.isImmersiveMode) { _, value in if value { chrome.closeSidebar() } }
        .sheet(item: $destination) { route in
            NavigationStack {
                SidebarDestinationView(route: route)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) {
                        Button { destination = nil } label: { Image(systemName: "xmark") }
                            .accessibilityLabel(L10n.text("cancel", settings.language))
                    } }
            }
        }
    }

    private func present(_ route: SidebarDestination) {
        chrome.closeSidebar()
        destination = route
    }
}

private enum SidebarDestination: Identifiable {
    case saved(String?), hotel(HomeHotelVisit), advisor, activity, balance, benefits, friends, language, appearance, security, data, about
    var id: String {
        switch self {
        case .saved(let id): return "saved:" + (id ?? "all")
        case .hotel(let visit): return "hotel:" + visit.id
        case .advisor: return "advisor"
        case .activity: return "activity"
        case .balance: return "balance"
        case .benefits: return "benefits"
        case .friends: return "friends"
        case .language: return "language"
        case .appearance: return "appearance"
        case .security: return "security"
        case .data: return "data"
        case .about: return "about"
        }
    }
}

private struct SidebarDestinationView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    let route: SidebarDestination
    @ViewBuilder var body: some View {
        switch route {
        case .saved(let id): SavedJourneysView(initialPackageID: id)
        case .hotel(let visit):
            if HomePersonalizationStore.shared.snapshot(owner: HomePersonalizationStore.owner(account)).hotels.contains(where: { $0 == visit }) {
                HomeRecentHotelDestination(visit: visit)
            } else { EmptyView() }
        case .advisor: ScrollView { UmrahAdvisorHomeCard().padding(16) }.navigationTitle(IumrahServiceLabels.advisor(settings.language))
        case .activity: ScrollView { HomeWhyAndPreferencesSection(showsWhy: false).padding(16) }
        case .balance: if account.isAuthenticated { IumrahBalanceVisualPage(language: settings.language) }
        case .benefits: IumrahRewardsVisualPage(language: settings.language)
        case .friends: if account.isAuthenticated { IumrahFriendsVisualPage(language: settings.language) }
        case .language: IumrahLanguageSelectionSheet(currentLanguage: settings.language)
        case .appearance: IumrahAppearanceView()
        case .security: if account.isAuthenticated { IumrahAccountSecurityView() }
        case .data: if account.isAuthenticated { IumrahUserDataView() }
        case .about: WhyIumrahView()
        }
    }
}

private struct SidebarDrawerView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @ObservedObject private var history = HomePersonalizationStore.shared
    @State private var saved: [TripSummarySavedReceipt] = []
    let open: (SidebarDestination) -> Void
    private var recent: HomeActivitySnapshot { history.snapshot(owner: HomePersonalizationStore.owner(account)) }
    private func t(_ r: String, _ e: String, _ u: String, _ c: String) -> String { IumrahServiceLabels.text(settings.language, r, e, u, c) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.bottom, 16)
                OverlaySidebarRow(t("Мои поездки", "My trips", "Safarlarim", "Сафарларим"), systemImage: "suitcase", style: .primary) { navigate(.booking) }
                OverlaySidebarRow(t("Умра-гид", "Umrah guide", "Umra gidi", "Умра гиди"), systemImage: "headphones", style: .primary) { open(.advisor) }
                OverlaySidebarRow(t("Поддержка", "Support", "Yordam", "Ёрдам"), systemImage: "bubble.left.and.bubble.right", style: .primary) { navigate(.care) }

                OverlaySidebarHeading(t("Закреплённое", "Pinned", "Mahkamlangan", "Маҳкамланган"))
                // Saved offers are the existing device-local saved journeys; no invented records.
                ForEach(saved.prefix(2), id: \.packageID) { receipt in
                    OverlaySidebarRow(savedTitle(receipt), systemImage: "bookmark") { open(.saved(receipt.packageID)) }
                }
                if saved.isEmpty {
                    Text(t("Нет сохранённых поездок", "No saved trips", "Saqlangan safarlar yo‘q", "Сақланган сафарлар йўқ"))
                        .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 8)
                }
                OverlaySidebarRow(t("Показать все", "Show all", "Barchasini ko‘rish", "Барчасини кўриш"), systemImage: "chevron.down") { open(.saved(nil)) }
                    .foregroundStyle(.secondary)

                OverlaySidebarHeading(t("Недавнее", "Recent", "So‘nggi", "Сўнгги"))
                if let trip = recent.flightSearch {
                    OverlaySidebarRow("\(trip.originCode) — \(trip.outboundDestinationCode)") { chrome.resumeSidebarActivity(.flight(trip)) }
                }
                if let draft = recent.smart {
                    OverlaySidebarRow(IumrahServiceLabels.smart(settings.language) + " · " + String(draft.preferences.duration) + " " + t("дн.", "days", "kun", "кун")) { chrome.resumeSidebarActivity(.smart(draft)) }
                }
                ForEach(recent.hotels.prefix(3)) { visit in
                    OverlaySidebarRow(visit.hotel.name) { open(.hotel(visit)) }
                }
                if recent.flightSearch == nil && recent.smart == nil && recent.hotels.isEmpty {
                    Text(t("Пока нет недавних действий", "No recent activity yet", "Hozircha tarix yo‘q", "Ҳозирча тарих йўқ"))
                        .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 8)
                } else {
                    OverlaySidebarRow(t("Вся история", "All activity", "Barcha tarix", "Барча тарих")) { chrome.closeSidebar(); chrome.openHomeActivity() }
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 104)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityIdentifier("iumrah.sidebar.content")
        .onChange(of: chrome.isSidebarOpen, initial: true) { _, shown in
            if shown { saved = TripSummaryOwnerCredential.all().map { $0.1 }.filter { $0.status != "converted" } }
        }
        .onChange(of: account.iumrahID) { _, _ in chrome.closeSidebar(); saved = [] }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(colorScheme == .dark ? "HeaderWordmarkDark" : "HeaderWordmarkLight")
                .resizable().renderingMode(.template).scaledToFit().foregroundStyle(.primary)
                .frame(width: 112, height: 38, alignment: .leading).accessibilityLabel("iumrah")
            Spacer(minLength: 0)
            Menu {
                Button(t("Язык", "Language", "Til", "Тил")) { open(.language) }
                Button(t("Оформление", "Appearance", "Ko‘rinish", "Кўриниш")) { open(.appearance) }
                Button(t("Управление рекомендациями", "Manage recommendations", "Tavsiyalarni boshqarish", "Тавсияларни бошқариш")) { open(.activity) }
                Button(IumrahServiceLabels.rewards(settings.language)) { if account.isAuthenticated { open(.benefits) } else { navigate(.account) } }
                if account.isAuthenticated {
                    Button(t("Баланс", "Balance", "Balans", "Баланс")) { open(.balance) }
                    Button(t("Приглашения", "Referrals", "Takliflar", "Таклифлар")) { open(.friends) }
                    Button(t("Безопасность", "Security", "Xavfsizlik", "Хавфсизлик")) { open(.security) }
                    Button(t("Личные данные", "Personal data", "Shaxsiy ma’lumotlar", "Шахсий маълумотлар")) { open(.data) }
                }
                Button(t("Мобильный интернет", "Mobile internet", "Mobil internet", "Мобил интернет")) { chrome.presentESIM() }
                Button(t("Уведомления", "Notifications", "Bildirishnomalar", "Билдиришномалар")) { chrome.openNotifications() }
                Button(t("О проекте", "About", "Loyiha haqida", "Лойиҳа ҳақида")) { open(.about) }
                if let url = URL(string: "https://iumrah.app") { ShareLink(item: url) }
            } label: { Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44) }
            .accessibilityLabel(t("Настройки", "Settings", "Sozlamalar", "Созламалар"))
            Button { chrome.closeSidebar() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 44, height: 44)
            }.buttonStyle(.plain).accessibilityLabel(L10n.text("cancel", settings.language))
        }
        .foregroundStyle(.primary)
    }

    private func navigate(_ tab: AppTab) { chrome.closeSidebar(); chrome.navigate(to: tab) }
    private func savedTitle(_ receipt: TripSummarySavedReceipt) -> String {
        if let package = receipt.package {
            return t("Умра", "Umrah", "Umra", "Умра") + " · " + package.input.startDate
        }
        return t("Сохранённая поездка", "Saved trip", "Saqlangan safar", "Сақланган сафар")
    }
}

private struct SidebarBottomControls: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    private func t(_ r: String, _ e: String, _ u: String, _ c: String) -> String { IumrahServiceLabels.text(settings.language, r, e, u, c) }
    var body: some View {
        HStack(spacing: 10) {
            Button {
                chrome.closeSidebar(); chrome.startNewTrip()
            } label: {
                Text(t("Создать поездку", "Create trip", "Safar yaratish", "Сафар яратиш"))
                    .font(.body.weight(.semibold)).lineLimit(2).multilineTextAlignment(.center)
                    .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(Color(uiColor: .systemBackground))
                    .background(Color.primary, in: Capsule())
            }.buttonStyle(.plain)
            HStack(spacing: 0) {
                Button { chrome.closeSidebar(); chrome.openUmrahPlan() } label: { Image(systemName: "magnifyingglass").frame(width: 44, height: 50) }
                    .accessibilityLabel(t("Поиск", "Search", "Qidiruv", "Қидирув"))
                Button { chrome.closeSidebar(); chrome.navigate(to: .account) } label: { Image(systemName: "person.crop.circle").frame(width: 44, height: 50) }
                    .accessibilityLabel(AppTab.account.title(for: settings.language))
            }.font(.system(size: 20, weight: .medium)).buttonStyle(.plain)
                .iumrahGlass(in: Capsule(), interactive: true, chrome: true)
        }
        .foregroundStyle(.primary)
        .accessibilityIdentifier("iumrah.sidebar.controls")
    }
}
