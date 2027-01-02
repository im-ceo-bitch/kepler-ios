#if IUMRAH_AI_PILOT
import Foundation

/// Use a stable prefix of the streamed response. Offsets point into the original
/// text, even after the spoken representation loses its Markdown formatting.
struct VoicePhrases06 {
    struct Phrase: Equatable {
        let spoken: String
        let end: Int
    }
    private(set) var cursor = 0
    private var waitingAt: Int?
    private var fence: (symbol: Character, width: Int)?

    mutating func next(_ source: String, complete: Bool) -> Phrase? {
        let count = source.utf8.count
        // A single delta can contain multiple complete sentences. Block retries
        // only after we actually ran out of speakable input, not after playback.
        guard count >= cursor, complete || waitingAt != count else { return nil }
        waitingAt = count
        while cursor < count {
            let start = source.utf8.index(source.utf8.startIndex, offsetBy: cursor)
            // A later delta may have combined a grapheme (e.g. CR then LF).
            // Preserve the UTF-8 cursor even if it is no longer a Character edge.
            let text: Substring
            if let index = String.Index(start, within: source) { text = source[index...] }
            else { text = Substring(String(decoding: source.utf8[start...], as: UTF8.self)) }
            let line = text.drop(while: { $0 == " " || $0 == "\t" })
            let marker = line.hasPrefix("```") || line.hasPrefix("~~~")
            if fence != nil || marker {
                // A long code line may extend beyond a 2 KB read window. Consume
                // just this line and require an equally wide, standalone closer.
                let body = text.prefix(while: { !$0.isNewline })
                if body.endIndex == text.endIndex && !complete { return nil }
                let trimmed = body.drop(while: { $0.isWhitespace })
                if let symbol = trimmed.first, marker {
                    let run = trimmed.prefix(while: { $0 == symbol })
                    if let open = fence {
                        if open.symbol == symbol && run.count >= open.width &&
                            trimmed[run.endIndex...].allSatisfy({ $0.isWhitespace }) { fence = nil }
                    } else { fence = (symbol, run.count) }
                }
                cursor += body.utf8.count
                if body.endIndex < text.endIndex { cursor += text[body.endIndex].utf8.count }
                continue
            }
            // Do not split a URL at the 320-character utterance limit and then
            // pronounce its tail. The preceding soft boundary puts it first.
            let head = line.prefix(8).lowercased()
            if head.hasPrefix("https://") || head.hasPrefix("http://") || head.hasPrefix("www.") {
                let token = line.prefix(while: { !$0.isWhitespace })
                if token.endIndex == text.endIndex && !complete { return nil }
                cursor += text[..<token.endIndex].utf8.count
                continue
            }
            let prefix = text.prefix(320)
            var boundary: String.Index?
            var soft: String.Index?
            var stop = false
            var colon = false
            var length = 0
            var hiddenThrough: String.Index?
            var noMoreLabels = false
            var availableEnd: String.Index?
            // Punctuation inside inline code or a withdrawn price is not a
            // sentence boundary. Wait for the corresponding delimiter.
            for i in prefix.indices {
                if let hiddenThrough, i < hiddenThrough { continue }
                let ch = text[i]
                // A Markdown destination can cross both the utterance limit
                // and network chunks. A cut inside it would cause the next
                // phrase to read the trailing path and query as normal text.
                if ch == "[" && !noMoreLabels {
                    let line = text[i...].prefix(while: { !$0.isNewline })
                    let label = line.prefix(while: { $0 != "]" })
                    if label.endIndex == line.endIndex {
                        if !complete && line.endIndex == text.endIndex { return nil }
                        noMoreLabels = true
                    } else {
                        let after = line.index(after: label.endIndex)
                        if after == text.endIndex && !complete { return nil }
                        if after < line.endIndex, line[after] == "(" {
                            var depth = 1, escaped = false
                            var next = line.index(after: after)
                            while next < line.endIndex && depth > 0 {
                                let symbol = line[next]
                                if escaped { escaped = false }
                                else if symbol == "\\" { escaped = true }
                                else if symbol == "(" { depth += 1 }
                                else if symbol == ")" { depth -= 1 }
                                next = line.index(after: next)
                            }
                            if depth > 0 {
                                if !complete && next == text.endIndex { return nil }
                                availableEnd = after
                                boundary = next
                                break
                            }
                            hiddenThrough = next
                            if next >= prefix.endIndex { boundary = next; break }
                            continue
                        }
                    }
                }
                if ch == "h" || ch == "H" || ch == "w" || ch == "W" {
                    let scheme = text[i...].prefix(8).lowercased()
                    let schemes = ["https://", "http://", "www."]
                    if schemes.contains(where: { scheme.hasPrefix($0) }) {
                        let token = text[i...].prefix(while: { !$0.isWhitespace })
                        if token.endIndex == text.endIndex && !complete { return nil }
                        hiddenThrough = token.endIndex
                        if token.endIndex >= prefix.endIndex { boundary = token.endIndex; break }
                        continue
                    }
                    if !complete && schemes.contains(where: { $0.hasPrefix(scheme) }) { return nil }
                }
                if ch == "`" || (ch == "~" && text[i...].hasPrefix("~~")) {
                    let run = text[i...].prefix(while: { $0 == ch })
                    let rest = text[run.endIndex...].prefix(while: { !$0.isNewline })
                    if let closing = rest.range(of: String(run)) {
                        hiddenThrough = closing.upperBound
                        if closing.upperBound >= prefix.endIndex {
                            boundary = closing.upperBound
                            break
                        }
                        continue
                    }
                    if rest.endIndex == text.endIndex && !complete { return nil }
                }
                if ch.isNewline {
                    boundary = text.index(after: i)
                    break
                }
                if ch.isWhitespace {
                    if (stop && length > 2) || (colon && length > 80) {
                        boundary = text.index(after: i)
                        break
                    }
                    soft = text.index(after: i)
                }
                if !"»’”\"*)]".contains(ch) {
                    stop = ".!?…؟。！".contains(ch)
                    colon = ",،:;؛".contains(ch)
                }
                length += 1
            }
            if boundary == nil {
                if prefix.endIndex < text.endIndex || prefix.count >= 320 {
                    boundary = soft ?? prefix.endIndex
                } else if complete { boundary = text.endIndex }
            }
            guard let end = boundary, end > text.startIndex else { return nil }
            let raw = String(text[..<(availableEnd ?? end)])
            cursor += text[..<end].utf8.count
            var parser = AIMarkdownParser()
            let visible = parser.render(raw, complete: true).blocks.flatMap { block -> [String] in
                switch block.kind {
                case .divider, .code: return []
                default: return block.spans.filter { !$0.style.contains(.code) && !$0.style.contains(.strike) }.map(\.text)
                }
            }.joined(separator: "")
            let speech = visible
                .replacingOccurrences(of: #"(?i)(?:https?://|www\.)[^\s]+"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"[\x60*_#|]"#, with: " ", options: .regularExpression)
                .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            if speech.contains(where: { !$0.isPunctuation && !$0.isWhitespace }) {
                waitingAt = nil
                return Phrase(spoken: speech, end: cursor)
            }
        }
        return nil
    }
}
#endif
