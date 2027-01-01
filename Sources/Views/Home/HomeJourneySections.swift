import SwiftUI

/// Keep the service identifiers shared with the details screen. The order of the
/// reference page is independent of the eight cards in the public storefront.
struct HomeJourneyServicesSection: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore

    private static let orderedServices: [IumrahServiceKind] = [
        .visa, .flights, .hotels, .transfer, .haramain, .guide, .ziyarat, .digital
    ]

    var body: some View {
        let language = settings.language
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            IumrahHomeSectionHeader(
                title: IumrahNavigationCopy.text(language,
                    "Всё для вашего путешествия", "Everything for your journey",
                    "Safaringiz uchun hamma narsa", "Сафарингиз учун ҳамма нарса",
                    "كل ما تحتاجه لرحلتك", "Seyahatiniz için her şey",
                    "Semua untuk perjalanan Anda", "Segalanya untuk perjalanan anda"),
                subtitle: IumrahNavigationCopy.text(language,
                    "Что входит в наши сервисы", "What our services include",
                    "Xizmatlarimizga nimalar kiradi", "Хизматларимизга нималар киради",
                    "ما الذي تتضمنه خدماتنا", "Hizmetlerimizin kapsamı",
                    "Cakupan layanan kami", "Apa yang termasuk dalam perkhidmatan kami")
            )
            IumrahHomeStorefrontShelf {
                ForEach(Self.orderedServices) { kind in
                    serviceLink(kind)
                        .buttonStyle(IumrahDashboardPressStyle())
                        .accessibilityIdentifier("iumrah.home.service.\(kind.rawValue)")
                }
            }
        }
        .accessibilityIdentifier("iumrah.home.dashboard.services")
    }

    @ViewBuilder
    private func serviceLink(_ kind: IumrahServiceKind) -> some View {
        switch kind {
        case .visa, .haramain:
            NavigationLink { IumrahServicesView(initialService: kind) } label: { card(kind) }
        case .flights:
            Button { chrome.openHotels(board: .flights) } label: { card(kind) }
        case .hotels:
            Button { chrome.openHotels(board: .hotels) } label: { card(kind) }
        case .transfer:
            Button { chrome.openHotels(board: .transfer) } label: { card(kind) }
        case .guide:
            Button { chrome.openHotels(board: .guide) } label: { card(kind) }
        case .ziyarat:
            NavigationLink { ZiyaratJourneyView() } label: { card(kind) }
        case .digital:
            NavigationLink { ESIMView() } label: { card(kind) }
        case .support:
            Button { chrome.navigate(to: .care) } label: { card(kind) }
        }
    }

    private func card(_ kind: IumrahServiceKind) -> some View {
        let copy = IumrahServicesCopy.content(kind, language: settings.language)
        let image: String = switch kind {
        case .hotels: "IumrahHotelsShowcaseHero"
        case .guide: "IumrahCareTeamHero"
        default: kind.imageName
        }
        let title: String = switch kind {
        case .haramain: IumrahNavigationCopy.text(settings.language,
            "Поезда", "Trains", "Poyezdlar", "Поездлар", "القطارات", "Trenler", "Kereta", "Kereta api")
        case .digital: "eSIM"
        default: copy.name
        }
        return IumrahHomeStorefrontCard(image: image, eyebrow: copy.category, title: title, subtitle: copy.short)
    }
}

struct HomeProductsSection: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @AppStorage("iumrah.umrahFlow.guideLanguage") private var savedLanguageCode = ""
    @State private var selectedLanguage: UmrahGuideLanguage = .uzbek
    @State private var showLanguages = false
    @State private var confirmedLanguage: UmrahGuideLanguage?
    @State private var guideLanguage: UmrahGuideLanguage?
    let onOpenSmart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            IumrahHomeSectionHeader(title: IumrahNavigationCopy.text(settings.language,
                "Наши продукты", "Our products", "Mahsulotlarimiz", "Маҳсулотларимиз",
                "منتجاتنا", "Ürünlerimiz", "Produk kami", "Produk kami"))
            IumrahHomeStorefrontShelf {
                SmartConfiguratorHomeCard(onOpen: onOpenSmart)
                Button {
                    selectedLanguage = UmrahGuideLanguage(rawValue: savedLanguageCode) ?? .preferred(for: settings.language)
                    showLanguages = true
                } label: {
                    IumrahHomeOrbitCard(title: IumrahServiceLabels.advisor(settings.language), artwork: .voiceGuide)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("iumrah.home.products.voiceGuide")
            }
        }
        // The sheet owns the language decision. Never start playback or a guide
        // load because a card scrolled into view, or if the sheet was cancelled.
        .sheet(isPresented: $showLanguages, onDismiss: {
            guideLanguage = confirmedLanguage
            confirmedLanguage = nil
        }) {
            UmrahLanguagesSheet(selection: $selectedLanguage) { language in
                savedLanguageCode = language.rawValue
                confirmedLanguage = language
                showLanguages = false
            }
        }
        .fullScreenCover(item: $guideLanguage) { language in
            NavigationStack { UmrahFlowRootView(initialStage: .start, guideLanguage: language) }
        }
        .accessibilityIdentifier("iumrah.home.products")
    }
}
