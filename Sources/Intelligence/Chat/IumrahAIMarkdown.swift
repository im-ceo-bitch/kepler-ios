#if IUMRAH_AI_PILOT
import Foundation
import SwiftUI

/// One renderer per reply. SwiftUI cancels an outdated task when a new delta arrives.
/// Previously typeset rows retain their identity, layout and text selection.
struct IumrahAIMarkdown: View {
    let text: String
    let complete: Bool
    let turnID: String
    let isAnswer: Bool

    private struct Input: Equatable {
        let text: String
        let complete: Bool
    }

    @State private var formatter = AIMarkdownFormatter()
    @State private var rows: [AIMarkdownRow] = []
    @State private var finishedText: String?

    private var renderedAnswer: Bool { isAnswer && !rows.isEmpty && finishedText == text }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                AIMarkdownLine(row: row).equatable()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier((renderedAnswer ? "iumrah.ai.answer." : "iumrah.ai.partial.") + turnID)
        .task(id: Input(text: text, complete: complete)) {
            guard let formatted = await formatter.render(text, complete: complete),
                  !Task.isCancelled else { return }
            rows = formatted
            finishedText = complete ? text : nil
            #if DEBUG && canImport(UIKit)
            if !formatted.isEmpty { IumrahAIFrameProbe.shared?.rendered(turn: turnID, length: text.utf8.count) }
            #endif
        }
    }
}

private struct AIMarkdownRow: Identifiable, Equatable, Sendable {
    let block: AIMarkdownDocument.Block
    let first: Bool
    let content: AttributedString
    var id: Int { block.id }

    init(_ block: AIMarkdownDocument.Block, first: Bool) {
        self.block = block
        self.first = first
        var result = AttributedString()
        for span in block.spans {
            // Construct literal runs explicitly. No URL detection, Markdown import,
            // remote images, HTML decoding or custom actions from model output.
            var run = AttributedString(span.text)
            var intent: InlinePresentationIntent = []
            if span.style.contains(.strong) { intent.insert(.stronglyEmphasized) }
            if span.style.contains(.emphasis) { intent.insert(.emphasized) }
            if span.style.contains(.strike) { intent.insert(.strikethrough) }
            if span.style.contains(.code) {
                intent.insert(.code)
                run.font = Font.system(.callout, design: .monospaced)
            }
            if !intent.isEmpty { run.inlinePresentationIntent = intent }
            result.append(run)
        }
        content = result
    }
}

private actor AIMarkdownFormatter {
    private var parser = AIMarkdownParser()
    private var rows: [AIMarkdownRow] = []

    func render(_ text: String, complete: Bool) -> [AIMarkdownRow]? {
        guard !Task.isCancelled else { return nil }
        let blocks = parser.render(text, complete: complete).blocks
        for (index, block) in blocks.enumerated() {
            guard !Task.isCancelled else { return nil }
            if index < rows.count {
                if rows[index].block == block { continue }
                rows.removeSubrange(index...)
            }
            rows.append(AIMarkdownRow(block, first: index == 0))
        }
        if rows.count > blocks.count { rows.removeSubrange(blocks.count...) }
        return rows
    }
}

private struct AIMarkdownLine: View, Equatable {
    let row: AIMarkdownRow

    var body: some View {
        element
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, spacing)
    }

    private var spacing: CGFloat {
        guard !row.first else { return 0 }
        switch row.block.kind {
        case .heading: return 16
        case .divider, .code: return 12
        case .item: return row.block.separated ? 12 : 6
        default: return row.block.separated ? 12 : 4
        }
    }

    private var prose: some View {
        Text(row.content)
            .multilineTextAlignment(.leading)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var element: some View {
        switch row.block.kind {
        case .paragraph:
            prose.font(.body)
        case .heading(let level):
            prose
                .font(level == 1 ? .title2.bold() : level == 2 ? .title3.bold() : .headline)
                .accessibilityAddTraits(.isHeader)
        case let .item(marker, depth):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: marker)
                    .font(.body.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                prose.font(.body)
            }
            .padding(.leading, CGFloat(depth) * 12)
            .accessibilityElement(children: .combine)
        case .quote:
            prose.font(.body)
                .padding(.leading, 14)
                .overlay(alignment: .leading) {
                    Capsule().fill(.tertiary).frame(width: 3).accessibilityHidden(true)
                }
        case .divider:
            Divider().padding(.bottom, 8).accessibilityHidden(true)
        case let .code(language):
            VStack(alignment: .leading, spacing: 8) {
                if let language {
                    Text(verbatim: language).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
                ScrollView(.horizontal) {
                    Text(row.content)
                        .font(.system(.callout, design: .monospaced))
                        .lineSpacing(2)
                        .fixedSize(horizontal: true, vertical: true)
                }
            }
            .padding(12)
            .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}
#endif
