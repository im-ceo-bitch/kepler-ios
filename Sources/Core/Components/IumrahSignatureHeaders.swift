import SwiftUI

/// Compact, in-flow navigation shared by the primary tabs and journey previews.
struct IumrahTabNavigationRow<Leading: View, Trailing: View>: View {
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            leading().fixedSize()
            Image("HeaderWordmarkLight")
                .resizable().renderingMode(.template).scaledToFit()
                .frame(maxWidth: 136, maxHeight: 36, alignment: .leading)
                .foregroundStyle(Color.iumrahInk)
                .accessibilityLabel("iumrah")
            Spacer(minLength: 0)
            IumrahNativeHeaderActionGroup { trailing() }.fixedSize()
        }
        .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
        .padding(.horizontal, IumrahDesign.pagePadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("iumrah.tab.controls")
    }
}

struct IumrahPrimaryHeaderBrandRow: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.iumrahNavigationChromeStyle) private var navigationChromeStyle
    @Environment(\.iumrahHelpInHeader) private var helpInHeader
    @ObservedObject private var notifications = ClientNotificationCenter.shared

    var body: some View {
        IumrahTabNavigationRow {
            if navigationChromeStyle == .drawer {
                IumrahHeaderButton(systemName: "line.3.horizontal",
                    accessibilityLabel: IumrahNavigationCopy.text(settings.language,
                        "Меню", "Menu", "Menyu", "Меню", "القائمة", "Menü", "Menu", "Menu")) {
                    chrome.openSidebar()
                }
            }
        } trailing: {
            notificationAction
            if helpInHeader { IumrahSignatureHelpButton() }
        }
    }

    private var notificationAction: some View {
        IumrahHeaderButton(systemName: notifications.unreadCount > 0 ? "bell.badge" : "bell",
                                accessibilityLabel: IumrahNavigationCopy.notifications(settings.language)) {
            chrome.openNotifications()
        }
        .overlay(alignment: .topTrailing) {
            if notifications.unreadCount > 0 {
                Text(notifications.unreadCount > 99 ? "99+" : String(notifications.unreadCount))
                    .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .foregroundStyle(Color.iumrahPageBackground)
                    .background(Color.iumrahInk, in: Capsule())
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .accessibilityValue(String(notifications.unreadCount))
    }
}

struct IumrahSignatureHelpButton: View {
    @Environment(\.iumrahShowPageHelp) private var show
    @EnvironmentObject private var settings: AppSettingsStore
    var body: some View {
        IumrahHeaderButton(systemName: "questionmark",
            accessibilityLabel: IumrahHelpLabel.title(settings.language), action: show)
    }
}

/// A selection follows the displayed panel. One-shot actions such as a phone call
/// highlight on contact, then release without announcing a fictitious selection.
struct IumrahHeaderPills: View {
    let labels: [String]
    let symbols: [String]
    var selection: Int? = nil
    var enabled: [Bool] = []
    var horizontalInset: CGFloat = IumrahDesign.pagePadding
    var providesFeedback = true
    let onSelect: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewportWidth: CGFloat = 0
    @State private var tappedAction: Int?

    private func allowed(_ index: Int) -> Bool { !enabled.indices.contains(index) || enabled[index] }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(labels.indices, id: \.self) { index in
                        pill(index).id(index)
                    }
                }
                .padding(.horizontal, horizontalInset)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .accessibilityIdentifier("iumrah.header.actions")
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
            .onChange(of: viewportWidth, initial: true) { _, width in
                if width > 0, let selection, labels.indices.contains(selection) {
                    proxy.scrollTo(selection)
                }
            }
            .onChange(of: selection) { _, next in
                guard let next, labels.indices.contains(next) else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                    proxy.scrollTo(next, anchor: .center)
                }
            }
            .task(id: tappedAction) {
                guard tappedAction != nil else { return }
                do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
                if !Task.isCancelled { tappedAction = nil }
            }
            .onDisappear { tappedAction = nil }
        }
    }

    private func pill(_ index: Int) -> some View {
        let selected = selection == index
        let isAvailable = allowed(index)
        let limit = max(44, viewportWidth - 2 * horizontalInset - 32)
        return Button {
            guard isAvailable else { return }
            if selection == nil { tappedAction = index }
            if providesFeedback { IumrahHaptics.selection() }
            onSelect(index)
        } label: {
            HStack(spacing: 8) {
                if symbols.indices.contains(index) {
                    Image(systemName: symbols[index])
                        .font(.system(size: 17, weight: .medium))
                        .accessibilityHidden(true)
                }
                Text(labels[index])
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: viewportWidth > 0 ? limit : nil)
        }
        .buttonStyle(IumrahTabPillStyle(active: selected || (selection == nil && tappedAction == index)))
        .disabled(!isAvailable)
        .opacity(isAvailable ? 1 : 0.45)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("iumrah.header.action.\(index)")
    }
}

private struct IumrahTabPillStyle: ButtonStyle {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let highlighted = active || configuration.isPressed
        configuration.label
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .frame(minWidth: IumrahFoundation.Size.minimumTapTarget,
                   minHeight: IumrahFoundation.Size.minimumTapTarget)
            .foregroundStyle(highlighted ? Color.iumrahPageBackground : Color.iumrahInk)
            .background(highlighted ? Color.iumrahInk : Color.iumrahRaisedBackground, in: Capsule())
            .contentShape(Capsule())
            .opacity(active && configuration.isPressed ? 0.76 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: highlighted)
    }
}

struct IumrahHomeHeaderActions: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    let onHomeSelect: () -> Void
    let onFlightsSelect: () -> Void
    let onPackagesSelect: () -> Void
    let onJourneySelect: (() -> Void)?

    // Router actions already provide feedback. Local changes provide their own.
    private func local(_ action: @escaping () -> Void) -> () -> Void {
        { IumrahHaptics.selection(); action() }
    }

    private var entries: [(title: String, icon: String, open: () -> Void)] {
        let l = settings.language
        var actions: [(String, String, () -> Void)] = []
        if let onJourneySelect {
            actions.append((IumrahNavigationCopy.text(l, "Моя поездка", "My trip", "Safarim", "Сафарим",
                "رحلتي", "Seyahatim", "Perjalanan saya", "Perjalanan saya"), "suitcase", local(onJourneySelect)))
        }
        actions.append((IumrahNavigationCopy.buildUmrah(l), "sparkles", local(onHomeSelect)))
        actions.append((IumrahNavigationCopy.flights(l), "airplane", local(onFlightsSelect)))
        actions.append((AppTab.hotels.title(for: l), AppTab.hotels.systemImage, onPackagesSelect))
        actions.append((L10n.text("tab_hotels", l), "bed.double", { chrome.openHotels(board: .hotels) }))
        return actions
    }

    var body: some View {
        let actions = entries
        IumrahHeaderPills(labels: actions.map { $0.title }, symbols: actions.map { $0.icon },
                          providesFeedback: false) { index in
            guard actions.indices.contains(index) else { return }
            actions[index].open()
        }
        .accessibilityIdentifier("iumrah.home.shortcuts")
    }
}

extension IumrahNavigationCopy {
    static func buildUmrah(_ l: AppSettingsStore.Language) -> String {
        text(l, "Собрать умру", "Build Umrah", "Umra tuzish", "Умра тузиш",
            "خطط للعمرة", "Umre planla", "Atur umrah", "Rancang umrah")
    }
}

/// Titles, symbols and tap handling all use the same ordered set of actions.
enum IumrahDiscoveryAction: Int, CaseIterable {
    case build, packages, hotels, favorites, flights, transfer, guide, summary

    var symbol: String {
        switch self {
        case .build: return "sparkles"
        case .packages: return "shippingbox"
        case .hotels: return "bed.double"
        case .favorites: return "heart"
        case .flights: return "airplane"
        case .transfer: return "car.side"
        case .guide: return "person.2"
        case .summary: return "suitcase"
        }
    }

    func title(_ l: AppSettingsStore.Language, count: Int) -> String {
        switch self {
        case .build: return IumrahNavigationCopy.buildUmrah(l)
        case .packages: return AppTab.hotels.title(for: l)
        case .hotels: return L10n.text("tab_hotels", l)
        case .favorites:
            return IumrahNavigationCopy.text(l, "Избранные отели", "Saved hotels", "Saqlangan mehmonxonalar",
                "Сақланган меҳмонхоналар", "الفنادق المفضلة", "Favori oteller", "Hotel favorit", "Hotel kegemaran")
        case .flights: return IumrahNavigationCopy.flights(l)
        case .transfer: return IumrahNavigationCopy.transfer(l)
        case .guide: return IumrahNavigationCopy.team(l)
        case .summary: return IumrahNavigationCopy.myPackage(l) + (count > 0 ? " · \(count)" : "")
        }
    }
}

struct IumrahDiscoveryControls: View {
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var manual: IumrahManualJourneyStore
    let selection: IumrahDiscoveryAction
    let build: () -> Void
    let openFavorites: () -> Void

    var body: some View {
        let actions = IumrahDiscoveryAction.allCases
        IumrahHeaderPills(labels: actions.map { $0.title(settings.language, count: manual.componentCount) },
                          symbols: actions.map(\.symbol), selection: selection.rawValue,
                          providesFeedback: false) { index in
            guard let action = IumrahDiscoveryAction(rawValue: index), action != selection else { return }
            switch action {
            case .build:
                IumrahHaptics.selection()
                build()
            case .packages:
                IumrahHaptics.selection()
                chrome.selectPackages()
            case .hotels: chrome.openHotels(board: .hotels)
            case .favorites:
                IumrahHaptics.selection()
                openFavorites()
            case .flights: chrome.openHotels(board: .flights)
            case .transfer: chrome.openHotels(board: .transfer)
            case .guide: chrome.openHotels(board: .guide)
            case .summary: chrome.openHotels(board: .summary)
            }
        }
    }
}
