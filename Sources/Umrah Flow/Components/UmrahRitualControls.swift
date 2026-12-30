import SwiftUI

struct UmrahIconButton: View {
    let systemName: String
    var foreground: Color? = nil
    var accent: Color? = nil
    var accessibilityLabel: String
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let palette = UmrahFlowPalette.standard

    var body: some View {
        IumrahIconButton(
            systemName: systemName,
            size: IumrahDesign.iconControlSize,
            fontSize: 15,
            foreground: foreground ?? palette.textPrimary,
            tint: accent?.opacity(0.34),
            accessibilityLabel: accessibilityLabel,
            action: action
        )
    }
}

struct UmrahRitualModeBar: View {
    @Binding var mode: UmrahFlowState.RitualMode
    let language: UmrahGuideLanguage
    let onModeChanged: () -> Void

    var body: some View {
        IumrahHeaderPills(
            labels: [UmrahFlowCopy.listening(language), UmrahFlowCopy.reading(language)],
            symbols: ["waveform", "text.book.closed"],
            selection: mode == .listening ? 0 : 1
        ) { index in
            let newMode: UmrahFlowState.RitualMode = index == 0 ? .listening : .reading
            guard newMode != mode else { return }
            mode = newMode
            onModeChanged()
        }
        .padding(.vertical, 4)
    }
}
