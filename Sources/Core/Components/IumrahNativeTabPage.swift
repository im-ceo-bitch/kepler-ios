import SwiftUI

/// Only these roots own a system large title. The home and search screens
/// still own their existing in-content navigation.
enum IumrahNativeTab: Equatable {
    case trips, support, account

    init?(_ tab: AppTab?) {
        switch tab {
        case .booking: self = .trips
        case .care: self = .support
        case .account: self = .account
        default: return nil
        }
    }

    var tab: AppTab {
        switch self {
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
    @State private var awayFromTop = false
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
        self.onRefresh = onRefresh
        self.helpContext = helpContext
        self.header = header()
        self.content = content()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                header
                    .environment(\.colorScheme, .dark)
                    .frame(maxWidth: .infinity)
                    .padding(.top, section == .account ? 0 : IumrahFoundation.Space.xs)
                    .padding(.bottom, IumrahFoundation.Space.md)
                    .background { IumrahTabHeaderBackground() }
                    .modifier(IumrahLegacyTabEdge(awayFromTop: $awayFromTop))
                VStack(spacing: IumrahDesign.pagePadding) { content }
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.top, IumrahDesign.pagePadding)
            }
        }
        .modifier(IumrahTabTopEdge(awayFromTop: $awayFromTop))
        .scrollClipDisabled()
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.always, axes: .vertical)
        .refreshable { await refresh() }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .navigationTitle(section.tab.title(for: settings.language))
        .navigationBarTitleDisplayMode(.large)
        // The system draws and collapses both title sizes. Only the bar
        // changes material, independently of the user's content appearance.
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarBackground(awayFromTop ? AnyShapeStyle(Material.regular) : AnyShapeStyle(Color.black.opacity(0.04)),
                           for: .navigationBar)
        .toolbar {
            if let closeCover {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: closeCover) { Image(systemName: "xmark") }
                        .accessibilityLabel(IumrahNavigationCopy.close(settings.language))
                }
            } else if !observer && chromeStyle == .drawer {
                ToolbarItem(placement: .topBarLeading) {
                    Button { chrome.openSidebar() } label: { Image(systemName: "line.3.horizontal") }
                        .accessibilityLabel(IumrahNavigationCopy.text(settings.language,
                            "Меню", "Menu", "Menyu", "Меню", "القائمة", "Menü", "Menu", "Menu"))
                }
            }
            if !observer {
                ToolbarItem(placement: .topBarTrailing) { IumrahTabNotificationsButton() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                IumrahPageHelpButton(inSystemToolbar: true)
            }
        }
        .modifier(IumrahHelpOverlayHost(enabled: true, explicitContext: IumrahHelpContext(key: helpContext),
                                       autoOnContextChange: true, repeatOnReturn: false))
    }

    @MainActor private func refresh() async {
        guard !refreshing, !Task.isCancelled else { return }
        refreshing = true
        defer { refreshing = false }
        await onRefresh()
    }
}

/// Draw only the artwork underneath the system chrome. The lower edge
/// follows the actual action row, including wrapped labels and pull-to-refresh.
/// No device-specific status bar, island or large-title heights.
private struct IumrahTabHeaderBackground: View {
    var body: some View {
        GeometryReader { proxy in
            let top = max(0, proxy.frame(in: .global).minY)
            Color.black
                .overlay { IumrahTabMap() }
                .frame(width: proxy.size.width, height: top + proxy.size.height)
                .clipped()
                .offset(y: -top)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// Publish only the edge transition, never a stream of pixel offsets.
private struct IumrahTabTopEdge: ViewModifier {
    @Binding var awayFromTop: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, macCatalyst 18.0, *) {
            content.onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 2
            } action: { _, moved in awayFromTop = moved }
        } else {
            content
        }
    }
}

private struct IumrahLegacyTabEdge: ViewModifier {
    @Binding var awayFromTop: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, macCatalyst 18.0, *) {
            content
        } else {
            content.onGeometryChange(for: Bool.self) { geometry in
                geometry.frame(in: .scrollView).minY < -2
            } action: { moved in awayFromTop = moved }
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
