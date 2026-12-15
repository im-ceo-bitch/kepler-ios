import SwiftUI

/// Platform-adaptive app chrome.
///
/// iPhone / narrow iPad windows retain TabView inside NavigationOverlayKit.
/// Regular-width iPad and Mac switch to the system NavigationSplitView model so
/// the app behaves like a first-class large-screen application rather than a
/// stretched phone interface.
struct IumrahAdaptiveAppShell<CompactContent: View, DetailContent: View>: View {
    @Environment(\.iumrahAdaptiveLayout) private var layout
    @EnvironmentObject private var chrome: AppChromeStore

    private let compactContent: CompactContent
    private let detailContent: (AppTab) -> DetailContent

    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    init(
        @ViewBuilder compact: () -> CompactContent,
        @ViewBuilder detail: @escaping (AppTab) -> DetailContent
    ) {
        compactContent = compact()
        detailContent = detail
    }

    @ViewBuilder
    var body: some View {
        if layout.usesSidebarNavigation {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                IumrahLargeScreenSidebar()
                    .navigationSplitViewColumnWidth(min: 228, ideal: 268, max: 310)
            } detail: {
                // Re-resolve the layout from the actual detail-column width.
                // A 1024pt iPad window may only leave ~700pt for content once
                // the sidebar is visible; feature grids must react to that
                // real width rather than the outer scene width.
                IumrahAdaptiveLayoutHost {
                    detailContent(chrome.currentTab)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.iumrahPageBackground.ignoresSafeArea())
                }
            }
            .navigationSplitViewStyle(.balanced)
            .environment(\.iumrahNavigationChromeStyle, .sidebar)
            .onAppear {
                columnVisibility = chrome.isImmersiveMode ? .detailOnly : .all
            }
            .onChange(of: chrome.isImmersiveMode) { _, immersive in
                withAnimation(.easeInOut(duration: 0.20)) {
                    columnVisibility = immersive ? .detailOnly : .all
                }
            }
        } else {
            SidebarDrawerHost {
                compactContent
            }
            .environment(\.iumrahNavigationChromeStyle, .drawer)
        }
    }
}

extension AppTab {
    var systemImage: String {
        switch self {
        case .home: return "house"
        case .hotels: return "building.2"
        case .booking: return "suitcase"
        case .care: return "heart.fill"
        case .account: return "person.crop.circle"
        case .flights: return "airplane"
        case .documents: return "doc.on.doc"
        }
    }

    func title(for language: AppSettingsStore.Language) -> String {
        switch self {
        case .home:
            return L10n.text("tab_home", language)
        case .hotels:
            return L10n.text("tab_hotels", language)
        case .booking:
            return L10n.text("tab_booking", language)
        case .care:
            return L10n.text("tab_care", language)
        case .flights: return "Рейсы"
        case .documents: return "Документы"
        case .account:
            switch language {
            case .russian: return "Профиль"
            case .english: return "Profile"
            case .turkish, .indonesian, .malay: return "Profil"
            case .arabic: return "الملف الشخصي"
            case .uzbek: return "Profil"
            case .uzbekCyrillic: return "Профиль"
            }
        }
    }
}
