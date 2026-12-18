import SwiftUI

/// Shared geometry used by the five root tabs and the four booking stages.
/// The black hero participates in scroll layout; it is never a sticky overlay.
enum IumrahSignatureHeaderGeometry {
    static let logoWidth: CGFloat = 187.2
    static let logoHeight: CGFloat = 57.6
    static let topInset: CGFloat = 14
    static let lowerInset: CGFloat = 100
    static let bottomRadius = IumrahFoundation.Radius.hero
    static let summaryOverlap: CGFloat = 46
    static let contentHeight: CGFloat = logoHeight + topInset + lowerInset
}

/// One brand row shared by all five iPhone root tabs.
/// Native 44-pt chrome; center the wordmark when width permits, preserving
/// logo legibility and hit targets on smaller phones.
/// This is also the layout used on Home: menu / wordmark / notifications.
struct IumrahPrimaryHeaderBrandRow: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.iumrahNavigationChromeStyle) private var navigationChromeStyle
    @Environment(\.iumrahHelpInHeader) private var helpInHeader
    @ObservedObject private var notifications = ClientNotificationCenter.shared

    private var sideWidth: CGFloat {
        helpInHeader ? IumrahHeaderGlassButton.pairWidth : IumrahHeaderGlassButton.diameter
    }

    var body: some View {
        GeometryReader { geometry in
            let leading = geometry.size.width >= sideWidth * 2 + 126 ? sideWidth : IumrahHeaderGlassButton.diameter
            HStack(spacing: 4) {
                HStack(spacing: 0) {
                    if navigationChromeStyle == .drawer {
                        IumrahHeaderGlassButton(systemName: "line.3.horizontal",
                            accessibilityLabel: IumrahAccessibilityCopy.text(settings.language,
                                ru: "Меню", en: "Menu", uz: "Menyu", cy: "Меню", tr: "Menu", id: "Menu")) { chrome.openSidebar() }
                    }
                    Spacer(minLength: 0)
                }.frame(width: leading)
                Spacer(minLength: 0)
                Image("HeaderWordmarkLight")
                    .resizable().renderingMode(.template).scaledToFit()
                    .foregroundStyle(.white)
                    .frame(maxWidth: IumrahSignatureHeaderGeometry.logoWidth, maxHeight: IumrahSignatureHeaderGeometry.logoHeight)
                    .accessibilityLabel("iumrah").accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                IumrahNativeHeaderActionGroup {
                    notificationAction
                    if helpInHeader { IumrahSignatureHelpButton() }
                }.frame(width: sideWidth)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: IumrahSignatureHeaderGeometry.logoHeight)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
    private var notificationAction: some View {
        IumrahHeaderGlassButton(systemName: notifications.unreadCount > 0 ? "bell.badge" : "bell",
            accessibilityLabel: IumrahAccessibilityCopy.text(settings.language,
                ru: "Уведомления", en: "Notifications", uz: "Bildirishnomalar", cy: "Билдиришномалар", tr: "Bildirimler", id: "Notifikasi")) { chrome.openNotifications() }
                            .overlay(alignment: .topTrailing) {
                                if notifications.unreadCount > 0 {
                                    Text(notifications.unreadCount > 99 ? "99+" : String(notifications.unreadCount))
                                        .font(.system(size: 10, weight: .semibold, design: .default))
                                        .foregroundStyle(.black).padding(.horizontal, 4).padding(.vertical, 2)
                                        .background(.white, in: Capsule()).allowsHitTesting(false).accessibilityHidden(true)
                                }
                            }
                            .accessibilityValue(String(notifications.unreadCount))
    }
}

/// Shared help action for black signature headers; real system toolbar items
/// continue using IumrahPageHelpButton(inSystemToolbar: true).
struct IumrahSignatureHelpButton: View {
    @Environment(\.iumrahShowPageHelp) private var show
    @EnvironmentObject private var settings: AppSettingsStore
    var body: some View {
        IumrahHeaderGlassButton(systemName: "questionmark",
            accessibilityLabel: IumrahHelpLabel.title(settings.language), action: show)
    }
}

/// Horizontal contextual carousel. A nil selection denotes quick actions;
/// selectors expose the active destination visually and to VoiceOver.
struct IumrahHeaderPills: View {
    let labels: [String]
    let symbols: [String]
    var selection: Int? = nil
    var enabled: [Bool] = []
    var textOnly = false
    let onSelect: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func allowed(_ index: Int) -> Bool { !enabled.indices.contains(index) || enabled[index] }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                IumrahGlassGroup(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(labels.indices, id: \.self) { index in
                            Button {
                                guard allowed(index) else { return }
                                IumrahHaptics.selection()
                                onSelect(index)
                            } label: {
                                capsule(index)
                            }
                            .buttonStyle(.plain)
                            .disabled(!allowed(index))
                            .opacity(allowed(index) ? 1 : 0.45)
                            .accessibilityAddTraits(selection == index ? .isSelected : [])
                            .id(index)
                        }
                    }
                    .padding(.horizontal, IumrahDesign.pagePadding)
                    .padding(.vertical, 6)
                }
            }
            .accessibilityIdentifier("iumrah.header.actions")
            .onAppear { if let selection, labels.indices.contains(selection) { proxy.scrollTo(selection, anchor: .center) } }
            .onChange(of: selection) { _, next in
                guard let next, labels.indices.contains(next) else { return }
                withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(next, anchor: .center) }
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private func capsule(_ index: Int) -> some View {
        let active = selection == index
        return HStack(spacing: 8) {
            if !textOnly, symbols.indices.contains(index) {
                Image(systemName: symbols[index])
                    .font(.system(size: 17, weight: .medium))
                    .accessibilityHidden(true)
            }
            Text(labels[index])
                .font(.system(.subheadline, design: .default, weight: .semibold))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, IumrahFoundation.Space.xs)
        .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
        .foregroundStyle(active ? Color.black : Color.white)
        .background(active ? Color.white : Color.clear, in: Capsule())
        .iumrahGlass(in: Capsule(), interactive: allowed(index), tint: active ? .white : nil, chrome: true)
        .contentShape(Capsule())
    }
}

struct IumrahHeaderCapsuleActions: View {
    let labels: [String]
    let symbols: [String]
    let enabled: [Bool]
    let onSelect: (Int) -> Void
    var body: some View {
        IumrahHeaderPills(labels: labels, symbols: symbols, enabled: enabled, textOnly: true, onSelect: onSelect)
    }
}

/// Home, Hotels, Flights, Transfer and Package use exactly the same masthead.
struct IumrahDiscoveryMasthead: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var manual: IumrahManualJourneyStore
    let selection: Int
    var onHomeSelect: (() -> Void)? = nil
    var onFlightsSelect: (() -> Void)? = nil
    var onPackagesSelect: (() -> Void)? = nil
    private func tr(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        IumrahServiceLabels.text(settings.language, ru, en, uz, cy)
    }
    var body: some View {
        let l = settings.language
        let headings: [(String, String, String)] = [
            (tr("Ваше путешествие начинается здесь.", "Your journey starts here.", "Sayohatingiz shu yerdan boshlanadi.", "Саёҳатингиз шу ердан бошланади."), tr("Индивидуальная умра для всей семьи.", "Individual Umrah for the whole family.", "Butun oila uchun individual umra.", "Бутун оила учун индивидуал умра."), "globe"),
            (tr("Ваш дом вдали от дома.", "Your home away from home.", "Uydan uzoqdagi uyingiz.", "Уйдан узоқдаги уйингиз."), tr("Проживание в Мекке и Медине.", "Stay in Makkah and Madinah.", "Makka va Madinada turar joy.", "Макка ва Мадинада турар жой."), "bed.double"),
            (tr("Ваши перелёты.", "Your flights.", "Parvozlaringiz.", "Парвозларингиз."), tr("Выберите рейсы для своей поездки.", "Choose flights for your trip.", "Safaringiz uchun reyslarni tanlang.", "Сафарингиз учун рейсларни танланг."), "airplane"),
            (tr("Ваше передвижение.", "Your transport.", "Transportingiz.", "Транспортингиз."), tr("Индивидуальные трансферы.", "Private transfers.", "Individual transferlar.", "Индивидуал трансферлар."), "car.side"),
            (tr("Персональное сопровождение.", "Personal assistance.", "Shaxsiy hamrohlik.", "Шахсий ҳамроҳлик."), tr("Гиды и команда iumrah.", "Guides and the iumrah team.", "Gidlar va iumrah jamoasi.", "Гидлар ва iumrah жамоаси."), "person.2"),
            (tr("Ваш индивидуальный пакет.", "Your individual package.", "Individual paketingiz.", "Индивидуал пакетингиз."), tr("Все выбранные услуги в одном месте.", "All selected services in one place.", "Tanlangan xizmatlar bir joyda.", "Танланган хизматлар бир жойда."), "suitcase")
        ]
        let heading = headings.indices.contains(selection) ? headings[selection] : headings[0]
        let labels = [
            IumrahNavigationCopy.create(l), AppTab.hotels.title(for: l),
            IumrahNavigationCopy.flights(l), IumrahNavigationCopy.transfer(l),
            IumrahNavigationCopy.team(l), IumrahNavigationCopy.myPackage(l) + (manual.componentCount > 0 ? " · \(manual.componentCount)" : "")
        ] + (onPackagesSelect == nil ? [] : [IumrahNavigationCopy.packages(l)])
        let symbols = ["sparkles", "bed.double", "airplane", "car.side", "person.2", "suitcase"] + (onPackagesSelect == nil ? [] : ["square.grid.2x2"])
        IumrahPrimaryTabHeader(title: heading.0, subtitle: heading.1, symbol: heading.2, footer: AnyView(IumrahHeaderPills(
            labels: labels, symbols: symbols, selection: selection,
            onSelect: { index in
                switch index {
                case 0: if let onHomeSelect { onHomeSelect() } else { chrome.openUmrahPlan() }
                case 1: chrome.openHotels(board: .hotels)
                case 2: if let onFlightsSelect { onFlightsSelect() } else { chrome.openHotels(board: .flights) }
                case 3: chrome.openHotels(board: .transfer)
                case 4: chrome.openHotels(board: .guide)
                case 5: chrome.openHotels(board: .summary)
                case 6: onPackagesSelect?()
                default: break
                }
            })), discovery: true)
    }
}

/// The viewport is supplied by the scroll host, not UIScreen, so the header
/// also adapts to iPad multitasking and smaller iPhones.
private struct IumrahHeaderViewportKey: EnvironmentKey { static let defaultValue: CGFloat = 720 }
extension EnvironmentValues {
    var iumrahHeaderViewportHeight: CGFloat {
        get { self[IumrahHeaderViewportKey.self] }
        set { self[IumrahHeaderViewportKey.self] = newValue }
    }
}

/// Non-sticky adaptive hero. Intrinsic content wins over the height target for
/// long text, larger accessibility sizes and contextual controls.
struct IumrahPrimaryTabHeader: View {
    var title: String? = nil
    var subtitle: String? = nil
    var symbol: String? = nil
    var footer: AnyView? = nil
    var discovery = false
    var animateMap = true
    @Environment(\.iumrahHeaderViewportHeight) private var viewportHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            IumrahPrimaryHeaderBrandRow()
                .padding(.horizontal, IumrahDesign.pagePadding)
            VStack(alignment: .leading, spacing: 10) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 38, weight: .medium))
                        .foregroundStyle(.white)
                        .accessibilityHidden(true)
                }
                if let title {
                    Text(title)
                        .font(.system(.largeTitle, design: .default, weight: .bold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.system(.body, design: .default))
                        .foregroundStyle(Color(white: 0.76))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 8)
            if let footer {
                Rectangle().fill(.white.opacity(0.16)).frame(height: 1)
                    .padding(.horizontal, IumrahDesign.pagePadding)
                    .accessibilityHidden(true)
                footer
            }
        }
        .padding(.top, IumrahSignatureHeaderGeometry.topInset)
        // Discovery search overlaps the lower edge by 40 points; reserve space.
        .padding(.bottom, discovery ? 52 : 24)
        .frame(maxWidth: .infinity, minHeight: min(260, viewportHeight * 0.36), alignment: .topLeading)
        .background {
            IumrahWorldDotsHeaderBackground(mapOpacity: 0.30, isAnimating: animateMap && !reduceMotion, baseColor: .iumrahSignatureBlack)
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: discovery ? IumrahSignatureHeaderGeometry.bottomRadius : 0, bottomTrailingRadius: discovery ? IumrahSignatureHeaderGeometry.bottomRadius : 0))
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("iumrah.editorial.adaptiveHeader")
    }
}

/// Root status-area backing continues the signature header above its safe area.
struct IumrahPrimaryTabScrollChrome: ViewModifier {
    func body(content: Content) -> some View {
        content.background(Color.iumrahSignatureBlack.ignoresSafeArea(edges: .top))
    }
}
