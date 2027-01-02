#if IUMRAH_AI_PILOT
import Foundation

/// A deliberately small, inert dialect. There is no URL, attachment, HTML or action node.
struct AIMarkdownDocument: Sendable, Equatable {
    struct Style: OptionSet, Sendable {
        let rawValue: UInt8
        static let strong = Self(rawValue: 1)
        static let emphasis = Self(rawValue: 2)
        static let code = Self(rawValue: 4)
        static let strike = Self(rawValue: 8)
    }

    struct Span: Sendable, Equatable {
        var text: String
        var style: Style = []
    }

    enum Kind: Sendable, Equatable {
        case paragraph
        case heading(level: Int)
        case item(marker: String, depth: Int)
        case quote
        case code(language: String?)
        case divider
    }

    struct Block: Identifiable, Sendable, Equatable {
        let id: Int             // UTF-8 offset of the opening line, including for open fences
        let kind: Kind
        let separated: Bool
        let spans: [Span]

        var plain: String {
            let content = spans.map(\.text).joined()
            switch kind {
            case let .item(marker, depth):
                return String(repeating: "  ", count: depth) + marker + " " + content
            case .quote: return "› " + content
            case .divider: return "———"
            default: return content
            }
        }
    }

    let blocks: [Block]

    static func plainText(_ text: String) -> String {
        var parser = AIMarkdownParser()
        var result = ""
        for block in parser.render(text, complete: true).blocks {
            if !result.isEmpty { result += block.separated ? "\n\n" : "\n" }
            result += block.plain
        }
        return result
    }
}

/// Only lines with a line terminator are committed. A provisional last line is
/// evaluated on a copy, including an unfinished fence. Arbitrary chunk boundaries,
/// a retry replacing the message and a final event without a delta are supported.
struct AIMarkdownParser: Sendable {
    private typealias Doc = AIMarkdownDocument
    private var prefix: [UInt8] = []
    private var body = Body()

    mutating func render(_ text: String, complete: Bool) -> AIMarkdownDocument {
        let bytes = Array(text.utf8)
        if !bytes.starts(with: prefix) {
            prefix.removeAll(keepingCapacity: true)
            body = Body()
        }
        var start = prefix.count
        var cursor = start
        while cursor < bytes.count {
            let byte = bytes[cursor]
            guard byte == 10 || byte == 13 else { cursor += 1; continue }
            if byte == 13, cursor + 1 == bytes.count { break } // CRLF may straddle two deltas
            let line = String(decoding: bytes[start..<cursor], as: UTF8.self)
            body.consume(line, id: start, complete: true)
            cursor += 1
            if byte == 13 && bytes[cursor] == 10 { cursor += 1 }
            start = cursor
        }
        prefix.append(contentsOf: bytes[prefix.count..<start])
        var snapshot = body
        let end = bytes.last == 13 ? bytes.count - 1 : bytes.count
        if start < end {
            let tail = String(decoding: bytes[start..<end], as: UTF8.self)
            snapshot.consume(tail, id: start, complete: complete || end < bytes.count)
        }
        snapshot.flushCode()
        if let remainder = snapshot.remainder {
            snapshot.blocks.append(remainder.block)
        }
        return Doc(blocks: snapshot.blocks)
    }

    private struct Fence: Sendable {
        let id: Int
        let marker: Character
        let width: Int
        let language: String?
        var content = ""
        var hasLine = false

        init?(_ line: Substring, id: Int) {
            guard let first = line.first, first == "`" || first == "~" else { return nil }
            let run = line.prefix { $0 == first }
            guard run.count >= 3 else { return nil }
            let info = line[run.endIndex...].drop(while: \.isWhitespace)
            if first == "`", info.contains("`") { return nil }
            let tag = info.prefix { !$0.isWhitespace }
            language = !tag.isEmpty && tag.count <= 24 && tag.allSatisfy {
                $0.isASCII && ($0.isLetter || $0.isNumber || ".+#_-".contains($0))
            } ? String(tag) : nil
            self.id = id
            marker = first
            width = run.count
        }

        mutating func consume(_ line: String, complete: Bool) -> Bool {
            let trimmed = line.drop(while: \.isWhitespace)
            let run = trimmed.prefix { $0 == marker }
            if !run.isEmpty, trimmed[run.endIndex...].allSatisfy(\.isWhitespace) {
                if run.count >= width { return true }
                if !complete { return false }
            }
            if hasLine { content += "\n" }
            content += line
            hasLine = true
            return false
        }
    }

    /// Keep pathological responses with thousands of tiny lines from generating
    /// thousands of SwiftUI rows. Preserve all remaining text in one selectable run.
    private struct Remainder: Sendable {
        let id: Int
        let separated: Bool
        var text: String
        var block: Doc.Block {
            .init(id: id, kind: .paragraph, separated: separated, spans: [.init(text: text)])
        }
    }

    private struct Body: Sendable {
        var blocks: [Doc.Block] = []
        var fence: Fence?
        var separated = false
        var remainder: Remainder?

        mutating func emit(_ kind: Doc.Kind, _ spans: [Doc.Span], id: Int) {
            guard !spans.isEmpty || kind == .divider else { return }
            let block = Doc.Block(id: id, kind: kind, separated: separated, spans: spans)
            if blocks.count < 384 {
                blocks.append(block)
            } else if remainder == nil {
                remainder = .init(id: id, separated: separated, text: block.plain)
            } else {
                remainder?.text += (separated ? "\n\n" : "\n") + block.plain
            }
            separated = false
        }

        mutating func flushCode() {
            guard let current = fence else { return }
            fence = nil
            if !current.content.isEmpty {
                emit(.code(language: current.language), [.init(text: current.content)], id: current.id)
            }
        }

        mutating func consume(_ line: String, id: Int, complete: Bool) {
            if let closed = fence?.consume(line, complete: complete) {
                if closed { flushCode() }
                return
            }
            let value = line.drop(while: \.isWhitespace)
            guard let first = value.first else { separated = true; return }
            if let opening = Fence(value, id: id) { fence = opening; return }

            var kind = Doc.Kind.paragraph
            var content = value
            if first == "#" {
                let title = value.prefix { $0 == "#" }
                if title.count <= 6 {
                    let rest = value[title.endIndex...]
                    if rest.isEmpty && !complete { return }
                    if rest.first?.isWhitespace == true {
                        kind = .heading(level: title.count)
                        content = rest.drop(while: \.isWhitespace)
                    }
                }
            } else if first == ">" {
                kind = .quote
                content = value.dropFirst().drop(while: \.isWhitespace)
            } else {
                if "-*_".contains(first), isDivider(value, marker: first) {
                    // "***" may still become bold italic prose in the next delta.
                    if complete { emit(.divider, [], id: id) }
                    return
                }
                let digits = value.prefix(10).prefix {
                    $0.unicodeScalars.first?.properties.numericType == .decimal
                }
                let symbol = value[digits.endIndex...].first
                let bullet = "-*+".contains(first)
                let number = (1...9).contains(digits.count) && (symbol == "." || symbol == ")")
                if bullet || number {
                    let rest = value[digits.endIndex...].dropFirst()
                    if rest.isEmpty && !complete { return }
                    if rest.first?.isWhitespace == true {
                        let indentation = line[..<value.startIndex].prefix(8).reduce(0) { $0 + ($1 == "\t" ? 2 : 1) }
                        let marker = bullet ? "•" : String(value[..<rest.startIndex])
                        kind = .item(marker: marker, depth: min(3, indentation / 2))
                        content = rest.drop(while: \.isWhitespace)
                    }
                }
            }
            let spans = AIMarkdownInline.parse(content, complete: complete)
            emit(kind, spans, id: id)
        }

        private func isDivider(_ text: Substring, marker: Character) -> Bool {
            var count = 0
            for character in text where !character.isWhitespace {
                guard character == marker else { return false }
                count += 1
            }
            return count >= 3
        }
    }
}

/// Single-pass scanner. Delimiters remain provisional until a match, so stopped
/// messages can recover their literal punctuation. Escaped punctuation and code
/// bypass all other parsing. Link/image destinations are discarded, never opened.
private enum AIMarkdownInline {
    typealias Span = AIMarkdownDocument.Span
    typealias Style = AIMarkdownDocument.Style
    private static let syntax = Array("*_`~\\[".utf8)

    private struct Delimiter {
        let character: Character
        let width: Int
        let index: Int
        let style: Style
    }

    static func parse(_ source: Substring, complete: Bool) -> [Span] {
        guard !source.isEmpty else { return [] }
        guard source.utf8.contains(where: syntax.contains) else {
            return [Span(text: String(source))]
        }
        let chars = Array(source)
        var spans: [Span] = []
        var stack: [Delimiter] = []
        var bracket: Int?
        var index = 0
        var start = 0
        func flush(until end: Int) {
            if start < end { spans.append(Span(text: String(chars[start..<end]))) }
        }
        func apply(_ opener: Delimiter) {
            spans[opener.index].text = ""
            for i in (opener.index + 1)..<spans.count { spans[i].style.formUnion(opener.style) }
        }

        while index < chars.count {
            // Leave room for pending text, two delimiters and one literal tail.
            if spans.count >= 252 { break }
            let c = chars[index]
            let next = index + 1 < chars.count ? chars[index + 1] : nil
            if c == "\\" {
                if let next, next.isASCII, next.isPunctuation || next.isSymbol {
                    flush(until: index)
                    start = index + 1
                    index += 2
                    continue
                } else if next == nil && !complete {
                    flush(until: index)
                    start = chars.count
                    break
                }
            }
            if c == "[" || (c == "!" && next == "[") {
                flush(until: index)
                bracket = spans.count
                spans.append(Span(text: c == "!" ? "![" : "["))
                index += c == "!" ? 2 : 1
                start = index
                continue
            }
            if c == "]", let opening = bracket {
                bracket = nil
                if next == "(" || (next == nil && !complete) {
                    flush(until: index)
                    let close = index
                    index += next == "(" ? 2 : 1
                    var depth = 1
                    while index < chars.count && depth > 0 {
                        if chars[index] == "\\" && index + 1 < chars.count { index += 1 }
                        else if chars[index] == "(" { depth += 1 }
                        else if chars[index] == ")" { depth -= 1 }
                        index += 1
                    }
                    if complete && depth != 0 {
                        // Stopped or malformed link. Keep the original, inert characters.
                        start = close
                    } else {
                        spans[opening].text = ""
                        start = index
                    }
                    continue
                }
            }
            guard c == "*" || c == "_" || c == "~" || c == "`" else { index += 1; continue }
            let run = index
            while index < chars.count && chars[index] == c { index += 1 }
            let width = index - run
            if c == "`" {
                flush(until: run)
                let body = index
                var closed = false
                while index < chars.count {
                    guard chars[index] == c else { index += 1; continue }
                    let match = index
                    while index < chars.count && chars[index] == c { index += 1 }
                    if index - match == width {
                        spans.append(Span(text: String(chars[body..<match]), style: .code))
                        closed = true
                        break
                    }
                }
                if !closed {
                    let content = String(chars[(complete ? run : body)...])
                    spans.append(Span(text: content, style: complete ? [] : .code))
                }
                start = index
                continue
            }

            let previous = run > 0 ? chars[run - 1] : nil
            let following = index < chars.count ? chars[index] : nil
            // Keep booking references, amounts and compact arithmetic verbatim:
            // HY_335_12, 1_500_000 and 2*3*4 are all meaningful travel data.
            if previous?.isNumber == true && following?.isNumber == true { continue }
            let canClose = previous?.isWhitespace == false &&
                !(c == "_" && (following?.isLetter == true || following?.isNumber == true))
            let canOpen = following?.isWhitespace == false &&
                !(c == "_" && (previous?.isLetter == true || previous?.isNumber == true))
            if index == chars.count && !complete &&
               (!canClose || stack.last?.character != c || (c == "~" && width == 1)) {
                flush(until: run)
                start = index
                continue
            }
            guard width <= 3, c != "~" || width == 2 else { continue }
            flush(until: run)
            var remaining = width
            while canClose, let last = stack.last, last.character == c, last.width <= remaining {
                apply(last)
                stack.removeLast()
                remaining -= last.width
            }
            // A one-character closing delta may be the start of a double delimiter.
            if !complete && index == chars.count && stack.last?.character == c { remaining = 0 }
            while canOpen && remaining > 0 && stack.count < 6 {
                let length = min(2, remaining)
                let style: Style = c == "~" ? .strike : length == 2 ? .strong : .emphasis
                stack.append(.init(character: c, width: length, index: spans.count, style: style))
                spans.append(Span(text: String(repeating: c, count: length)))
                remaining -= length
            }
            start = index - remaining
        }
        flush(until: chars.count)
        if !complete {
            if let bracket { spans[bracket].text = "" }
            for opener in stack { apply(opener) }
        }
        var result: [Span] = []
        for span in spans where !span.text.isEmpty {
            if result.last?.style == span.style {
                result[result.count - 1].text += span.text
            } else {
                result.append(span)
            }
        }
        return result
    }
}
#endif
