import SwiftUI

/// Summary and expandable fields share one opaque card across the travel catalogues.
struct IumrahGraphiteSearchSurface<Content: View>: View {
    @Binding var isExpanded: Bool
    let summary: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let subtitle: String
    let content: Content
    @Environment(\.iumrahSearchPullActive) private var pulling
    @Environment(\.journeyRefreshing) private var refreshing
    @EnvironmentObject private var settings: AppSettingsStore

    init(isExpanded: Binding<Bool>, summary: String, subtitle: String,
         @ViewBuilder content: () -> Content) {
        _isExpanded = isExpanded
        self.summary = summary
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : IumrahFoundation.Motion.change) {
                    isExpanded.toggle()
                }
                IumrahHaptics.selection()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 18, weight: .medium))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(summary)
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(subtitle).font(IumrahType.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(Color.iumrahInk)
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.vertical, 12)
                .frame(minHeight: IumrahDesign.controlHeight)
                .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: IumrahDesign.compactRadius, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: IumrahDesign.compactRadius, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityHint(isExpanded
                ? IumrahNavigationCopy.text(settings.language, "Свернуть поиск", "Collapse search", "Qidiruvni yopish", "Қидирувни ёпиш", "طي البحث", "Aramayı daralt", "Ciutkan pencarian", "Kecilkan carian")
                : IumrahNavigationCopy.text(settings.language, "Изменить параметры", "Edit search", "Qidiruv shartlarini o‘zgartirish", "Қидирув шартларини ўзгартириш", "تعديل البحث", "Aramayı düzenle", "Ubah pencarian", "Ubah carian"))

            if isExpanded {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
                    .transition(.opacity)
            }
        }
        .padding(8)
        .modifier(IumrahSearchCardSurface())
        .onChange(of: pulling || refreshing) { _, active in
            if active { isExpanded = false }
        }
    }
}

/// A measured, bounded viewport for long search forms. Unlike ViewThatFits,
/// this mounts the controls once and preserves their focus and sheet state.
struct IumrahCompactSearchFields<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var measuredHeight: CGFloat = 330
    private var limit: CGFloat { dynamicTypeSize.isAccessibilitySize ? 420 : 330 }
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        ScrollView(.vertical, showsIndicators: measuredHeight > limit) {
            content.frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    if height > 0 { measuredHeight = height }
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(measuredHeight, limit))
    }
}

/// Static search and help surface with the same shape for clipping and border.
struct IumrahSearchCardSurface: ViewModifier {
    var radius: CGFloat = IumrahDesign.cardRadius

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(Color.iumrahCardBackground, in: shape)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Color.iumrahLine, lineWidth: 0.75).allowsHitTesting(false)
            }
    }
}
