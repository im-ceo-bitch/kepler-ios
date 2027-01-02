#if IUMRAH_AI_PILOT
import Foundation

enum IumrahAIComposerPolicy {
    enum Action { case send, stop }

    /// The physical shortcut is always "send". It must not cancel an answer if
    /// generation starts between two keypresses or while Return is held down.
    static func action(running: Bool, canSend: Bool, composing: Bool, keyboard: Bool) -> Action? {
        if running { return keyboard ? nil : .stop }
        return canSend && !composing ? .send : nil
    }

    static func allowsSearch(running: Bool, canSearch: Bool, composing: Bool) -> Bool {
        canSearch && !running && !composing
    }

    struct Metrics: Equatable {
        let inset: CGFloat
        let minimum: CGFloat
        let maximum: CGFloat

        init(lineHeight: CGFloat, compact: Bool, accessibility: Bool) {
            // Keep room for the transcript above the keyboard in landscape and at AX sizes.
            let lines = compact ? (accessibility ? 1 : 2) : (accessibility ? 2 : 6)
            let line = max(1, lineHeight.rounded(.up))
            inset = max(5, (44 - line) / 2)
            minimum = line + 2 * inset
            maximum = CGFloat(lines) * line + 2 * inset
        }

        func height(for content: CGFloat) -> CGFloat {
            min(maximum, max(minimum, content.rounded(.up)))
        }
    }
}
#endif
