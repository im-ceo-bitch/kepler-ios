"""Offline checks for the XcodeGen inputs and non-deleting ZIP updater."""
import json
from pathlib import Path
import re
import argparse

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('base', nargs='?', type=Path, help='optional previous iOS checkout')
parser.add_argument('--pbxproj', action='store_true', help='also verify generated pilot Sources build phase')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
sources = root / 'Sources'
legacy = sources / 'Intelligence'
product = sources / 'iumrah AI'
old = {path.relative_to(legacy) for path in legacy.rglob('*.swift')}
current = {path.relative_to(product) for path in product.rglob('*.swift')}
assert current and (product / 'README.md').is_file()
assert {'Catalog', 'Chat', 'Companion', 'Travel', 'Voice'} <= {p.parts[0] for p in current}
for relative in current:
    body = (product / relative).read_text().strip()
    assert body.startswith('#if IUMRAH_AI_PILOT') and body.endswith('#endif'), relative
    assert 'admin.iumrah.app' not in body.replace('superadmin.iumrah.app', ''), relative
for relative in old:
    # An overlay must replace the previous source, not merely add a copy.
    retired = (legacy / relative).read_text().strip()
    assert retired.startswith('// Moved to Sources/iumrah AI/') and '\n' not in retired, relative
    assert relative in current, relative
if args.base:
    original = args.base.resolve() / 'Sources' / 'Intelligence'
    assert original.is_dir()
    baseline = {p.relative_to(original) for p in original.rglob('*.swift')}
    assert baseline and not (baseline - old), sorted(baseline - old)
    print(f'PASS {len(baseline)} old source paths covered by overlay')

pilot = json.loads((root / 'project-ai-pilot.json').read_text())
app = pilot['targets']['iumrah']
assert app['settings']['base']['PRODUCT_BUNDLE_IDENTIFIER'] == 'com.iumrah.app.aipilot'
assert 'IUMRAH_AI_PILOT' in app['settings']['base']['SWIFT_ACTIVE_COMPILATION_CONDITIONS']
[entry] = [x for x in app['sources'] if x['path'] == 'Sources']
assert not any(x['path'].startswith(('Sources/Intelligence', 'Sources/iumrah AI')) for x in app['sources'])
ordinary = (root / 'project.yml').read_text()
assert 'IUMRAH_AI_PILOT' not in ordinary
# Keep the standard-library-only smoke test runnable without the generator's YAML package.
rules = ordinary.split('      - path: Sources\n', 1)[1].split('      - path:', 1)[0]
assert 'excludes:' in rules
regular = {x.strip('"') for x in re.findall(r'^          - (.+)$', rules, re.M)}
retired = {'Intelligence', 'Intelligence/**/*.swift', 'iumrah AI/README.md'}
assert retired <= regular and retired <= set(entry['excludes'])
assert regular - set(entry['excludes']) == {'iumrah AI', 'iumrah AI/**/*.swift'}
assert not any(x.startswith('iumrah AI') and x != 'iumrah AI/README.md' for x in entry['excludes'])
effective = [p for p in sources.rglob('*.swift') if legacy not in p.parents]
assert len({p.name.casefold() for p in effective}) == len(effective), 'Duplicate Swift filenames'
assert all((product / relative) in effective for relative in current)
print(f'PASS {len(current)} pilot files, {len(old)} retired paths, ordinary target isolation, unique Swift filenames')

if args.pbxproj:
    # Optional native verification after XcodeGen. Each source must enter one compile phase.
    project = (root / 'iumrahAIPilot.xcodeproj' / 'project.pbxproj').read_text()
    phases = project.split('/* Begin PBXSourcesBuildPhase section */')[1].split('/* End PBXSourcesBuildPhase section */')[0]
    for path in current:
        assert phases.count('/* ' + path.name + ' in Sources */') == 1, path
    print('PASS native pilot compile phase includes each product source once')
