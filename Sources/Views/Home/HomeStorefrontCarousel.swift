import SwiftUI

/// A common width and a deterministic text budget keep the lazy stack stable
/// when an off-screen card has longer copy or an image finishes loading.
struct IumrahHomeStorefrontShelf<Content: View>: View {
    private let content: Content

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

enum IumrahHomeCardGeometry {
    static let radius: CGFloat = IumrahFoundation.Radius.card
    static let mediaHeight: CGFloat = 192
    static let compactScale: CGFloat = 0.7

    static func width(_ viewport: CGFloat, accessibility: Bool, compact: Bool = false) -> CGFloat {
        let available = max(0, viewport)
        let standard = min(accessibility ? 460 : 360, available * (accessibility ? 1 : 0.88))
        return standard * (compact ? compactScale : 1)
    }

    static func panelHeight(scaled: CGFloat, compact: Bool, destination: Bool) -> CGFloat {
        if compact { return scaled * compactScale }
        return destination ? scaled * 0.74 : scaled
    }
}

struct IumrahHomeEditorialCard<Media: View>: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let compact: Bool
    let destination: Bool
    let media: () -> Media
    @ScaledMetric(relativeTo: .subheadline) private var panelHeight: CGFloat = 180
    @Environment(\.dynamicTypeSize) private var typeSize

    init(eyebrow: String, title: String, subtitle: String, compact: Bool = false,
         destination: Bool = false, @ViewBuilder media: @escaping () -> Media) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.compact = compact
        self.destination = destination
        self.media = media
    }

    var body: some View {
        let scale: CGFloat = compact ? IumrahHomeCardGeometry.compactScale : 1
        let height = IumrahHomeCardGeometry.panelHeight(scaled: panelHeight, compact: compact, destination: destination)
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { proxy in
                media().frame(width: proxy.size.width, height: proxy.size.height).clipped()
            }
            .frame(height: IumrahHomeCardGeometry.mediaHeight * scale)
            .background(Color.iumrahRaisedBackground)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: compact ? 5 : 7) {
                if !eyebrow.isEmpty {
                    Text(eyebrow)
                        .font(IumrahType.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(title)
                    .font(compact ? .headline : IumrahType.sectionTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                    .layoutPriority(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(compact ? .footnote : IumrahType.secondary)
                        .foregroundStyle(.secondary)
                        .lineLimit(compact ? 2 : 4)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(compact ? IumrahFoundation.Space.sm : IumrahDesign.cardPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: height, alignment: .topLeading)
            .background(Color.iumrahCardBackground)
        }
        .containerRelativeFrame(.horizontal) { width, _ in
            IumrahHomeCardGeometry.width(width, accessibility: typeSize.isAccessibilitySize, compact: compact)
        }
        .iumrahSurface(radius: IumrahHomeCardGeometry.radius)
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
    var destination = false

    var body: some View {
        IumrahHomeEditorialCard(eyebrow: eyebrow, title: title, subtitle: subtitle,
                                compact: compact, destination: destination) {
            Image(image).resizable().scaledToFill()
        }
    }
}

/// The planner and the voice guide share one footprint, regardless of title
/// length. The audio artwork uses the real guide's idle, non-recording state.
struct IumrahHomeOrbitCard: View {
    enum Artwork { case planner, voiceGuide }

    let title: String
    var artwork: Artwork = .planner
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var titleHeight: CGFloat = 54

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                switch artwork {
                case .planner:
                    IumrahOrbitV5(
                        diameter: max(1, min(340, min(proxy.size.width - 12, proxy.size.height - 8))),
                        logo: Image("HeaderWordmarkLight").renderingMode(.template),
                        accessibilityTitle: title
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .voiceGuide:
                    ZStack {
                        AdvisorVoiceGradient(amplitude: 0.12, isSpeaking: false, bottomOverscan: 0)
                        Image(systemName: "waveform")
                            .font(.system(size: 68, weight: .medium))
                            .foregroundStyle(Color.iumrahInk)
                    }
                }
            }
            .frame(height: 282)
            .clipped()
            .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.iumrahInk)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity)
                .frame(height: typeSize.isAccessibilitySize ? titleHeight * 1.5 : titleHeight)
        }
        .containerRelativeFrame(.horizontal) { width, _ in
            IumrahHomeCardGeometry.width(width, accessibility: typeSize.isAccessibilitySize)
        }
        .iumrahSurface(radius: IumrahHomeCardGeometry.radius, fill: .iumrahTertiaryBackground)
        .contentShape(RoundedRectangle(cornerRadius: IumrahHomeCardGeometry.radius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}
