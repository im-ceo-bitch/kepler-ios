import SwiftUI
import UIKit

/// All primary destinations use a single native navigation and scroll policy.
enum IumrahNativeTab: Equatable {
    case home, packages, trips, support, account, together

    init?(_ tab: AppTab?) {
        switch tab {
        case .home: self = .home
        case .hotels: self = .packages
        case .together: self = .together
        case .booking: self = .trips
        case .care: self = .support
        case .account: self = .account
        default: return nil
        }
    }

    var tab: AppTab {
        switch self {
        case .home: return .home
        case .packages: return .hotels
        case .together: return .together
        case .trips: return .booking
        case .support: return .care
        case .account: return .account
        }
    }
}

struct IumrahNativeTabPage<Actions: View, Content: View>: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.iumrahNavigationChromeStyle) private var chromeStyle
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahCloseTabCover) private var closeCover
    @Environment(\.colorScheme) private var pageScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var actionsHeight: CGFloat
    @State private var refreshing = false

    private let section: IumrahNativeTab
    private let onRefresh: () async -> Void
    private let helpContext: String
    private let header: Actions
    private let content: Content

    init(_ section: IumrahNativeTab, onRefresh: @escaping () async -> Void,
         helpContext: String, @ViewBuilder header: () -> Actions,
         @ViewBuilder content: () -> Content) {
        self.section = section
        let row: CGFloat = section == .account ? 0 : IumrahFoundation.Size.minimumTapTarget + IumrahFoundation.Space.xs
        _actionsHeight = State(initialValue: row + IumrahFoundation.Space.md)
        self.onRefresh = onRefresh
        self.helpContext = helpContext
        self.header = header()
        self.content = content()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                header
                    .frame(maxWidth: .infinity)
                    .padding(.top, section == .account ? 0 : IumrahFoundation.Space.xs)
                    .padding(.bottom, IumrahFoundation.Space.md)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
                // Extend the page surface below short panels without changing their
                // measured height, the scroll range or the refresh threshold.
                VStack(spacing: IumrahDesign.pagePadding) { content }
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.top, section == .home ? 0 : IumrahDesign.pagePadding)
                    .background(Color.iumrahPageBackground)
                    .background(alignment: .bottom) {
                        Color.iumrahPageBackground
                            .containerRelativeFrame(.vertical)
                            .alignmentGuide(.bottom) { size in size[.top] }
                    }
                    .environment(\.colorScheme, pageScheme)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.always, axes: .vertical)
        .refreshable { await refresh() }
        .background(alignment: .top) {
            IumrahTabHeaderBackground(actionsHeight: actionsHeight)
        }
        .background { IumrahNavigationAppearance(opaque: reduceTransparency) }
        .navigationTitle(section.tab.title(for: settings.language))
        .navigationBarTitleDisplayMode(.large)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            if let closeCover {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: closeCover) { Image(systemName: "xmark") }
                        .accessibilityLabel(IumrahNavigationCopy.close(settings.language))
                }
            } else if chromeStyle == .drawer {
                ToolbarItem(placement: .topBarLeading) {
                    Button { chrome.openSidebar() } label: { Image(systemName: "line.3.horizontal") }
                        .accessibilityLabel(IumrahNavigationCopy.text(settings.language,
                            "Меню", "Menu", "Menyu", "Меню", "القائمة", "Menü", "Menu", "Menu"))
                }
            }
            ToolbarItem(placement: .topBarTrailing) { IumrahTabNotificationsButton() }
            if #available(iOS 26.0, macCatalyst 26.0, *) {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                IumrahPageHelpButton(inSystemToolbar: true)
            }
        }
        .environment(\.colorScheme, .dark)
        .modifier(IumrahHelpOverlayHost(enabled: true, explicitContext: IumrahHelpContext(key: helpContext),
                                       autoOnContextChange: false, automaticallyPresent: section != .home && section != .together && !observer,
                                       repeatOnReturn: false))
    }

    @MainActor private func refresh() async {
        guard !refreshing, !Task.isCancelled else { return }
        refreshing = true
        defer { refreshing = false }
        await onRefresh()
    }
}

/// The artwork sits behind the entire scroll view. Only the native bar
/// and the actual size of the action row define its expanded bounds.
private struct IumrahTabHeaderBackground: View {
    let actionsHeight: CGFloat

    var body: some View {
        Color.black
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                Color.clear
                    .frame(height: actionsHeight)
                    .background {
                        Color.black
                            .overlay { IumrahTabMap() }
                            .ignoresSafeArea(edges: .top)
                    }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// Configure just the owning root's navigation item. UIKit drives the
/// scroll-edge transition, the large title and the interactive back gesture.
/// No scroll callbacks, appearance proxy or simulated blur.
private struct IumrahNavigationAppearance: UIViewControllerRepresentable {
    let opaque: Bool

    func makeUIViewController(context: Context) -> Installer {
        Installer()
    }

    func updateUIViewController(_ controller: Installer, context: Context) {
        controller.apply(opaque: opaque)
    }

    final class Installer: UIViewController {
        private var opaque = false
        private weak var installedItem: UINavigationItem?

        override func loadView() {
            view = UIView(frame: .zero)
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            view.backgroundColor = .clear
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            if parent != nil { apply(opaque: opaque) }
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            apply(opaque: opaque)
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            apply(opaque: opaque)
        }

        func apply(opaque: Bool) {
            let changed = self.opaque != opaque
            self.opaque = opaque
            guard let navigation = navigationController else { return }
            var owner = parent
            while let current = owner, current.parent !== navigation { owner = current.parent }
            guard let owner, owner === navigation.viewControllers.first else { return }
            let item = owner.navigationItem
            // A return from a pushed screen can restore the navigation item's
            // default appearance. Leave an intact root style untouched.
            let tint = UIColor.black.withAlphaComponent(opaque ? 1 : 0.82)
            guard installedItem !== item || changed || item.standardAppearance?.backgroundColor != tint
                    || item.scrollEdgeAppearance == nil else { return }

            let edge = UINavigationBarAppearance()
            edge.configureWithTransparentBackground()
            edge.titleTextAttributes = [.foregroundColor: UIColor.white]
            edge.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
            edge.shadowColor = .clear

            let scrolled = UINavigationBarAppearance()
            scrolled.configureWithTransparentBackground()
            scrolled.titleTextAttributes = edge.titleTextAttributes
            scrolled.largeTitleTextAttributes = edge.largeTitleTextAttributes
            scrolled.shadowColor = .clear
            scrolled.backgroundEffect = opaque ? nil : UIBlurEffect(style: .systemChromeMaterialDark)
            scrolled.backgroundColor = tint

            item.scrollEdgeAppearance = edge
            item.compactScrollEdgeAppearance = edge
            item.standardAppearance = scrolled
            item.compactAppearance = scrolled
            installedItem = item
        }
    }
}

private struct IumrahTabNotificationsButton: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @ObservedObject private var notifications = ClientNotificationCenter.shared

    var body: some View {
        Button { chrome.openNotifications() } label: {
            Image(systemName: notifications.unreadCount > 0 ? "bell.badge" : "bell")
        }
        .accessibilityLabel(IumrahNavigationCopy.notifications(settings.language))
        .accessibilityValue(String(notifications.unreadCount))
    }
}

private struct IumrahCloseTabCoverKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}
private struct IumrahObserverNavigationKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var iumrahCloseTabCover: (() -> Void)? {
        get { self[IumrahCloseTabCoverKey.self] }
        set { self[IumrahCloseTabCoverKey.self] = newValue }
    }

    var iumrahObserverNavigation: Bool {
        get { self[IumrahObserverNavigationKey.self] }
        set { self[IumrahObserverNavigationKey.self] = newValue }
    }
}
