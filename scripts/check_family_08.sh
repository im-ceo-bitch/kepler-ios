#!/usr/bin/env bash
# Portable checks. Pass a local backend folder to exercise the compiled Worker.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bash scripts/test_family_together.sh "$@"
bash scripts/test_together_nearby.sh
swiftc -swift-version 6 -warnings-as-errors Sources/Core/{FamilyGrant,IumrahFamilyPolicy,TogetherModels}.swift \
    Sources/AppShell/Together{NearbyPolicy,PresentationPolicy}.swift Tests/TogetherPresentationSmoke.swift -o "$tmp/consent"
"$tmp/consent"
python3 Tests/TogetherReliabilitySmoke.py
python3 Tests/TogetherPublisherSmoke.py
bash scripts/test_family_locator.sh
python3 Tests/iumrah_navigation_shell_smoke.py
python3 scripts/ci_preflight.py
if [[ "$(uname -s)" == Darwin && "${FAMILY_XCODE:-0}" == 1 ]]; then
    xcodegen generate
    xcodebuild -project iumrah.xcodeproj -scheme iumrah -configuration Debug \
        -destination 'generic/platform=iOS Simulator' -derivedDataPath "$tmp/derived" \
        CODE_SIGNING_ALLOWED=NO build
fi
