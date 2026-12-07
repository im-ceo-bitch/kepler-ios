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
            LazyHStack(alignment: .top, spacing: 14) {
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
    static let radius: CGFloat = 32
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
            .frame(height: 192 * scale)
            .background(Color(white: 0.93))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: compact ? 4 : 8) {
                HStack(spacing: 5) {
                    Image(systemName: symbol).accessibilityHidden(true)
                    Text(eyebrow).lineLimit(2)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.forward").accessibilityHidden(true)
                }.font(compact ? .caption2.weight(.semibold) : .caption.weight(.semibold)).foregroundStyle(Color.black.opacity(0.62))
                Text(title).font(.system(compact ? .headline : .title2, design: .rounded, weight: .bold)).foregroundStyle(Color.black).lineLimit(compact ? 2 : 3).minimumScaleFactor(0.8)
                Text(subtitle).font(compact ? .caption : .subheadline).foregroundStyle(Color.black.opacity(0.68)).lineLimit(compact ? 2 : 3).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(compact ? 12 : 18)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: panelHeight * scale, alignment: .topLeading)
            .background(Color.white)
        }
        .containerRelativeFrame(.horizontal) { width, _ in IumrahHomeCardGeometry.width(width, accessibility: typeSize.isAccessibilitySize, compact: compact) }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: IumrahHomeCardGeometry.radius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: IumrahHomeCardGeometry.radius, style: .continuous).strokeBorder(Color.black.opacity(0.07), lineWidth: 0.75) }
        .contentShape(RoundedRectangle(cornerRadius: IumrahHomeCardGeometry.radius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([eyebrow, title, subtitle].joined(separator: ", "))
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
