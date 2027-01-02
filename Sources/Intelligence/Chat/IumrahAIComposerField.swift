#if IUMRAH_AI_PILOT
import SwiftUI
import UIKit

/// The parent owns the draft. This session holds only transient editor state.
@MainActor
final class IumrahAIComposerSession: ObservableObject {
    weak var view: UITextView?
    @Published var height: CGFloat = 44
    @Published var composing = false
    var hasMarkedText: Bool { composing || view?.markedTextRange != nil }
}

@MainActor
struct IumrahAIComposerField: UIViewRepresentable {
    @Binding var text: String
    let focused: Binding<Bool>
    let session: IumrahAIComposerSession
    let font: UIFont
    let metrics: IumrahAIComposerPolicy.Metrics
    let placeholder: String
    let sendTitle: String
    let command: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    // Keep a long unbroken paste inside the width proposed by the safe-area inset.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Editor, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        return CGSize(width: width, height: metrics.height(for: session.height))
    }

    func makeUIView(context: Context) -> Editor {
        let view = Editor()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.textColor = .label
        view.textAlignment = .natural
        view.textContainer.lineFragmentPadding = 0
        view.contentInsetAdjustmentBehavior = .never
        view.isScrollEnabled = false
        view.alwaysBounceVertical = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        // Keep the native input mode, dictation, selection and multiline Return.
        view.returnKeyType = .default
        view.autocapitalizationType = .sentences
        view.accessibilityIdentifier = "iumrah.ai.message"
        view.hint.isAccessibilityElement = false
        view.hint.isUserInteractionEnabled = false
        view.hint.textColor = .secondaryLabel
        view.addSubview(view.hint)
        session.view = view
        return view
    }

    func updateUIView(_ view: Editor, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        let rtl = context.environment.layoutDirection == .rightToLeft
        let direction: UISemanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
        if view.semanticContentAttribute != direction {
            view.semanticContentAttribute = direction
            view.hint.textAlignment = rtl ? .right : .left
            view.invalidateFit()
        }
        if view.hint.text != placeholder {
            view.hint.text = placeholder
            view.accessibilityLabel = placeholder
        }
        if view.metrics != metrics || view.font != font {
            view.metrics = metrics
            view.font = font
            view.hint.font = font
            view.textContainerInset = UIEdgeInsets(top: metrics.inset, left: 0, bottom: metrics.inset, right: 0)
            view.invalidateFit()
        }
        // Avoid replacing TextKit's selection and marked text on every streamed delta.
        if view.markedTextRange == nil, !session.composing, view.text != text {
            let range = view.selectedRange
            let length = text.utf16.count
            let start = view.text.isEmpty ? length : min(range.location, length)
            view.text = text
            view.selectedRange = NSRange(location: start, length: min(range.length, length - start))
            view.invalidateFit()
        }
        if view.isFirstResponder != focused.wrappedValue {
            DispatchQueue.main.async { [weak view, weak coordinator] in
                guard let view, let coordinator, view.window != nil,
                      coordinator.parent.session.view === view else { return }
                if coordinator.parent.focused.wrappedValue {
                    if !view.isFirstResponder { view.becomeFirstResponder() }
                } else if view.isFirstResponder {
                    view.resignFirstResponder()
                }
            }
        }
    }

    static func dismantleUIView(_ view: Editor, coordinator: Coordinator) {
        view.delegate = nil
        if coordinator.parent.session.view === view { coordinator.parent.session.view = nil }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: IumrahAIComposerField
        init(_ parent: IumrahAIComposerField) { self.parent = parent }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.focused.wrappedValue = true
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            parent.focused.wrappedValue = false
            if parent.session.composing { textViewDidChange(textView) }
        }

        func textViewDidChange(_ textView: UITextView) {
            guard parent.session.view === textView else { return }
            (textView as? Editor)?.invalidateFit()
            let marked = textView.markedTextRange != nil
            if parent.session.composing != marked { parent.session.composing = marked }
            if !marked, textView.text != parent.text { parent.text = textView.text }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            // Some keyboards confirm a candidate without changing its final characters.
            guard parent.session.composing, textView.markedTextRange == nil else { return }
            DispatchQueue.main.async { [weak self, weak textView] in
                guard let self, let textView, self.parent.session.composing else { return }
                self.textViewDidChange(textView)
            }
        }
    }

    final class Editor: UITextView {
        let hint = UILabel()
        var metrics: IumrahAIComposerPolicy.Metrics?
        private var measuredWidth: CGFloat = 0
        private var measuredHeight: CGFloat = 0

        override var keyCommands: [UIKeyCommand]? {
            let key = UIKeyCommand(input: "\r", modifierFlags: .command, action: #selector(submitDraft))
            key.discoverabilityTitle = (delegate as? Coordinator)?.parent.sendTitle
            key.wantsPriorityOverSystemBehavior = true
            return [key] + (super.keyCommands ?? [])
        }

        @objc private func submitDraft() {
            guard isFirstResponder, markedTextRange == nil else { return }
            (delegate as? Coordinator)?.parent.command()
        }

        func invalidateFit() {
            hint.isHidden = !text.isEmpty
            measuredWidth = 0
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let metrics, bounds.width > 1, measuredWidth != bounds.width else { return }
            measuredWidth = bounds.width
            hint.frame = CGRect(x: 0, y: metrics.inset, width: bounds.width,
                                height: metrics.minimum - 2 * metrics.inset)
            let fit = text.isEmpty ? metrics.minimum
                : sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height
            let scroll = fit > metrics.maximum
            if isScrollEnabled != scroll { isScrollEnabled = scroll }
            let height = metrics.height(for: fit)
            guard height != measuredHeight else { return }
            measuredHeight = height
            // Publish only a line/width change. Keep layout free of SwiftUI mutations.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.measuredHeight == height, let editor = self.delegate as? Coordinator,
                      editor.parent.session.view === self, editor.parent.session.height != height else { return }
                editor.parent.session.height = height
            }
        }
    }
}
#endif
