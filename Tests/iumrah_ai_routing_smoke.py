"""Use a temporary test bundle, preserving the pilot's bundle-identifier check."""
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
pilot = "com.iumrah.app.aipilot"
view = (root / "Sources/Views/RootView.swift").read_text()
assert "modes.visible == .pilgrim ? accountScope : nil" in view
assert "IumrahAIStorage(account: $0.owner, session: $0.token)" in view
assert "AccountScope(token: account.bearerToken, owner: account.iumrahID)" in view
assert "IumrahAIPilotRouting.shared.select(active.map" in view

with tempfile.TemporaryDirectory() as temporary:
    app = Path(temporary) / "Routing.app"
    info = app / "Contents" if sys.platform == "darwin" else app
    executable = (info / "MacOS" if sys.platform == "darwin" else info) / "Routing"
    executable.parent.mkdir(parents=True)
    (info / "Info.plist").write_bytes(plistlib.dumps(dict(
        CFBundleIdentifier=pilot, CFBundleExecutable=executable.name, CFBundlePackageType="APPL")))
    subprocess.run(["swiftc", "-D", "IUMRAH_AI_PILOT", "-parse-as-library",
                    "Sources/Core/AppConfig.swift", "Sources/Networking/APITransport.swift",
                    "Sources/Intelligence/Chat/IumrahAIJourney.swift","Sources/Intelligence/Chat/IumrahAIProtocol.swift",
                    "Sources/Intelligence/Catalog/IumrahAIHotel.swift",
                    "Tests/IumrahAIPilotRoutingSmoke.swift", "-o", str(executable)],
                   check=True, cwd=root)
    subprocess.run([str(executable)], check=True)
