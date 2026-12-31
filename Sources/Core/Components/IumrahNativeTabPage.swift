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

struct IumrahNativeTabPage<Content: View>: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.iumrahNavigationChromeStyle) private var chromeStyle
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahCloseTabCover) private var closeCover
    @State private var showsBrand = true
    @State private var refreshing = false

    private let section: IumrahNativeTab
    private let onRefresh: () async -> Void
    private let helpContext: String
    private let content: Content

    init(_ section: IumrahNativeTab, onRefresh: @escaping () async -> Void,
         helpContext: String, @ViewBuilder content: () -> Content) {
        self.section = section
        self.onRefresh = onRefresh
        self.helpContext = helpContext
        self.content = content()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: IumrahDesign.pagePadding) { content }
                .padding(.top, IumrahFoundation.Space.xs)
                .frame(maxWidth: .infinity, alignment: .top)
                .modifier(IumrahLegacyBrandVisibility(showsBrand: $showsBrand))
                .background(alignment: .topTrailing) {
                    if verticalSize != .compact && !typeSize.isAccessibilitySize {
                        IumrahTabMap()
                            .alignmentGuide(.top) { $0.height - 8 }
                    }
                }
        }
        .modifier(IumrahBrandVisibility(showsBrand: $showsBrand))
        .scrollClipDisabled()
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.always, axes: .vertical)
        .refreshable { await refresh() }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .navigationTitle(section.tab.title(for: settings.language))
        .navigationBarTitleDisplayMode(.large)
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
            if showsBrand && !observer && verticalSize != .compact && !typeSize.isAccessibilitySize {
                if #available(iOS 26.0, macCatalyst 26.0, *) {
                    ToolbarItem(placement: .topBarLeading) { wordmark }
                        .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarLeading) { wordmark }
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

    private var wordmark: some View {
        Image("HeaderWordmarkLight")
            .resizable().renderingMode(.template).scaledToFit()
            .frame(width: 88, height: 30)
            .foregroundStyle(Color.iumrahInk)
            .accessibilityLabel("iumrah")
    }
}

/// Only the logo yields space on scroll. UIKit owns the title, its transition
/// and the navigation surface. No per-frame scroll position is published.
private struct IumrahBrandVisibility: ViewModifier {
    @Binding var showsBrand: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, macCatalyst 18.0, *) {
            content.onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top < 8
            } action: { _, top in showsBrand = top }
        } else {
            content
        }
    }
}

/// iOS 17 supports the single-value geometry callback. Its Boolean result
/// only controls the wordmark, never the navigation title or material.
private struct IumrahLegacyBrandVisibility: ViewModifier {
    @Binding var showsBrand: Bool
    func body(content: Content) -> some View {
        if #available(iOS 18.0, macCatalyst 18.0, *) {
            content
        } else {
            content.onGeometryChange(for: Bool.self) { proxy in
                proxy.frame(in: .scrollView).minY >= -8
            } action: { top in showsBrand = top }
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
