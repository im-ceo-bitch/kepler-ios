import SwiftUI

/// A reusable Booking-like interaction in iumrah's own graphite language.
/// Content owns the real search fields and action; the shell never fabricates results.
struct IumrahGraphiteSearchSurface<Content: View>: View {
    @Binding var isExpanded: Bool
    let summary: String
    let summaryVariants: [String]
    @State private var displayedSummary: String
    @State private var headlineOpacity: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let subtitle: String
    let content: Content
    @Environment(\.iumrahSearchPullActive) private var pulling
    @Environment(\.journeyRefreshing) private var refreshing
    @EnvironmentObject private var settings: AppSettingsStore


    init(isExpanded: Binding<Bool>, summary: String, subtitle: String, summaryVariants: [String] = [],
         @ViewBuilder content: () -> Content) {
        _isExpanded = isExpanded
        self.summary = summary
        self.summaryVariants = summaryVariants
        _displayedSummary = State(initialValue: summary)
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
                        .font(.system(size: 23, weight: .medium))
                    VStack(alignment: .leading, spacing: 3) {
                        // Keep the form still while a longer localized headline cycles in.
                        ZStack(alignment: .leading) {
                            ForEach(summaryVariants.indices, id: \.self) { index in
                                Text(summaryVariants[index]).hidden().accessibilityHidden(true)
                            }
                            Text(displayedSummary)
                                .contentTransition(.identity)
                                .opacity(headlineOpacity)
                        }
                        .font(IumrahType.cardTitle)
                        .fixedSize(horizontal: false, vertical: true)
                        Text(subtitle).font(IumrahType.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(Color.primary)
                .padding(.horizontal, IumrahFoundation.Space.md)
                .padding(.vertical, IumrahFoundation.Space.sm)
                .frame(minHeight: IumrahFoundation.Size.fieldHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isExpanded
                ? IumrahNavigationCopy.text(settings.language, "Свернуть поиск", "Collapse search", "Qidiruvni yopish", "Қидирувни ёпиш", "طي البحث", "Aramayı daralt", "Ciutkan pencarian", "Kecilkan carian")
                : IumrahNavigationCopy.text(settings.language, "Изменить параметры", "Edit search", "Qidiruv shartlarini o‘zgartirish", "Қидирув шартларини ўзгартириш", "تعديل البحث", "Aramayı düzenle", "Ubah pencarian", "Ubah carian"))

            if isExpanded {
                Divider()
                content
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, IumrahFoundation.Space.md)
                .padding(.vertical, IumrahFoundation.Space.sm)
                .transition(.opacity)
            }
        }
        .frame(minHeight: IumrahFoundation.Size.fieldHeight)
        .modifier(IumrahAnimatedSearchBorder(forceOnEfficiency: true))
        // Fade the only text layer out, replace while invisible, then fade in.
        // A parent-wide animation can otherwise render two headlines together.
        .task(id: summary) {
            if reduceMotion || displayedSummary == summary {
                displayedSummary = summary
                headlineOpacity = 1
                return
            }
            withAnimation(.easeOut(duration: 0.12)) { headlineOpacity = 0 }
            do { try await Task.sleep(for: .milliseconds(140)) } catch { return }
            guard !Task.isCancelled else { return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { displayedSummary = summary }
            withAnimation(.easeIn(duration: 0.18)) { headlineOpacity = 1 }
        }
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

/// One opaque search surface and the original moving monochrome border.
struct IumrahAnimatedSearchBorder: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var radius: CGFloat = IumrahFoundation.Radius.hero
    var guidance: Bool = false
    var greenAccent: Bool = false
    var animate: Bool = true
    var forceOnEfficiency = false
    func body(content: Content) -> some View {
        content
            .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                if animate { IumrahDecorativeTimeline(maxFPS: 24, staticWhenConstrained: !forceOnEfficiency) { date in
                    let rotation = reduceMotion ? 0 : date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 5) * 72
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(AngularGradient(colors: greenAccent ? [Color(red: 0.08, green: 0.55, blue: 0.30), Color(red: 0.40, green: 0.88, blue: 0.55), .white, Color(red: 0.14, green: 0.65, blue: 0.39), Color(red: 0.08, green: 0.55, blue: 0.30)] : guidance ? [Color(red: 0.96, green: 0.66, blue: 0.08), Color(red: 1, green: 0.83, blue: 0.33), .white, Color(red: 1, green: 0.92, blue: 0.65), Color(red: 0.96, green: 0.66, blue: 0.08)] : [.black, .black, .white, .gray, .black, .white, .black],
                            center: .center, startAngle: .degrees(rotation), endAngle: .degrees(rotation + 360)), lineWidth: 3)
                        .allowsHitTesting(false)
                } } else {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.20), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
    }
}
