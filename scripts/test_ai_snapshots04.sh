#!/bin/bash
# macOS only. Render synthetic content in a new iPhone Simulator.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Xcode 26+, XcodeGen and an iOS 17+ Simulator are required. No screenshots taken." >&2
  exit 69
fi
for tool in xcodebuild xcrun xcodegen python3; do
  command -v "$tool" >/dev/null || { echo "Missing $tool" >&2; exit 69; }
done
output=$(mktemp -d "${TMPDIR:-/tmp}/iumrah-trip04.XXXXXXXX")
echo "Snapshot results: $output"
device=''
cleanup() {
  if [[ -n "$device" ]]; then
    xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
    xcrun simctl delete "$device" || echo "Remove the temporary Simulator $device manually" >&2
  fi
}
trap cleanup EXIT
helper=Tests/iumrah_ai_snapshots04.py
python3 -B "$helper" stage "$output/project"
(cd "$output/project"; xcodegen generate --spec spec.json)
xcrun simctl list devices available --json | python3 -B "$helper" simulator >"$output/selection"
read -r model runtime <"$output/selection"
device=$(xcrun simctl create "iumrah 04 screenshots $$" "$model" "$runtime")
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b
# The pilot's public Swift package dependencies must be available to Xcode.
xcodebuild test -project "$output/project/iumrahSnapshots04.xcodeproj" -scheme iumrah \
  -configuration Debug -destination "platform=iOS Simulator,id=$device" \
  -derivedDataPath "$output/DerivedData" -parallel-testing-enabled NO -skipPackageUpdates \
  -resultBundlePath "$output/Review.xcresult" -only-testing:AITripSnapshots04Tests
echo "XCTest attachments: $output/Review.xcresult"
data=$(xcrun simctl get_app_container "$device" com.iumrah.app.aipilot data)
python3 -B "$helper" collect "$data/Documents/AITripSnapshots04" "$output/PNGs"
echo "Native snapshot files: $output/PNGs"
