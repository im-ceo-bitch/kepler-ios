import SwiftUI

/// Non-sticky root scrolling with an optional native pull-to-refresh.
private struct IumrahSearchPullKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var iumrahSearchPullActive: Bool {
        get { self[IumrahSearchPullKey.self] }
        set { self[IumrahSearchPullKey.self] = newValue }
    }
}

/// Controls and content share one scroll offset. The system owns the safe
/// area above the first row and below the last item on all five tabs.
struct IumrahRootScrollingPage<Actions: View, Page: View>: View {
    private let actions: Actions
    private let page: Page
    private let onRefresh: () async -> Void
    private let helpContext: String?
    private let scrollingRefresh: Bool
    private let showsNavigationControls: Bool
    private let fullBleedHeader: Bool
    private let openFavorites: (() -> Void)?

    init(
        onRefresh: @escaping () async -> Void,
        helpContext: String? = nil,
        scrollingRefresh: Bool = false,
        showsNavigationControls: Bool = true,
        fullBleedHeader: Bool = false,
        openFavorites: (() -> Void)? = nil,
        @ViewBuilder header: () -> Actions,
        @ViewBuilder content: () -> Page
    ) {
        self.helpContext = helpContext
        self.scrollingRefresh = scrollingRefresh
        self.showsNavigationControls = showsNavigationControls
        self.fullBleedHeader = fullBleedHeader
        self.onRefresh = onRefresh
        self.openFavorites = openFavorites
        self.actions = header()
        self.page = content()
    }

    var body: some View {
        Group {
            if scrollingRefresh {
                scroll.refreshable { await onRefresh() }
            } else {
                scroll.scrollBounceBehavior(.basedOnSize, axes: .vertical)
            }
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .modifier(IumrahHelpOverlayHost(
            enabled: helpContext != nil,
            explicitContext: helpContext.map { IumrahHelpContext(key: $0) },
            autoOnContextChange: true,
            automaticallyPresent: !fullBleedHeader, repeatOnReturn: false
        ))
    }

    private var scroll: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: IumrahDesign.pagePadding) {
                VStack(spacing: 12) {
                    if showsNavigationControls { IumrahPrimaryHeaderBrandRow(openFavorites: openFavorites) }
                    actions
                }
                .padding(.top, fullBleedHeader ? 0 : 10)
                page.environment(\.iumrahSearchPullActive, false)
            }
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollClipDisabled(fullBleedHeader)
        .scrollDismissesKeyboard(.interactively)
    }
}
