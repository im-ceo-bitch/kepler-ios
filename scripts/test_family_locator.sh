#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
set -- Sources/Core/{FamilyAccessModels,FamilyGrant,FamilyHomePolicy,FamilyLocatorMapPolicy}.swift \
       Sources/FlightEngine/FlightReferenceCatalog.swift Tests/FamilyLocatorMapSmoke.swift
swiftc -swift-version 5 -warnings-as-errors -typecheck "$@"
swiftc -swift-version 6 -whole-module-optimization -warnings-as-errors "$@" -o "$tmp/map"
"$tmp/map"
python3 Tests/FamilyLocationPublisherSmoke.py
python3 - <<'PY'
from pathlib import Path
import plistlib
import re
app = Path('Sources/AppShell')
settings = plistlib.loads(Path('Resources/Info.plist').read_bytes())
assert 'location' in settings['UIBackgroundModes']
assert 'remote-notification' in settings['UIBackgroundModes']
assert {'sms', 'tel'} <= set(settings['LSApplicationQueriesSchemes'])
key = 'NSLocationWhenInUseUsageDescription'
assert settings[key].strip()
for source in Path('Resources').glob('*.lproj/InfoPlist.strings'):
    assert len(re.findall(r'^"'+key+r'" = "[^"]+";',source.read_text(), re.M)) == 1, source
for source in [*app.glob('FamilyLocator*.swift'), app/'FamilyObserverLanding.swift',app/'FamilyRecipientHome.swift']:
    content = source.read_text()
    for forbidden in ('CLLocationManager', 'requestAlwaysAuthorization', 'requestWhenInUseAuthorization',
                      'UserAnnotation(', '.userLocation(', 'UserDefaults', '.standard.set(', 'BookingStore'):
        assert forbidden not in content, (source, forbidden)
links = (app/'FamilyHomeSheet.swift').read_text()
assert re.search(r'^struct FamilyHomeOptions:',links,re.M) and 'case .arrivals:' in links
assert 'FamilyHomeOptions(person: row.person)' in (app/'FamilyLocatorPanel.swift').read_text()
assert 'FamilyLocationControls(item: item)' in (app/'FamilySenderSheet.swift').read_text()
assert 'FamilySharingLifecycle(' in Path('Sources/Views/RootView.swift').read_text()
pub = Path('Sources/Services/FamilyLocationPublisher.swift').read_text()
assert 'requestAlwaysAuthorization' not in pub and 'showsBackgroundLocationIndicator' in pub
print('PASS observer privacy, sender and alert entry points, background configuration and localized consent strings')
PY
