#if IUMRAH_AI_PILOT
import Foundation

/// The owner console displays three groups of four. Ignore separators but
/// never fold a non-ASCII scalar to a different code or truncate a long paste.
struct AIPairCode09 {
    let count: Int
    let value: String?
    let malformed: Bool

    init(_ input: String) {
        var bytes = [UInt8]()
        var invalid = input.utf8.count > 96
        for scalar in input.unicodeScalars.prefix(97) {
            if scalar.properties.isWhitespace || scalar == "-" || scalar == "\u{2011}" { continue }
            guard scalar.isASCII else { invalid = true; continue }
            let raw = UInt8(scalar.value)
            let byte = (97...122).contains(raw) ? raw - 32 : raw
            guard (65...72).contains(byte) || (74...78).contains(byte) ||
                    (80...90).contains(byte) || (50...57).contains(byte) else {
                invalid = true
                continue
            }
            bytes.append(byte)
        }
        count = min(bytes.count, 12)
        malformed = invalid || bytes.count > 12
        value = !malformed && bytes.count == 12 ? String(decoding: bytes, as: UTF8.self) : nil
    }
}

/// No model output or private chat content is required to decide the entry
/// surface. All actions are rechecked on the live session at the point of use.
struct AIStartPolicy09: Equatable {
    enum Shortcut: Equatable {
        case draft, prior(String), prompt
    }
    let available: Bool
    let showPlanning: Bool
    let shortcut: Shortcut?

    init(current: Bool, online: Bool, model: Bool?, typing: Bool, hasDraft: Bool, priorID: String?) {
        available = current
        showPlanning = current && online
        guard current && !typing else { shortcut = nil; return }
        if hasDraft { shortcut = .draft }
        else if let priorID { shortcut = .prior(priorID) }
        else if online && model == true { shortcut = .prompt }
        else { shortcut = nil }
    }
}
#endif
