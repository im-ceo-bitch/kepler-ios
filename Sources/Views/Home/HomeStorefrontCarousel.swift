import SwiftUI

/// Shared editorial shelf for Home. The horizontal scroll owns the card width,
/// so split-view, compact iPhones and large screens use the actual viewport.
struct IumrahHomeStorefrontShelf<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: IumrahDiscoveryLayout.resultSpacing) {
                content
            }
            .scrollTargetLayout()
            .padding(.vertical, 2)
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
    }
}

/// Shared geometry for editorial cards. Compact activities are 70% in both axes.
enum IumrahHomeCardGeometry {
    static let radius: CGFloat = IumrahFoundation.Radius.card
    static let mediaHeight: CGFloat = 192
    static func width(_ viewport: CGFloat, accessibility: Bool, compact: Bool = false) -> CGFloat {
        min(viewport, max(1, min(accessibility ? 460 : 360, viewport * (accessibility ? 1 : 0.88)))) * (compact ? 0.7 : 1)
    }
}

struct IumrahHomeEditorialCard<Media: View>: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    var compact = false
    var symbol = "arrow.up.forward"
    let media: () -> Media
    @ScaledMetric(relativeTo: .body) private var panelHeight: CGFloat = 192
    @Environment(\.dynamicTypeSize) private var typeSize
    init(eyebrow: String, title: String, subtitle: String, compact: Bool = false, symbol: String = "arrow.up.forward", @ViewBuilder media: @escaping () -> Media) {
        self.eyebrow = eyebrow; self.title = title; self.subtitle = subtitle
        self.compact = compact; self.symbol = symbol; self.media = media
    }
    var body: some View {
        let scale: CGFloat = compact ? 0.7 : 1
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { proxy in
                media().frame(width: proxy.size.width, height: proxy.size.height).clipped()
            }
            .frame(height: IumrahHomeCardGeometry.mediaHeight * scale)
            .background(Color(white: 0.93))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: compact ? 5 : 10) {
                if !eyebrow.isEmpty {
                    Text(eyebrow).font(IumrahType.caption.weight(.medium)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(title).font(compact ? IumrahType.cardTitle : IumrahType.sectionTitle)
                    .foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                if !subtitle.isEmpty {
                    Text(subtitle).font(IumrahType.secondary).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(compact ? IumrahFoundation.Space.sm : IumrahDesign.cardPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(minHeight: panelHeight * scale, alignment: .topLeading)
            .background(Color.iumrahCardBackground)
        }
        .containerRelativeFrame(.horizontal) { width, _ in IumrahHomeCardGeometry.width(width, accessibility: typeSize.isAccessibilitySize, compact: compact) }
        .background(Color.iumrahCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: IumrahHomeCardGeometry.radius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: IumrahHomeCardGeometry.radius, style: .continuous).strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75) }
        .contentShape(RoundedRectangle(cornerRadius: IumrahHomeCardGeometry.radius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([eyebrow, title, subtitle].filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

struct IumrahHomeStorefrontCard: View {
    let image: String
    let eyebrow: String
    let title: String
    let subtitle: String
    var compact = false
    var symbol = "arrow.up.forward"
    var body: some View {
        IumrahHomeEditorialCard(eyebrow: eyebrow, title: title, subtitle: subtitle, compact: compact, symbol: symbol) {
            GeometryReader { proxy in
                Image(image).resizable().scaledToFill().frame(width: proxy.size.width, height: proxy.size.height).clipped()
            }
        }
    }
}

/// Same storefront geometry; the animation occupies approximately 90% of the card.
struct IumrahHomeOrbitCard: View {
    let title: String
    var centerText: String? = nil
    var services: [IumrahOrbitV5Service] = IumrahOrbitV5Service.showcase
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var panelHeight: CGFloat = 192
    @ScaledMetric(relativeTo: .headline) private var titleHeight: CGFloat = 40
    var body: some View {
        let height = IumrahHomeCardGeometry.mediaHeight + panelHeight
        let footer = max(height * 0.10, titleHeight)
        VStack(spacing: 0) {
            GeometryReader { proxy in
                IumrahOrbitV5(services: services, diameter: min(340, min(proxy.size.width - 12, proxy.size.height - 8)), lightOnDark: true, logo: Image("HeaderWordmarkDark"), accessibilityTitle: title, centerText: centerText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }.frame(height: max(100, height - footer)).accessibilityHidden(true)
            Text(title).font(.system(.headline, design: .default, weight: .semibold)).foregroundStyle(.white)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 2).minimumScaleFactor(0.8)
                .multilineTextAlignment(.center).padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: footer)
        }
        .containerRelativeFrame(.horizontal) { width, _ in IumrahHomeCardGeometry.width(width, accessibility: typeSize.isAccessibilitySize) }
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: IumrahHomeCardGeometry.radius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: IumrahHomeCardGeometry.radius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, centerText].compactMap { $0 }.joined(separator: ", "))
    }
}
