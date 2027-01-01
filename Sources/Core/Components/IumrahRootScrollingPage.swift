import SwiftUI

/// Non-sticky root scrolling with an optional native pull-to-refresh.
private struct IumrahSearchPullKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var iumrahSearchPullActive: Bool {
        get { self[IumrahSearchPullKey.self] }
        set { self[IumrahSearchPullKey.self] = newValue }
    }
}

/// Secondary journey detail pages. The parent stack owns their toolbar.
struct IumrahRootScrollingPage<Actions: View, Page: View>: View {
    let onRefresh: () async -> Void
    let helpContext: String
    let showsNavigationControls: Bool
    private let header: Actions
    private let content: Page

    init(onRefresh: @escaping () async -> Void, helpContext: String, showsNavigationControls: Bool,
         @ViewBuilder header: () -> Actions, @ViewBuilder content: () -> Page) {
        self.onRefresh = onRefresh
        self.helpContext = helpContext
        self.showsNavigationControls = showsNavigationControls
        self.header = header()
        self.content = content()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: IumrahDesign.pagePadding) {
                VStack(spacing: 12) {
                    if showsNavigationControls { IumrahPrimaryHeaderBrandRow() }
                    header
                }
                .padding(.top, 10)
                content.environment(\.iumrahSearchPullActive, false)
            }
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await onRefresh() }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .modifier(IumrahHelpOverlayHost(
            enabled: true, explicitContext: IumrahHelpContext(key: helpContext),
            autoOnContextChange: true, repeatOnReturn: false
        ))
    }
}
