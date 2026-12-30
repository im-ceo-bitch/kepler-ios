import SwiftUI
import UIKit

/// Stops rubber-band overscroll without offset compensation or refresh gestures.
struct IumrahNoVerticalBounce: UIViewRepresentable {
    final class Marker: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            configureScrollView()
        }
        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            configureScrollView()
        }
        func configureScrollView() {
            var ancestor = superview
            while let view = ancestor {
                if let scroll = view as? UIScrollView {
                    scroll.bounces = false
                    scroll.alwaysBounceVertical = false
                    return
                }
                ancestor = view.superview
            }
        }
    }
    func makeUIView(context: Context) -> Marker {
        let view = Marker(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }
    func updateUIView(_ uiView: Marker, context: Context) {
        uiView.configureScrollView()
    }
}

/// Shared opaque selection row. The accessibility layout keeps each option multiline.
struct IumrahPillSelector<Value: Hashable>: View {
    struct Option {
        let value: Value
        let title: String
        let enabled: Bool
        init(_ value: Value, _ title: String, enabled: Bool = true) {
            self.value = value
            self.title = title
            self.enabled = enabled
        }
    }

    let options: [Option]
    let selection: Value
    let onSelect: (Value) -> Void
    var height: CGFloat = IumrahFoundation.Size.navigationCapsuleHeight
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: IumrahFoundation.Space.xs) {
                ForEach(options.indices, id: \.self) { index in
                    let option = options[index]
                    Button {
                        guard option.enabled else { return }
                        IumrahHaptics.selection()
                        onSelect(option.value)
                    } label: {
                        IumrahDiscoveryChoiceLabel(title: option.title, selected: selection == option.value)
                    }
                    .buttonStyle(.plain)
                    .disabled(!option.enabled)
                    .opacity(option.enabled ? 1 : 0.45)
                    .accessibilityAddTraits(selection == option.value ? .isSelected : [])
                }
            }
        } else {
            IumrahHeaderPills(
                labels: options.map(\.title),
                symbols: [],
                selection: options.firstIndex { $0.value == selection },
                enabled: options.map(\.enabled),
                textOnly: true,
                horizontalInset: 0
            ) { index in
                guard options.indices.contains(index), options[index].enabled else { return }
                onSelect(options[index].value)
            }
            .frame(minHeight: max(height, IumrahFoundation.Size.minimumTapTarget))
        }
    }
}

/// Single layout contract shared by the root and purchase flows.
struct IumrahHeaderButton: View {
    static let diameter = IumrahFoundation.Size.chromeDiameter
    static let spacing: CGFloat = 6
    static let pairWidth: CGFloat = diameter * 2 + spacing
    let systemName: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        IumrahIconButton(systemName: systemName,
            size: Self.diameter, fontSize: 18, foreground: .iumrahInk,
            accessibilityLabel: accessibilityLabel, action: action)
    }
}

/// No inherited button style: every child owns its single native circle.
struct IumrahNativeHeaderActionGroup<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        HStack(spacing: IumrahHeaderButton.spacing) { content }
    }
}

struct IumrahJourneySheetStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(IumrahFoundation.Radius.card)
            .presentationBackground(Color.iumrahPageBackground)
    }
}

/// Brand, back and contextual actions remain in normal reading order on a compact row.
struct IumrahJourneyNavigationRow<Actions: View>: View {
    let backLabel: String
    let back: () -> Void
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        IumrahTabNavigationRow {
            IumrahHeaderButton(systemName: "chevron.backward", accessibilityLabel: backLabel, action: back)
        } trailing: {
            actions()
        }
        .padding(.top, 10)
    }
}

struct IumrahJourneyHeader<Summary: View>: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var settings: AppSettingsStore
    @ObservedObject private var notifications = ClientNotificationCenter.shared
    @Environment(\.journeyTopInset) private var topInset
    var showsNotifications: Bool = false
    let onBack: (() -> Void)?
    let pageBackground: Color
    let summary: Summary
    struct FlightHeading {
        let title: String
    }
    let flightHeading: FlightHeading?

    init(showsNotifications: Bool = false, pageBackground: Color = .iumrahPageBackground,
         flightHeading: FlightHeading? = nil, onBack: (() -> Void)? = nil, @ViewBuilder summary: () -> Summary) {
        self.showsNotifications = showsNotifications
        self.onBack = onBack
        self.pageBackground = pageBackground
        self.summary = summary()
        self.flightHeading = flightHeading
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            IumrahJourneyNavigationRow(
                backLabel: IumrahAccessibilityCopy.text(settings.language, ru: "Назад", en: "Back", uz: "Orqaga", cy: "Орқага", tr: "Geri", id: "Kembali"),
                back: { if let onBack { onBack() } else { dismiss() } }
            ) {
                if showsNotifications {
                    notificationButton
                }
                IumrahSignatureHelpButton()
            }
            if let heading = flightHeading {
                // The editable search card directly below already presents both airport codes.
                Text(heading.title)
                    .font(IumrahType.sectionTitle)
                    .foregroundStyle(Color.iumrahInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, IumrahDesign.pagePadding)
            }
            summary
                .foregroundStyle(Color.iumrahInk)
                .padding(.horizontal, IumrahDesign.pagePadding)
        }
        .padding(.top, topInset)
        .background(pageBackground)
        .background(IumrahNoVerticalBounce())
    }

    private var notificationButton: some View {
        IumrahHeaderButton(systemName: notifications.unreadCount > 0 ? "bell.badge" : "bell",
            accessibilityLabel: IumrahAccessibilityCopy.text(settings.language,
                ru: "Уведомления", en: "Notifications", uz: "Bildirishnomalar", cy: "Билдиришномалар", tr: "Bildirimler", id: "Notifikasi")) { chrome.openNotifications() }
            .overlay(alignment: .topTrailing) {
                if notifications.unreadCount > 0 {
                    Text(notifications.unreadCount > 99 ? "99+" : String(notifications.unreadCount))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.iumrahPrimaryButtonText)
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(Color.iumrahPrimaryButtonBackground, in: Capsule())
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .accessibilityValue(String(notifications.unreadCount))
    }
}

/// Resize URLs of the same photo must not occupy multiple collage cells.
enum IumrahHotelPhotoIdentity {
    static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { value in
            guard !value.isEmpty else { return false }
            guard var url = URLComponents(string: value) else { return seen.insert(value).inserted }
            let sizing = Set(["width", "height", "w", "h", "size", "quality", "q", "fit", "format", "auto", "resize", "crop", "dpr", "imwidth", "impolicy"])
            url.queryItems = url.queryItems?.filter { !sizing.contains($0.name.lowercased()) }.sorted {
                ($0.name, $0.value ?? "") < ($1.name, $1.value ?? "")
            }
            if url.queryItems?.isEmpty == true { url.queryItems = nil }
            url.fragment = nil
            url.scheme = url.scheme?.lowercased()
            url.host = url.host?.lowercased()
            return seen.insert(url.string ?? value).inserted
        }
    }
}

private struct JourneyTopInsetKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
private struct JourneyRefreshingKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var journeyTopInset: CGFloat {
        get { self[JourneyTopInsetKey.self] }
        set { self[JourneyTopInsetKey.self] = newValue }
    }
    var journeyRefreshing: Bool {
        get { self[JourneyRefreshingKey.self] }
        set { self[JourneyRefreshingKey.self] = newValue }
    }
}

/// Apply the safe-area inset to the header while allowing the page to scroll under it.
struct IumrahJourneyRefresh: ViewModifier {
    let action: () async -> Void
    func body(content: Content) -> some View {
        GeometryReader { viewport in
            content
                .environment(\.journeyTopInset, viewport.safeAreaInsets.top)
                .environment(\.journeyRefreshing, false)
                .environment(\.iumrahSearchPullActive, false)
                .ignoresSafeArea(.container, edges: .top)
                .background(Color.iumrahPageBackground.ignoresSafeArea())
        }
        .modifier(IumrahHelpOverlayHost(enabled: true))
    }
}
