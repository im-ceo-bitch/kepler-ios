#if IUMRAH_AI_PILOT
import SwiftUI
import UIKit

@MainActor
struct IumrahAIComposer: View {
    @Binding var text: String
    let focused: Binding<Bool>
    let copy: IumrahAICopy
    let placeholder: String
    let running: Bool
    let canSend: Bool
    let canSearch: Bool
    let send: () -> Void
    let stop: () -> Void
    let search: (String) -> Void
    let plan: () -> Void
    let canOpenVoice: Bool
    let openVoice: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.legibilityWeight) private var weight
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 18
    @StateObject private var editor = IumrahAIComposerSession()
    @State private var feedback = 0

    private var action: IumrahAIComposerPolicy.Action? {
        IumrahAIComposerPolicy.action(running: running, canSend: canSend,
                                      composing: editor.composing, keyboard: false)
    }

    var body: some View {
        let compact = verticalSize == .compact
        let stacked = type.isAccessibilitySize && !compact
        let font = UIFont.systemFont(ofSize: fontSize, weight: weight == .bold ? .semibold : .regular)
        let metrics = IumrahAIComposerPolicy.Metrics(lineHeight: font.lineHeight,
                                                     compact: compact, accessibility: type.isAccessibilitySize)
        let height = metrics.height(for: editor.height)
        ZStack(alignment: .bottom) {
            // Preserve the same first responder across type, size and keyboard changes.
            IumrahAIComposerField(text: $text, focused: focused, session: editor,
                                  font: font, metrics: metrics, placeholder: placeholder,
                                  sendTitle: copy.send, command: { perform(keyboard: true) })
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .padding(.horizontal, stacked ? 12 : 50)
                .padding(.bottom, stacked ? 44 : 0)
            HStack(spacing: 0) {
                catalogue
                Spacer(minLength: 0)
                primary
            }
            .padding(.bottom, stacked ? 0 : (metrics.minimum - 44) / 2)
        }
        .padding(6)
        .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: height)
        .frame(maxWidth: 640)
        .padding(.horizontal, 14)
        .padding(.vertical, compact ? 4 : 8)
        .frame(maxWidth: .infinity)
        .background(Color.iumrahPageBackground)
        .sensoryFeedback(.selection, trigger: feedback)
    }

    private var catalogue: some View {
        Menu {
            Button(copy.voiceTitle, systemImage: "waveform") {
                if canOpenVoice && !editor.hasMarkedText { openVoice() }
            }
            .disabled(!canOpenVoice)
            .accessibilityIdentifier("iumrah.ai.voice.menu")
            Button(copy.journey, systemImage: "airplane") {
                guard IumrahAIComposerPolicy.allowsSearch(running: running, canSearch: canSearch,
                                                          composing: editor.hasMarkedText) else { return }
                plan()
            }
            .disabled(!canSearch)
            .accessibilityIdentifier("iumrah.ai.plan.menu")
            Divider()
            Button(copy.makkah) { find("Makkah") }
                .disabled(!canSearch)
                .accessibilityIdentifier("iumrah.ai.search.Makkah")
            Button(copy.madinah) { find("Madinah") }
                .disabled(!canSearch)
                .accessibilityIdentifier("iumrah.ai.search.Madinah")
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(Color.iumrahInk)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(copy.travelMenu)
        .accessibilityIdentifier("iumrah.ai.catalogue")
        .disabled(!IumrahAIComposerPolicy.allowsSearch(running: running, canSearch: canSearch || canOpenVoice,
                                                       composing: editor.composing))
    }

    @ViewBuilder private var primary: some View {
        if !running && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !editor.composing {
            Button {
                guard canOpenVoice, !editor.hasMarkedText, !running else { return }
                openVoice()
            } label: {
                Image(systemName: "waveform")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Color.iumrahOnAccent)
                    .frame(width: 38, height: 38)
                    .background(Color.iumrahAccent, in: Circle())
                    .frame(minWidth: 44, minHeight: 44).contentShape(Circle())
            }
            .buttonStyle(.plain).disabled(!canOpenVoice)
            .accessibilityLabel(copy.voiceTitle)
            .accessibilityIdentifier("iumrah.ai.voice.open")
        } else { textPrimary }
    }

    private var textPrimary: some View {
        Button { perform(keyboard: false) } label: {
            Image(systemName: running ? "stop.fill" : "arrow.up")
                .font(.system(size: running ? 15 : 20, weight: .bold))
                .foregroundStyle(Color.iumrahOnAccent)
                .frame(width: 38, height: 38)
                .background(Color.iumrahAccent.opacity(action == nil ? 0.32 : 1), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .accessibilityLabel(running ? copy.stop : copy.send)
        .accessibilityIdentifier(running ? "iumrah.ai.stop" : "iumrah.ai.send")
    }

    private func perform(keyboard: Bool) {
        // Recheck the actual editor, even if the button was drawn before IME marked a range.
        let next = IumrahAIComposerPolicy.action(running: running, canSend: canSend,
                                                composing: editor.hasMarkedText, keyboard: keyboard)
        switch next {
        case .stop:
            stop()
        case .send:
            guard editor.view?.text == text else { return }
            send()
        case nil:
            return
        }
        feedback &+= 1
    }

    private func find(_ city: String) {
        guard IumrahAIComposerPolicy.allowsSearch(running: running, canSearch: canSearch,
                                                 composing: editor.hasMarkedText) else { return }
        search(city)
    }
}
#endif
