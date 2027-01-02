"""Exercise the production Swift parser. SwiftUI source is parsed, not linked on Linux."""
from pathlib import Path
import subprocess
import tempfile

tests = Path(__file__).resolve().parent
chat = tests.parent / "Sources" / "Intelligence" / "Chat"
parser = chat / "IumrahAIMarkdownDocument.swift"
view = chat / "IumrahAIMarkdown.swift"
smoke = tests / "IumrahAIMarkdownSmoke.swift"
flags = ["-D", "IUMRAH_AI_PILOT", "-swift-version", "5"]

for path in (parser, view, smoke):
    assert path.read_text().startswith("#if IUMRAH_AI_PILOT\n")
subprocess.run(["swiftc", "-frontend", "-parse", *flags, parser, view, smoke], check=True)
subprocess.run(["swiftc", "-typecheck", "-swift-version", "5", parser, view], check=True)
with tempfile.TemporaryDirectory() as tmp:
    program = Path(tmp) / "markdown"
    subprocess.run(["swiftc", *flags, "-O", "-warnings-as-errors", "-parse-as-library",
                    parser, smoke, "-o", program], check=True)
    subprocess.run([program], check=True, timeout=30)
