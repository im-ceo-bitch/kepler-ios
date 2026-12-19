import SwiftUI
import UIKit

/// Non-sticky root scrolling with an optional native pull-to-refresh.
private struct IumrahSearchPullKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var iumrahSearchPullActive: Bool {
        get { self[IumrahSearchPullKey.self] }
        set { self[IumrahSearchPullKey.self] = newValue }
    }
}

extension View {
    /// This inset and the pull-to-refresh underlay are part of the first
    /// scroll item. At rest the controls clear the camera. On scroll the
    /// entire black area leaves the screen with the header.
    func iumrahScrollingHeaderTop(_ viewport: GeometryProxy) -> some View {
        let top = viewport.safeAreaInsets.top
        let reveal = viewport.size.height
        return padding(.top, top)
            .background(alignment: .top) {
                Color.iumrahSignatureBlack
                    .frame(height: reveal + top)
                    .offset(y: -reveal)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

struct IumrahRootScrollingPage<Header: View, Page: View>: View {
    private let masthead: Header
    private let page: Page
    private let onRefresh: () async -> Void
    private let headerHelp: Bool
    private let helpContext: String?
    private let scrollingRefresh: Bool

    init(
        onRefresh: @escaping () async -> Void,
        headerHelp: Bool = false,
        helpContext: String? = nil,
        scrollingRefresh: Bool = false,
        @ViewBuilder header: () -> Header,
        @ViewBuilder content: () -> Page
    ) {
        self.headerHelp = headerHelp || helpContext != nil
        self.helpContext = helpContext
        self.scrollingRefresh = scrollingRefresh
        self.onRefresh = onRefresh
        self.masthead = header()
        self.page = content()
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    masthead.iumrahScrollingHeaderTop(viewport)
                    page.environment(\.iumrahSearchPullActive, false)
                }
                .frame(maxWidth: .infinity, alignment: .top)
                .background {
                    if scrollingRefresh { IumrahNativePullRefresh(action: onRefresh) }
                    else { IumrahNoVerticalBounce() }
                }
            }
            .ignoresSafeArea(.container, edges: .top)
            .scrollDismissesKeyboard(.interactively)
            .environment(\.iumrahHeaderViewportHeight, viewport.size.height + viewport.safeAreaInsets.top)
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .coordinateSpace(name: "iumrah.root.nonstickyScroll")
        .modifier(IumrahHelpOverlayHost(enabled: headerHelp, explicitContext: helpContext.map { IumrahHelpContext(key: $0) }, autoOnContextChange: true))
    }
}

struct IumrahCollapseSearchOnPull: ViewModifier {
    @Environment(\.iumrahSearchPullActive) private var pulling
    let collapse: () -> Void
    func body(content: Content) -> some View {
        content.onChange(of: pulling) { _, active in if active { collapse() } }
    }
}

/// Attach the native iOS refresh control to the content scroll view, never the masthead.
@MainActor
private struct IumrahNativePullRefresh: UIViewRepresentable {
    let action: () async -> Void

    @MainActor final class Coordinator: NSObject {
        let control = UIRefreshControl()
        weak var scroll: UIScrollView?
        var action: () async -> Void
        var task: Task<Void, Never>?
        init(action: @escaping () async -> Void) {
            self.action = action
            super.init()
            control.addTarget(self, action: #selector(refresh), for: .valueChanged)
            control.tintColor = .white
        }
        func attach(to view: UIView) {
            var parent = view.superview
            while let candidate = parent {
                if let target = candidate as? UIScrollView {
                    if scroll !== target {
                        if scroll?.refreshControl === control { scroll?.refreshControl = nil }
                        scroll = target
                    }
                    target.bounces = true
                    target.alwaysBounceVertical = true
                    if target.refreshControl !== control { target.refreshControl = control }
                    return
                }
                parent = candidate.superview
            }
        }
        @objc func refresh() {
            guard task == nil else { return }
            task = Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.control.endRefreshing(); self.task = nil }
                await self.action()
            }
        }
        func detach() {
            task?.cancel()
            task = nil
            control.endRefreshing()
            if scroll?.refreshControl === control { scroll?.refreshControl = nil }
            scroll = nil
        }
    }
    final class Marker: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            coordinator?.attach(to: self)
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { coordinator?.attach(to: self) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(action: action) }
    func makeUIView(context: Context) -> Marker {
        let view = Marker(frame: .zero)
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }
    func updateUIView(_ uiView: Marker, context: Context) {
        context.coordinator.action = action
        context.coordinator.attach(to: uiView)
    }
    static func dismantleUIView(_ uiView: Marker, coordinator: Coordinator) { coordinator.detach() }
}
