import SwiftUI

/// Discovery uses the same foundation as the rest of iumrah. This layer only
/// expresses reusable presentation roles; providers and stores own all facts.
enum IumrahDiscoveryLayout {
    static let searchOverlap: CGFloat = 40
    static let formSpacing = IumrahFoundation.Space.sm
    static let resultSpacing = IumrahFoundation.Space.md
    static let sectionSpacing = IumrahFoundation.Space.section
    static let imageHeight: CGFloat = 210
    static let readableWidth: CGFloat = 570
}

/// Content filters are opaque, not simulated glass. Native Liquid Glass stays
/// with navigation/search chrome. Every filter has a full 44pt hit target.
struct IumrahDiscoveryFilterLabel: View {
    let title: String
    var symbol: String? = nil
    var selected = false
    var menu = false

    var body: some View {
        HStack(spacing: IumrahFoundation.Space.xs) {
            if let symbol {
                Image(systemName: symbol).font(.subheadline.weight(.medium)).accessibilityHidden(true)
            }
            Text(title).font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: true, vertical: false)
            if menu { Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true) }
        }
        .padding(.horizontal, IumrahFoundation.Space.md)
        .padding(.vertical, IumrahFoundation.Space.xs)
        .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
        .foregroundStyle(selected ? Color.iumrahPrimaryButtonText : Color.primary)
        .background(selected ? Color.iumrahPrimaryButtonBackground : Color.iumrahCardBackground, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.primary.opacity(selected ? 0 : 0.09), lineWidth: 0.75).allowsHitTesting(false) }
        .contentShape(Capsule())
    }
}

/// Actual search state supplied by the owner. Loading, no matching results
/// and failed requests remain distinguishable, never synthetic offers.
struct IumrahDiscoveryStatus: View {
    enum Kind: Equatable { case loading, empty, failed }
    let kind: Kind
    let title: String
    var detail: String? = nil
    var symbol = "magnifyingglass"
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            HStack(alignment: .center, spacing: IumrahFoundation.Space.sm) {
                if kind == .loading {
                    ProgressView().frame(width: 36, height: 36).accessibilityHidden(true)
                } else {
                    Image(systemName: symbol).font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.secondary).frame(width: 36, height: 36).accessibilityHidden(true)
                }
                Text(title).font(IumrahType.cardTitle)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let detail, !detail.isEmpty {
                Text(detail).font(IumrahType.secondary).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(IumrahSecondaryButtonStyle())
            }
        }
        .iumrahLiveInformationCard()
        .accessibilityElement(children: .contain)
    }
}

/// A selected option is not a separate reservation. Its owner decides
/// whether the choice is eligible and performs real selection.
struct IumrahDiscoveryChoiceLabel: View {
    let title: String
    var subtitle: String? = nil
    var symbol: String? = nil
    var selected = false

    var body: some View {
        HStack(alignment: .top, spacing: IumrahFoundation.Space.sm) {
            if let symbol { Image(systemName: symbol).font(.title3.weight(.medium)).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                Text(title).font(IumrahType.cardTitle).fixedSize(horizontal: false, vertical: true)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(IumrahType.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(selected ? Color.primary : Color.secondary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
        .iumrahLiveInformationCard(padding: IumrahFoundation.Space.md, selected: selected)
        .accessibilityElement(children: .combine)
    }
}

/// Sticky action inserted in the native safe area or in a fixed stack footer.
/// Only its own height is reserved: no manual screen-height compensation.
struct IumrahDiscoveryFooter<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(spacing: 0) {
            Divider()
            content
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.vertical, IumrahFoundation.Space.sm)
                .frame(maxWidth: IumrahDiscoveryLayout.readableWidth)
                .frame(maxWidth: .infinity)
        }
        .background(Color.iumrahPageBackground)
    }
}

extension View {
    /// Keeps an existing native date picker/stepper/popup and its bindings.
    func iumrahDiscoveryFormRow() -> some View { iumrahFieldSurface(.standard) }
}
