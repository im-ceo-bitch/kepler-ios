import SwiftUI

struct UmrahFlowHeader: View {
    let title: String
    let progress: Double
    let stageNumber: Int
    let language: UmrahGuideLanguage
    let onClose: () -> Void
    let onOpenNavigator: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let primary = Color.iumrahInk
    private let secondary = Color.iumrahMuted
    private var normalized: Double { max(0, min(1, progress)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                IumrahIconButton(systemName: "chevron.backward", size: 44,
                    foreground: primary, accessibilityLabel: UmrahFlowCopy.closeFlowLabel, action: onClose)

                Spacer(minLength: 4)
                Image("HeaderWordmarkLight")
                    .resizable().renderingMode(.template).scaledToFit()
                    .frame(maxWidth: 120, maxHeight: 36)
                    .foregroundStyle(primary).accessibilityLabel("iumrah")
                Spacer(minLength: 4)
                IumrahIconButton(systemName: "list.bullet", size: 44,
                    foreground: primary, accessibilityLabel: UmrahFlowCopy.chooseStageLabel, action: onOpenNavigator)
            }

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(UmrahTawafCopy.routeStage(language, current: stageNumber))
                        .font(.caption)
                        .foregroundStyle(secondary)
                    Text(title)
                        .font(IumrahType.sectionTitle)
                        .foregroundStyle(primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(Int((normalized * 100).rounded()))%")
                        .font(IumrahType.cardTitle)
                        .monospacedDigit()
                        .foregroundStyle(primary)
                    Text(UmrahTawafCopy.routeProgress(language))
                        .font(.caption)
                        .foregroundStyle(secondary)
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.iumrahLine)
                    Capsule().fill(primary)
                        .frame(width: proxy.size.width * normalized)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: normalized)
                }
            }
            .frame(height: 5)
            .accessibilityLabel(UmrahTawafCopy.routeProgress(language))
            .accessibilityValue("\(Int((normalized * 100).rounded()))%")
        }
        .padding(.horizontal, IumrahDesign.pagePadding)
        .padding(.top, 5)
        .padding(.bottom, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.iumrahPageBackground.ignoresSafeArea(edges: .top))
    }
}
