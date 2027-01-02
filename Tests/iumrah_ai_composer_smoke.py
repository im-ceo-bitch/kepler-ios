"""Offline policy executable + structural checks. Real text input requires iOS."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
folder = root / "Sources/Intelligence/Chat"
suite = sorted(folder.glob("IumrahAIComposer*.swift"))
assert suite
for path in suite:
    code = path.read_text()
    assert code.startswith("#if IUMRAH_AI_PILOT\n") and code.rstrip().endswith("#endif")

surface = (folder / "IumrahAIComposer.swift").read_text()
field = (folder / "IumrahAIComposerField.swift").read_text()
for identifier in ("message", "stop", "send", "catalogue", "search.Makkah", "search.Madinah"):
    assert f'"iumrah.ai.{identifier}"' in surface + field
assert surface.count("width: 44, height: 44") == 2
assert "@ScaledMetric(relativeTo: .body)" in surface and "fontSize: CGFloat = 18" in surface
assert "reduceMotion ? nil" in surface
assert 'Button(copy.makkah) { find("Makkah") }' in surface
assert 'Button(copy.madinah) { find("Madinah") }' in surface
assert "editor.view?.text == text" in surface and "editor.hasMarkedText" in surface
assert "focused: Binding<Bool>" in surface and "let canSearch: Bool" in surface
assert "class Editor: UITextView" in field and "view.returnKeyType = .default" in field
assert "guard isFirstResponder, markedTextRange == nil" in field
assert "if view.markedTextRange == nil, !session.composing" in field
assert "if !marked, textView.text != parent.text" in field
assert 'UIKeyCommand(input: "\\r", modifierFlags: .command' in field
assert ".forceRightToLeft" in field and "view.textAlignment = .natural" in field
for forbidden in ("URLSession", "AVAudio", "SFSpeech", "UIPasteboard", "UserDefaults", "print(", "Logger("):
    assert forbidden not in surface + field

for flags in ([], ["-D", "IUMRAH_AI_PILOT"]):
    subprocess.run(["swiftc", "-frontend", "-parse", *flags, *suite], check=True)
with tempfile.TemporaryDirectory() as tmp:
    binary = Path(tmp) / "composer"
    subprocess.run(["swiftc", "-D", "IUMRAH_AI_PILOT", "-parse-as-library",
                    folder / "IumrahAIComposerPolicy.swift", root / "Tests/IumrahAIComposerPolicySmoke.swift",
                    "-o", binary], check=True)
    subprocess.run([binary], check=True)
print("PASS composer source checks • no UIKit runtime or device keyboard tested")
