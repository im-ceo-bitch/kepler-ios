#!/usr/bin/env python3
"""Fast fail-closed iOS repository checks; a real Xcode build is still required.

No third-party dependencies. Run before XcodeGen on the macOS GitHub runner.
"""
from __future__ import annotations

from pathlib import Path
import json
import plistlib
import re
import shutil
import struct
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
errors: list[str] = []
warnings: list[str] = []

def check(condition: bool, message: str) -> None:
    if not condition:
        errors.append(message)


def content(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as exc:
        errors.append(f"Unreadable file {path.relative_to(ROOT)}: {exc}")
        return ""


def repo(path: str) -> Path:
    return ROOT / path

# IMPORTANT: preflight is deliberately read-only. The old 2026-11-05
# localization/compile repair helpers modified checkout sources during CI and
# could abort when a legitimate Swift view gained another matching method.
# Localization and API-compatibility fixes are now committed directly in Sources.
# Do not execute source-rewriting scripts as part of build validation.

swift_files = sorted(p for p in repo("Sources").rglob("*.swift") if repo("Sources/Intelligence") not in p.parents) + sorted(repo("WidgetExtension").rglob("*.swift"))
check(len(swift_files) >= 250, f"Unexpected number of Swift sources: {len(swift_files)}")
compiler = shutil.which("swiftc")
check(bool(compiler), "Swift compiler missing (run on macOS-26 Xcode runner)")
if compiler:
    story_test = subprocess.run([sys.executable, str(repo("Tests/iumrah_home_stories_smoke.py"))],
                                cwd=ROOT, text=True, capture_output=True, check=False)
    check(story_test.returncode == 0,
          "Home story regression failed:\n" + (story_test.stdout + story_test.stderr)[-4000:])
    if story_test.returncode == 0:
        print(story_test.stdout.strip())
    # Parse in one invocation; this tests syntax, not symbol/type resolution.
    result = subprocess.run([compiler, "-frontend", "-parse", *map(str, swift_files)],
                            text=True, capture_output=True, check=False)
    check(result.returncode == 0, "Swift parse failed:\n" + result.stderr[-8000:])
    # This is a real Swift type check for the standalone Arabic catalog. It
    # catches mistakes that parser-only checks cannot catch, without SwiftUI.
    arabic_catalog = repo("Sources/Core/ArabicLocalization.swift")
    if arabic_catalog.exists():
        checked = subprocess.run([compiler, "-typecheck", str(arabic_catalog)],
                                 text=True, capture_output=True, check=False)
        check(checked.returncode == 0,
              "ArabicLocalization type check failed:\n" + checked.stderr[-8000:])
# Local Swift packages are not part of Sources/. Parse each module separately.
# On the real macOS runner, type-check NativeComposerKit with the iPhoneOS SDK
# (Linux swift test only exercises the platform-independent motion maths).
package_root = repo("Packages")
if compiler and package_root.is_dir():
    for package in sorted(package_root.iterdir()):
        for module in sorted((package / "Sources").glob("*")):
            sources = sorted(module.rglob("*.swift"))
            if not sources:
                continue
            parsed = subprocess.run([compiler, "-frontend", "-parse", "-target",
                                     "arm64-apple-ios17.0", *map(str, sources)],
                                    cwd=ROOT, text=True, capture_output=True, check=False)
            check(parsed.returncode == 0, f"Package {module.name} parse failed:\n" + parsed.stderr[-8000:])
            if parsed.returncode == 0:
                print(f"Package {module.name}: {len(sources)} Swift sources parsed for iOS")
    composer_sources = sorted(repo("Packages/NativeComposerKit/Sources/NativeComposerKit").rglob("*.swift"))
    if composer_sources and sys.platform == "darwin":
        sdk = subprocess.run(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"],
                             cwd=ROOT, text=True, capture_output=True, check=False)
        check(sdk.returncode == 0 and bool(sdk.stdout.strip()), "iPhoneOS SDK unavailable: " + sdk.stderr)
        if sdk.returncode == 0 and sdk.stdout.strip():
            # This package has no generated resource accessor or external dependency.
            # Use the same language mode and minimum deployment target as Package.swift.
            checked = subprocess.run(["xcrun", "--sdk", "iphoneos", "swiftc", "-typecheck",
                                      "-sdk", sdk.stdout.strip(), "-target", "arm64-apple-ios17.0",
                                      "-swift-version", "5", "-module-name", "NativeComposerKit",
                                      "-parse-as-library", *map(str, composer_sources)],
                                     cwd=ROOT, text=True, capture_output=True, check=False)
            check(checked.returncode == 0, "NativeComposerKit iOS typecheck failed:\n" + checked.stderr[-16000:])
            if checked.returncode == 0:
                print("NativeComposerKit: iPhoneOS SDK semantic typecheck PASS")
    elif composer_sources:
        print("NativeComposerKit: iPhoneOS SDK semantic typecheck unavailable on this platform")
settings = content(repo("Sources/AppShell/AppSettingsStore.swift"))
enum = re.search(r"\benum\s+Language\s*:\s*String\s*,[^\{]*\{(.*?)\n\s*var id:", settings, re.S)
check(bool(enum), "AppSettingsStore.Language enum is missing")
expected = {
    "russian": "ru", "english": "en", "turkish": "tr", "indonesian": "id",
    "malay": "ms", "arabic": "ar", "uzbek": "uz", "uzbekCyrillic": "uz-cyrl",
}
if enum:
    cases = re.findall(r"\bcase\s+(\w+)\s*=\s*\"([^\"]+)\"", enum.group(1))
    found = dict(cases)
    check(len(found) == len(cases), "Duplicate Language enum case")
    for name, code in expected.items():
        check(found.get(name) == code, f"Missing/mismatched Language.{name} = {code}")
    check(len(set(found.values())) == len(found), "Duplicate Language raw values")
    check('case .malay: return "ms_MY"' in settings, "Missing Malay locale ms_MY")
    check('case .arabic: return "ar_SA"' in settings, "Missing Arabic locale ar_SA")
    check("var isRightToLeft: Bool { self == .arabic }" in settings, "Arabic RTL flag missing")
    check("settings.language.isRightToLeft ? .rightToLeft : .leftToRight" in content(repo("Sources/Views/RootView.swift")), "Root-level RTL direction not connected")
for type_name in ("TurkishLocalization", "IndonesianLocalization", "MalayLocalization", "ArabicLocalization"):
    file = repo(f"Sources/Core/{type_name}.swift")
    check(file.is_file(), f"Missing implementation {file.relative_to(ROOT)}")
    if file.is_file():
        check(bool(re.search(rf"\benum\s+{type_name}\s*\{{", content(file))),
              f"Missing enum {type_name}")
for name in ("Sources/AppShell/IumrahLanguageSelectionSheet.swift",
             "Sources/Umrah Flow/Components/UmrahLanguagesSheet.swift"):
    check(".malay" in content(repo(name)), f"Malay not connected to {name}")
    check(".arabic" in content(repo(name)), f"Arabic not connected to {name}")
# Detect newly added languages that would create nonexhaustive Swift switches.
# A guardrail only; compiler semantic exhaustiveness remains the authority.
check_count = 0
missing_switches = []
for file in swift_files:
    source = content(file)
    for match in re.finditer(r"\bswitch\s+[^\n\{]{1,150}\s*\{", source):
        i, depth = match.end(), 1
        while i < len(source) and depth:
            if source[i] == "{":
                depth += 1
            elif source[i] == "}":
                depth -= 1
            i += 1
        block = source[match.end():i-1]
        # The same family of branches must handle all app languages, unless
        # the switch intentionally has an explicit default or unknown case.
        if re.search(r"\bcase\b[^\n]*\.indonesian\b", block) and re.search(r"\bcase\b[^\n]*\.english\b", block):
            check_count += 1
            if not re.search(r"\bcase\b[^\n]*\.malay\b", block) and not re.search(r"\b(?:default|@unknown default)\s*:", block):
                missing_switches.append(f"{file.relative_to(ROOT)}:{source.count(chr(10), 0, match.start())+1}: Malay")
            if not re.search(r"\bcase\b[^\n]*\.arabic\b", block) and not re.search(r"\b(?:default|@unknown default)\s*:", block):
                missing_switches.append(f"{file.relative_to(ROOT)}:{source.count(chr(10), 0, match.start())+1}: Arabic")
check(not missing_switches, "Language switches missing new language:\n" + "\n".join(missing_switches[:40]))
for p in (repo("Resources/Info.plist"), repo("WidgetExtension/Info.plist"),
          repo("Resources/iUmra.entitlements"), repo("WidgetExtension/iUmraWidgets.entitlements")):
    try:
        with p.open("rb") as stream:
            info = plistlib.load(stream)
        check(isinstance(info, dict), f"Not a plist dictionary: {p}")
        if p.name == "Info.plist":
            check(info.get("CFBundleIdentifier") == "$(PRODUCT_BUNDLE_IDENTIFIER)",
                  f"Bundle identity changed in {p.relative_to(ROOT)}")
    except (OSError, TypeError, ValueError) as exc:
        errors.append(f"Invalid plist {p.relative_to(ROOT)}: {exc}")
project = content(repo("project.yml"))
for bundle_id in ("com.iumrah.app", "com.iumrah.app.widgets"):
    check(f"PRODUCT_BUNDLE_IDENTIFIER: {bundle_id}" in project, f"Missing bundle ID {bundle_id}")
for locale in ("en", "ru", "uz", "uz-Cyrl", "tr", "id", "ms", "ar"):
    check(repo(f"Resources/{locale}.lproj").is_dir(), f"Missing localization Resources/{locale}.lproj")
png_header = b"\x89PNG\r\n\x1a\n"
asset_count = 0
for folder in (repo("Resources/Assets.xcassets"), repo("WidgetExtension/Assets.xcassets")):
    check(folder.is_dir(), f"Asset catalogue missing: {folder.relative_to(ROOT)}")
    if not folder.is_dir():
        continue
    for contents in folder.rglob("Contents.json"):
        asset_count += 1
        try:
            meta = json.loads(content(contents))
            check(isinstance(meta, dict), f"Unexpected asset JSON: {contents.relative_to(ROOT)}")
        except ValueError as exc:
            errors.append(f"Invalid asset JSON {contents.relative_to(ROOT)}: {exc}")
            continue
        if not isinstance(meta, dict):
            continue
        declared = set()
        for key in ("images", "data", "colors"):
            for entry in meta.get(key, []):
                if not isinstance(entry, dict):
                    continue
                filename = entry.get("filename")
                if not filename:
                    continue
                declared.add(filename)
                p = contents.parent / filename
                check(p.is_file(), f"Missing asset {p.relative_to(ROOT)}")
                if p.is_file() and p.suffix.lower() == ".png":
                    check(p.open("rb").read(8) == png_header, f"PNG has invalid header: {p.relative_to(ROOT)}")
                if p.is_file() and p.suffix.lower() in (".jpg", ".jpeg"):
                    check(p.open("rb").read(3) == b"\xff\xd8\xff", f"JPEG has invalid header: {p.relative_to(ROOT)}")
        if contents.parent.name.endswith(".imageset"):
            for entry in contents.parent.iterdir():
                if entry.is_file() and entry.name not in declared and entry.name != "Contents.json":
                    warnings.append(f"Unassigned asset: {entry.relative_to(ROOT)}")
for path in (repo("Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"),):
    check(path.is_file(), "Missing primary 1024x1024 icon")
    if path.is_file():
        data = path.open("rb").read(24)
        check(data[:8] == png_header and len(data) == 24 and struct.unpack(">II", data[16:24]) == (1024, 1024),
              "Primary AppIcon must be an actual 1024x1024 PNG")
# The original Malay guard only checked whether Malay existed somewhere in a
# switch; it missed (.checkingProvider, .malay) in a tuple switch. Run the
# stricter per-case language matrix audit before accepting the patch.
result = subprocess.run([sys.executable, str(repo("scripts/ci_language_audit.py"))],
                        cwd=ROOT, capture_output=True, text=True, check=False)
check(result.returncode == 0,
      "Language matrix audit failed:\n" + (result.stdout + result.stderr)[-8000:])
# Executable rate-contract regression: list price must be derived from the exact room snapshot.
if compiler:
    for script in ("test_nuitee_rate_snapshot.sh", "test_nuitee_catalog_hydration_08.sh", "test_nuitee_daily_cache.sh", "test_nuitee_page_compatibility.sh", "test_hotel_stability_v8.sh"):
        result = subprocess.run(["bash", str(repo("scripts/" + script))], cwd=ROOT,
                                capture_output=True, text=True, check=False)
        check(result.returncode == 0, f"Hotel regression {script} failed:\n" + (result.stdout + result.stderr)[-8000:])
        if result.returncode == 0:
            print(result.stdout.strip())
    for script in ("test_api_transport.sh", "test_client_boundary.sh", "test_all_configurator_pricing.sh"):
        result = subprocess.run(["bash", str(repo("scripts/" + script))], cwd=ROOT,
                                capture_output=True, text=True, check=False)
        check(result.returncode == 0, f"Stabilization regression {script} failed:\n" + (result.stdout + result.stderr)[-8000:])
        if result.returncode == 0:
            print(result.stdout.strip())
for warning in warnings:
    print("WARNING:", warning)
if errors:
    print("PREFLIGHT FAILED:")
    for error in errors:
        print(" -", error)
    sys.exit(1)
print(f"PREFLIGHT PASS: {len(swift_files)} Swift files parsed, {check_count} language switches checked, "
      f"{asset_count} assets and plists validated. Real Xcode compile still required.")
