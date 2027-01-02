#!/bin/bash
# Native pilot acceptance. No release signing, device reset, provider credentials or deployment.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
usage() {
  printf '%s\n' "Usage: bash scripts/test_ai_apple.sh [--catalog UDID | --conversation UDID [--record] | --live UDID]" >&2
  exit 2
}
mode=disposable
requested=''
record=no
capture=''
case "$#" in
  0) ;;
  2|3) [[ "$2" =~ ^[[:xdigit:]]{8}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{12}$ ]] || usage
     case "$1" in
       --catalog) mode=paired-catalog ;;
       --conversation) mode=paired-conversation ;;
       --live) mode=paired-live ;;
       *) usage ;;
     esac
     if [[ "$#" == 3 ]]; then
       [[ "$mode" == paired-conversation && "$3" == --record ]] || usage
       record=yes
     fi
     requested="$2" ;;
  *) usage ;;
esac
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Requires macOS, Xcode 26+, iPhone Simulator and XcodeGen. No Apple tests were run." >&2
  exit 69
fi
for tool in xcodebuild xcrun xcodegen python3; do
  command -v "$tool" >/dev/null || { echo "Missing $tool" >&2; exit 69; }
done
xcodebuild -version
xcodegen --version
[[ -s project-ai-pilot.json && -s Resources/AI-Pilot-Info.plist && -s PilotUITests/IumrahAIPilotUITests.swift ]] || usage
python3 - <<'PY'
import json
from pathlib import Path
spec=json.loads(Path('project-ai-pilot.json').read_text())
assert spec['name']=='iumrahAIPilot'
app=spec['targets']['iumrah']
assert app['settings']['base']['PRODUCT_BUNDLE_IDENTIFIER']=='com.iumrah.app.aipilot'
assert app['scheme']['testTargets']==['IumrahAIPilotUITests']
assert spec['targets']['IumrahAIPilotUITests']['type']=='bundle.ui-testing'
PY
results=$(mktemp -d "${TMPDIR:-/tmp}/iumrah-ai-apple.XXXXXXXX")
echo "Test output: $results"
xcrun simctl list devices available --json > "$results/devices.json"
python3 - "$results/devices.json" "$requested" > "$results/selection" <<'PY'
from pathlib import Path
import json, re, sys
items=[]
for runtime,entries in json.loads(Path(sys.argv[1]).read_text())['devices'].items():
    m=re.fullmatch(r'com.apple.CoreSimulator.SimRuntime.iOS-(\d+)-(\d+)(?:-(\d+))?',runtime)
    if not m or int(m[1])<17: continue
    for device in entries:
        kind=device.get('deviceTypeIdentifier','')
        if not kind.startswith('com.apple.CoreSimulator.SimDeviceType.iPhone-') or not device.get('isAvailable',True): continue
        if sys.argv[2] and (sys.argv[2].lower()!=device['udid'].lower() or device['state']!='Booted'): continue
        items.append((tuple(map(int,m.groups('0'))),runtime,kind,device['udid']))
if not items: raise SystemExit("No matching available iPhone Simulator on iOS 17+. Paired tests require the exact booted pilot UDID.")
_,runtime,kind,udid=max(items)
print(kind,runtime,udid)
PY
read -r kind runtime selected < "$results/selection"
created=''
cleanup() {
  if [[ -n "$created" ]]; then
    xcrun simctl shutdown "$created" >/dev/null 2>&1 || true
    xcrun simctl delete "$created" || echo "Remove the temporary Simulator $created manually" >&2
  fi
}
trap cleanup EXIT
if [[ "$mode" == disposable ]]; then
  created=$(xcrun simctl create "iumrah AI test $$" "$kind" "$runtime")
  selected="$created"
  xcrun simctl boot "$selected"
  xcrun simctl bootstatus "$selected" -b
  method=testSupportRoundTrip
else
  xcrun simctl get_app_container "$selected" com.iumrah.app.aipilot app >/dev/null
  echo "Paired run: requires local history enabled. Synthetic content will remain on the selected Simulator."
  case "$mode" in
    paired-catalog) method=testCatalogHotelAndRestart ;;
    paired-conversation) method=testConversationAndRestart ;;
    paired-live) method=testLiveAnswerHotelAndRestart ;;
    *) usage ;;
  esac
fi
if [[ "$record" == yes ]]; then
  capture=$(python3 -c 'import uuid;print(uuid.uuid4())')
  echo "Recording enabled for this dedicated, synthetic Simulator. Do not interact with it during the test."
fi
echo "Pilot test: $method on $kind ($runtime)"
xcodegen generate --spec project-ai-pilot.json
python3 -B Tests/iumrah_ai_product_layout.py --pbxproj
# Only the explicit clean CI mode can fetch missing package resolutions.
if [[ "$mode" == disposable && "${IUMRAH_AI_RESOLVE_CLEAN:-0}" == 1 ]]; then
  xcodebuild -resolvePackageDependencies -project iumrahAIPilot.xcodeproj -scheme iumrah \
    -derivedDataPath "$results/DerivedData"
fi
destination="platform=iOS Simulator,id=$selected"
xcodebuild build-for-testing -project iumrahAIPilot.xcodeproj -scheme iumrah -configuration Debug \
  -destination "$destination" -derivedDataPath "$results/DerivedData" \
  -disableAutomaticPackageResolution -skipPackageUpdates -parallel-testing-enabled NO
# Set only the temporary run's opt-in marker. Nothing is written into app storage.
runfile=$(python3 - "$results/DerivedData/Build/Products" "$mode" "$capture" <<'PY'
import plistlib, sys
from pathlib import Path
folder=Path(sys.argv[1])
files=list(folder.glob('*.xctestrun'))
if len(files)!=1: raise SystemExit('Expected one pilot .xctestrun file.')
data=plistlib.loads(files[0].read_bytes())
targets=[target for config in data.get('TestConfigurations',[]) for target in config['TestTargets']
         if target.get('BlueprintName')=='IumrahAIPilotUITests']
if not targets and 'IumrahAIPilotUITests' in data:
    targets=[data['IumrahAIPilotUITests']]
if len(targets)!=1: raise SystemExit('Missing or ambiguous pilot UI test target.')
env=targets[0].setdefault('EnvironmentVariables',{})
env['IUMRAH_AI_TEST_SCOPE']=sys.argv[2]
env.pop('IUMRAH_AI_VIDEO',None)
if sys.argv[3]:
    assert sys.argv[2]=='paired-conversation'
    env['IUMRAH_AI_VIDEO']=sys.argv[3]
out=folder/'iumrah-selected.xctestrun'
out.write_bytes(plistlib.dumps(data))
print(out)
PY
)
test_command=(xcodebuild test-without-building -xctestrun "$runfile" -destination "$destination"
  -parallel-testing-enabled NO -resultBundlePath "$results/Pilot.xcresult"
  "-only-testing:IumrahAIPilotUITests/IumrahAIPilotUITests/$method")
if [[ "$record" == no ]]; then
  "${test_command[@]}"
else
  python3 - "$selected" "$results" "$capture" "${test_command[@]}" <<'PY'
import signal, subprocess as sp, sys, time
from pathlib import Path

device, out, key = sys.argv[1:4]
video = Path(out) / "Conversation.mov"
runner = "com.iumrah.app.aipilot.uitests.xctrunner"
def interrupted(*_):
    raise KeyboardInterrupt
signal.signal(signal.SIGTERM, interrupted)
signal.signal(signal.SIGHUP, interrupted)

def finish(process, sig):
    if process.poll() is None:
        process.send_signal(sig)
    try:
        return process.wait(timeout=12)
    except sp.TimeoutExpired:
        process.kill()
        return process.wait()

test = sp.Popen(sys.argv[4:])
recorder = marker = None
closed = False
try:
    while test.poll() is None and not closed:
        if not recorder:
            # Runner data path can change during install. Never inspect the app container.
            found = sp.run(["xcrun", "simctl", "get_app_container", device, runner, "data"],
                           capture_output=True, text=True, timeout=10)
            if found.returncode == 0 and found.stdout.strip():
                marker = Path(found.stdout.strip()) / "tmp" / key
                if marker.with_suffix(".ready").is_file():
                    recorder = sp.Popen(["xcrun", "simctl", "io", device, "recordVideo",
                                         "--codec=h264", str(video)], start_new_session=True)
                    deadline = time.monotonic() + 150
                    time.sleep(1)
                    if recorder.poll() is not None or test.poll() is not None:
                        raise SystemExit("Simulator recording failed to start.")
                    marker.with_suffix(".active").touch()
        elif recorder.poll() is not None or time.monotonic() >= deadline:
            raise SystemExit("Simulator recording ended unexpectedly or exceeded its time limit.")
        elif marker.with_suffix(".stop").is_file():
            rc = finish(recorder, signal.SIGINT)
            if rc not in (0, -signal.SIGINT, 130) or not video.is_file() or video.stat().st_size < 1024:
                raise SystemExit("No completed local video.")
            closed = True
            marker.with_suffix(".closed").touch()
            print("Local Simulator recording:", video, flush=True)
        time.sleep(0.2 if recorder else 0.6)
    status = test.wait()
    if status: raise SystemExit(status)
    if not closed: raise SystemExit("Missing recording handshake. No movie accepted.")
finally:
    if recorder is not None and recorder.poll() is None: finish(recorder, signal.SIGINT)
    if not closed and video.exists(): video.unlink()
    if test.poll() is None: finish(test, signal.SIGTERM)
    if marker is not None:
        for suffix in [".ready", ".active", ".stop", ".closed"]:
            marker.with_suffix(suffix).unlink(missing_ok=True)
PY
fi
xcrun xcresulttool get test-results summary --path "$results/Pilot.xcresult" > "$results/summary.json"
python3 - "$results/summary.json" "$method" <<'PY'
import json,sys
from pathlib import Path
data=json.loads(Path(sys.argv[1]).read_text())
if not (data.get('passedTests')==1 and data.get('totalTestCount')==1 and
        data.get('failedTests')==0 and data.get('skippedTests')==0 and
        data.get('expectedFailures',0)==0):
    raise SystemExit('No single, unskipped pass. Inspect the .xcresult bundle locally.')
print('PASS',sys.argv[2])
PY
