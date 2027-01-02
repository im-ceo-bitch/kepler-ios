"""Compile real pairing and entry decisions. Never open a network connection."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

root = Path(__file__).resolve().parents[1]
chat = root / "Sources/Intelligence/Chat"
source = chat / "IumrahAIStartPolicy09.swift"
with TemporaryDirectory() as temp:
    main = Path(temp, "main.swift")
    main.write_text(r'''
import Foundation
let alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
for character in alphabet {
    let raw = String(repeating: character, count: 12)
    for input in [raw, raw.lowercased()] {
        let result = AIPairCode09(input)
        precondition(result.value == raw && result.count == 12 && !result.malformed)
    }
}
for separator in ["-", "\u{2011}", "\u{00A0}", " ", "\n", "\t"] {
    let value = ["Abcd", "efgH", "2369"].joined(separator: separator)
    precondition(AIPairCode09(value).value == "ABCDEFGH2369")
}
for count in 0..<12 {
    let held = AIPairCode09(String(repeating: "X", count: count))
    precondition(held.value == nil && held.count == count && !held.malformed)
}
for invalid in ["I", "i", "O", "o", "0", "1", "ß", "Ａ", "А", "٢", "_", "\u{202e}", "\u{200b}", "a", String(repeating: " ", count: 85)] {
    let malformed = AIPairCode09("ABCDEFGH2369" + invalid)
    precondition(malformed.malformed && malformed.value == nil && malformed.count <= 12)
}
precondition(AIPairCode09("ABCDEFGH23ß").value == nil)
print("PASS pairing: 32 symbols, case, separators, partial input, confusables and oversized paste")

var tested = 0
for flags in 0..<32 {
    let current = (flags & 1) > 0
    let online = (flags & 2) > 0
    let typing = (flags & 4) > 0
    let draft = (flags & 8) > 0
    let prior = (flags & 16) > 0 ? "previous" : nil
    for model in [nil, false, true] as [Bool?] {
        let state = AIStartPolicy09(current: current, online: online, model: model,
                                    typing: typing, hasDraft: draft, priorID: prior)
        precondition(state.available == current)
        precondition(state.showPlanning == (current && online))
        if !current || typing { precondition(state.shortcut == nil) }
        else if draft { precondition(state.shortcut == .draft) }
        else if prior != nil { precondition(state.shortcut == .prior("previous")) }
        else if !online || model != true { precondition(state.shortcut == nil) }
        else { precondition(state.shortcut == .prompt) }
        tested += 1
    }
}
precondition(tested == 96)
print("PASS 96 entry states: paired scope, keyboard, draft, prior chat, network and model availability")
''')
    binary = Path(temp, "checks")
    subprocess.run(["swiftc", "-swift-version", "5", "-D", "IUMRAH_AI_PILOT",
                    "-warnings-as-errors", source, main, "-o", binary], check=True)
    subprocess.run([binary], check=True)

entry = (chat / "IumrahAIPage.swift").read_text()
welcome = (chat / "IumrahAIWelcome09.swift").read_text()
conversation = (chat / "IumrahAITranscript.swift").read_text()
for code in ("SecureField(copy.code", "guard canPair, let value = candidate.value",
             "store.pair(value)", "copy.pairGuide09", "copy.startSafe09",
             'if value == .background { discardTransientState() }',
             '.onDisappear { discardTransientState(keepArchive: true); store.persist() }',
             'if !keepArchive { history = false }'):
    assert code in entry
assert "UIPasteboard" not in entry and "UserDefaults" not in entry
assert 'accessibilityReduceMotion' in welcome and 'isAccessibilitySize' in welcome
assert 'ViewThatFits(in: .horizontal)' in welcome and "lineLimit(" not in welcome
resume = conversation.split("private func resumeWelcome", 1)[1].split("private var greeting", 1)[0]
for code in ("guard welcome.shortcut == action", "store.selectDialog(previous)",
             "store.setDraft(copy.startPrompt09, in: chatID)"):
    assert code in resume
assert "store.send(" not in resume and "store.send(" not in welcome
print("PASS onboarding wiring: private code, offline guide, adaptive controls, explicit send")
