import SwiftUI

/// Shared geometry used by the five root tabs and the four booking stages.
/// The black hero participates in scroll layout; it is never a sticky overlay.
enum IumrahSignatureHeaderGeometry {
    static let logoWidth: CGFloat = 187.2
    static let logoHeight: CGFloat = 57.6
    static let topInset: CGFloat = 14
    static let lowerInset: CGFloat = 100
    static let bottomRadius: CGFloat = 30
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
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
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

/// Four visible contextual destinations at most. Additional existing routes
/// remain accessible through a native menu, not removed from the product.
struct IumrahHeaderPills: View {
    let labels: [String]
    let symbols: [String]
    var selection: Int? = nil
    var enabled: [Bool] = []
    var textOnly = false
    let onSelect: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var directIndices: [Int] { Array(labels.indices.prefix(labels.count > 4 ? 3 : 4)) }
    private var extraIndices: [Int] { Array(labels.indices.dropFirst(directIndices.count)) }
    private func allowed(_ index: Int) -> Bool { !enabled.indices.contains(index) || enabled[index] }
    private func select(_ index: Int) { guard allowed(index) else { return }; IumrahHaptics.selection(); onSelect(index) }

    var body: some View {
        let count = max(1, directIndices.count + (extraIndices.isEmpty ? 0 : 1))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 8), count: typeSize.isAccessibilitySize ? min(2, count) : count), spacing: 10) {
            ForEach(directIndices, id: \.self) { index in
                Button { select(index) } label: {
                    navigationLabel(labels[index], symbol: symbols.indices.contains(index) ? symbols[index] : "square.grid.2x2", active: selection == index)
                }
                .buttonStyle(.plain)
                .disabled(!allowed(index))
                .opacity(allowed(index) ? 1 : 0.45)
                .accessibilityAddTraits(selection == index ? .isSelected : [])
            }
            if !extraIndices.isEmpty {
                Menu {
                    ForEach(extraIndices, id: \.self) { index in
                        Button { select(index) } label: {
                            if selection == index { Label(labels[index], systemImage: "checkmark") }
                            else { Text(labels[index]) }
                        }.disabled(!allowed(index))
                    }
                } label: {
                    navigationLabel("Ещё", symbol: "ellipsis", active: selection.map { extraIndices.contains($0) } ?? false)
                }
                .accessibilityLabel("Другие разделы")
            }
        }
        .padding(.horizontal, IumrahDesign.pagePadding)
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private func navigationLabel(_ label: String, symbol: String, active: Bool) -> some View {
        if textOnly {
            Text(label)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 6)
                .foregroundStyle(.white)
                .iumrahGlass(in: Capsule(), interactive: true, chrome: true)
        } else {
            VStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(height: 27)
                    .accessibilityHidden(true)
                Text(label)
                    .font(.system(.caption, design: .rounded, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? .white : Color(white: 0.76))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Capsule().fill(active ? Color.white : Color.clear).frame(width: 18, height: 3)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .top)
            .contentShape(Rectangle())
        }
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
    private func tr(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        IumrahFlightCopy.text(settings.language, ru, en, uz, cy)
    }
    var body: some View {
        let headings: [(String, String, String)] = [
            ("Ваше путешествие начинается здесь.", "Индивидуальная умра для всей семьи.", "globe"),
            ("Ваш дом вдали от дома.", "Проживание в Мекке и Медине.", "bed.double"),
            ("Ваши перелёты.", "Выберите рейсы для своей поездки.", "airplane"),
            ("Ваше передвижение.", "Индивидуальные трансферы.", "car.side"),
            ("Персональное сопровождение.", "Гиды и команда iumrah.", "person.2"),
            ("Ваш индивидуальный пакет.", "Все выбранные услуги в одном месте.", "suitcase")
        ]
        let heading = headings.indices.contains(selection) ? headings[selection] : headings[0]
        IumrahPrimaryTabHeader(title: heading.0, subtitle: heading.1, symbol: heading.2, footer: AnyView(IumrahHeaderPills(
            labels: [tr("Собрать умру", "Build Umrah", "Umra tuzish", "Умра тузиш"),
                     tr("Отели", "Hotels", "Mehmonxonalar", "Меҳмонхоналар"),
                     tr("Авиабилеты", "Flights", "Aviachiptalar", "Авиачипталар"),
                     tr("Трансфер", "Transfer", "Transfer", "Трансфер"),
                     tr("Гиды и команда", "Guides & team", "Gidlar va jamoa", "Гидлар ва жамоа"),
                     tr("Мой пакет", "My package", "Mening paketim", "Менинг пакетим") + (manual.componentCount > 0 ? " · \(manual.componentCount)" : "")],
            symbols: ["sparkles", "bed.double", "airplane", "car.side", "person.crop.circle.badge.checkmark", "suitcase"], selection: selection,
            onSelect: { index in
                switch index {
                case 0: chrome.openUmrahPlan()
                case 1: chrome.openHotels(board: .hotels)
                case 2: chrome.openHotels(board: .flights)
                case 3: chrome.openHotels(board: .transfer)
                case 4: chrome.openHotels(board: .guide)
                case 5: chrome.openHotels(board: .summary)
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
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.system(.body, design: .rounded))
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
            Spacer(minLength: 0)
        }
        .padding(.top, IumrahSignatureHeaderGeometry.topInset)
        // Discovery search overlaps the lower edge by 40 points; reserve space.
        .padding(.bottom, discovery ? 52 : 24)
        .frame(maxWidth: .infinity, minHeight: max(260, min(420, viewportHeight * 0.48)), alignment: .topLeading)
        .background {
            IumrahWorldDotsHeaderBackground(mapOpacity: 0.30, isAnimating: animateMap && !reduceMotion, baseColor: .iumrahSignatureBlack)
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: discovery ? IumrahSignatureHeaderGeometry.bottomRadius : 0, bottomTrailingRadius: discovery ? IumrahSignatureHeaderGeometry.bottomRadius : 0))
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("iumrah.editorial.adaptiveHeader")
    }
}

/// The scrolling header owns its top inset. Never leave a black status-bar plate.
struct IumrahPrimaryTabScrollChrome: ViewModifier {
    func body(content: Content) -> some View {
        content.background(Color.iumrahPageBackground.ignoresSafeArea())
    }
}
