#!/bin/bash
# A clean macOS pilot build. No signing, upload or production configuration.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Apple acceptance pending. Requires Xcode 26+, XcodeGen and iPhone Simulator." >&2
  exit 69
fi
for tool in xcodegen xcodebuild xcrun python3; do command -v "$tool" >/dev/null; done
dir=$(mktemp -d "${TMPDIR:-/tmp}/iumrah-08.XXXXXXXX")
echo "Evidence folder $dir"
xcodebuild -version | tee "$dir/xcode.log"
python3 -B scripts/check_client_boundary.py
# Runs the existing independent pilot test scheme with one fresh simulator.
# The fixture does not submit a pairing code, grant microphone access or use live AI.
IUMRAH_AI_RESOLVE_CLEAN=1 bash scripts/test_ai_apple.sh 2>&1 | tee "$dir/simulator.log"
grep -qx 'PASS testSupportRoundTrip' "$dir/simulator.log"
# Use the same resolved dependency graph for arm64 without signing.
xcodebuild build -project iumrahAIPilot.xcodeproj -scheme iumrah \
  -destination 'generic/platform=iOS' -configuration Release \
  -derivedDataPath "$dir/Device" -disableAutomaticPackageResolution -skipPackageUpdates \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  -resultBundlePath "$dir/Device.xcresult" | tee "$dir/device.log"
python3 - "$dir" <<'PY'
from pathlib import Path
import sys,json,plistlib,subprocess
root=Path(sys.argv[1])
app=root/'Device/Build/Products/Release-iphoneos/iumrah.app'
info=plistlib.loads((app/'Info.plist').read_bytes())
if info.get('CFBundleIdentifier')!='com.iumrah.app.aipilot' or info.get('CFBundleSupportedPlatforms')!=['iPhoneOS']:
    raise SystemExit('Wrong build identity or SDK')
if not all(info.get(k) for k in ['NSMicrophoneUsageDescription','NSSpeechRecognitionUsageDescription']):
    raise SystemExit('Missing voice permission copy')
if any(info.get(k) for k in ['GIDClientID','GIDServerClientID','UIBackgroundModes','CFBundleURLTypes']):
    raise SystemExit('Production settings in pilot build')
archs=subprocess.check_output(['xcrun','lipo','-archs',app/info['CFBundleExecutable']],text=True).split()
if 'arm64' not in archs: raise SystemExit('Missing device binary')
(root/'native-checks.json').write_text(json.dumps(dict(bundle=info['CFBundleIdentifier'],version=info['CFBundleVersion'],
    arm64=True, simulator='testSupportRoundTrip',signed=False,deviceTested=False),indent=2)+'\n')
print('PASS unsigned Release iPhoneOS build and unpaired simulator. Physical-device review pending.')
PY
