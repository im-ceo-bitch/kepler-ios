import SwiftUI

/// Opaque operational data surface; the caller supplies actual data and actions.
struct IumrahLiveInformationCardStyle: ViewModifier {
    var padding: CGFloat = IumrahDesign.cardPadding
    var selected = false
    var selectionColor: Color = .primary
    var surface: Color = .iumrahCardBackground

    func body(content: Content) -> some View {
        content.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(surface, in: RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous)
                    .strokeBorder(selected ? selectionColor : Color.primary.opacity(0.07), lineWidth: selected ? 1.5 : 0.75)
                    .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous))
    }
}

extension View {
    func iumrahLiveInformationCard(padding: CGFloat = IumrahDesign.cardPadding, selected: Bool = false,
                                   selectionColor: Color = .primary, surface: Color = .iumrahCardBackground) -> some View {
        modifier(IumrahLiveInformationCardStyle(padding: padding, selected: selected, selectionColor: selectionColor, surface: surface))
    }
}

/// Real status progress: never calculates the booking status itself.
struct IumrahJourneyProgress: View {
    let current: Int
    let total: Int
    let accessibilityTitle: String
    var body: some View {
        let count = max(1, total)
        let safe = min(max(current, 0), count)
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { index in
                Capsule().fill(index < safe ? Color.primary : Color.secondary.opacity(0.18)).frame(height: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue("\(safe) из \(count)")
    }
}

struct IumrahJourneyTimelineNode: View {
    enum State { case completed, current, upcoming }
    let state: State
    let tint: Color
    var currentDot: Color = .white
    var body: some View {
        ZStack {
            Circle().fill(state == .upcoming ? Color.iumrahPageBackground : tint)
                .overlay {
                    if state == .upcoming {
                        Circle().strokeBorder(Color.secondary.opacity(0.55), lineWidth: 1.5)
                    }
                }
            if state == .completed {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
            } else if state == .current {
                Circle().fill(currentDot).frame(width: 7, height: 7)
            }
        }
        .frame(width: 25, height: 25)
        .accessibilityHidden(true)
    }
}
