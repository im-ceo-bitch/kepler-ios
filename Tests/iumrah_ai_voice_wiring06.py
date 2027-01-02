"""Build input and permissions checks. No Apple runtime on Linux."""
from pathlib import Path
import json, plistlib, re, subprocess
root = Path(__file__).resolve().parents[1]
res = root / "Resources"
pilot = json.loads((root / "project-ai-pilot.json").read_text())
app = pilot["targets"]["iumrah"]
paths = {item["path"] for item in app["sources"]}
ordinary = (root / "project.yml").read_text()
assert "IumrahVoiceCore" not in ordinary and "VoicePilot/" not in ordinary
assert pilot["packages"]["IumrahVoiceCore"]["path"] == "Packages/IumrahVoiceCore"
assert any(dep.get("package") == "IumrahVoiceCore" for dep in app["dependencies"])
assert app["settings"]["base"]["INFOPLIST_FILE"] == "Resources/AI-Pilot-Info.plist"
memo = plistlib.loads((res / "AI-Pilot-Info.plist").read_bytes())
base = plistlib.loads((res / "Info.plist").read_bytes())
permissions = {"NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription"}
assert all(memo[k] and k not in base for k in permissions)
assert "audio" not in memo.get("UIBackgroundModes", [])
strings = list((res / "VoicePilot").glob("*.lproj/InfoPlist.strings"))
assert len(strings) == 11
for file in strings:
    assert str(file.parent.relative_to(root)) in paths
    values = re.findall(r'^"([^"]+)"\s*=\s*"(.+)";$',file.read_text(),re.M)
    assert len(dict(values)) == len(values) and permissions <= set(dict(values))
    original = res / file.parent.name / file.name
    for key, text in re.findall(r'^"([^"]+)"\s*=\s*"(.+)";$',original.read_text(),re.M):
        assert key in dict(values) and (key.startswith("CFBundle") or text == dict(values)[key]), (file.name, key)
folder = root/"Sources/Intelligence/Voice"
source = sorted(folder.glob("*.swift"))
assert all(p.read_text().startswith("#if IUMRAH_AI_PILOT") for p in source)
subprocess.run(["swiftc","-frontend","-parse","-D","IUMRAH_AI_PILOT","-D","DEBUG",*source],check=True)
view = (folder/"VoiceScreen06.swift").read_text()
assert "voice.quickPause" in view and "voice.retest" in view and "voice.test.start" in view
assert "dialog.start" not in view.split(".onChange(of: store.revision)",1)[1].split("private func header",1)[0]
print("PASS 11 localized usage descriptions, production isolation, foreground-only pilot, Swift voice syntax and explicit controls")
