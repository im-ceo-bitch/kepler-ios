"""Stage a disposable XcodeGen project. No files are copied from the app sandbox."""
from pathlib import Path
import json
import os
import re
import struct
import sys

ROOT = Path(__file__).resolve().parents[1]
TARGET = "AITripSnapshots04Tests"
HOST_ID = "com.iumrah.app.aipilot"


def stage(dest):
    source = json.loads((ROOT/'project-ai-pilot.json').read_text())
    app = source['targets']['iumrah']
    base = app['settings']['base']
    if (source['name'] != 'iumrahAIPilot' or base['PRODUCT_BUNDLE_IDENTIFIER'] != HOST_ID
            or 'IUMRAH_AI_PILOT' not in base['SWIFT_ACTIVE_COMPILATION_CONDITIONS']):
        raise ValueError('Expected an isolated iumrah pilot.')
    if dest == ROOT or ROOT in dest.parents:
        raise ValueError("Use a fresh location outside the source tree.")
    dest.mkdir(mode=0o700)
    # Keep source paths relative to the disposable .xcodeproj. In particular,
    # don't duplicate credentials, resource trees, project files or profiles.
    def relative(name):
        item = (ROOT/name).resolve(strict=True)
        if ROOT not in item.parents:
            raise ValueError('Invalid source path')
        return os.path.relpath(item, dest)
    source['name'] = "iumrahSnapshots04"
    for package in source['packages'].values():
        if 'path' in package:
            package['path'] = relative(package['path'])
    base['INFOPLIST_FILE'] = relative(base['INFOPLIST_FILE'])
    base.pop('DEVELOPMENT_TEAM', None)
    base.update(ENABLE_TESTABILITY=True, PRODUCT_MODULE_NAME='iumrah')
    roots = [entry for entry in app['sources'] if entry['path'] == 'Sources']
    if len(roots) != 1 or not (ROOT/'Sources/App/IumrahApp.swift').is_file():
        raise ValueError('Cannot isolate the application entry point.')
    roots[0].setdefault('excludes', []).append('App/IumrahApp.swift')
    for entry in app['sources']:
        entry['path'] = relative(entry['path'])
    # The original app initializer and delegate are never launched by the
    # snapshot process. The pilot source tree and normal target are untouched.
    (dest/'Host.swift').write_text('''import SwiftUI
@main struct IumrahApp: App {
    var body: some Scene { WindowGroup { Color.clear } }
}
''')
    app['sources'].append({'path': 'Host.swift'})
    app['scheme'] = {'testTargets': [TARGET]}
    source['targets'] = {'iumrah': app, TARGET: {
        'type': 'bundle.unit-test', 'platform': 'iOS',
        'sources': [{'path': relative('Tests/AITripSnapshots04.swift'), 'buildPhase': 'sources'},
                    {'path': relative('Tests/iumrah_ai_rich.ndjson'), 'buildPhase': 'resources'}],
        'dependencies': [{'target': 'iumrah'}],
        'settings': {'base': {
            'PRODUCT_BUNDLE_IDENTIFIER': HOST_ID+'.snapshots04',
            'TEST_HOST': '$(BUILT_PRODUCTS_DIR)/iumrah.app/iumrah',
            'BUNDLE_LOADER': '$(TEST_HOST)',
            'TEST_TARGET_NAME': 'iumrah',
            'GENERATE_INFOPLIST_FILE': True,
            'TARGETED_DEVICE_FAMILY': '1',
            'SUPPORTS_MACCATALYST': False
        }}
    }}
    (dest/'spec.json').write_text(json.dumps(source, indent=2)+'\n')


def simulator():
    candidates = []
    for runtime, devices in json.load(sys.stdin)['devices'].items():
        match = re.fullmatch(r'com\.apple\.CoreSimulator\.SimRuntime\.iOS-(\d+)-(\d+)(?:-(\d+))?', runtime)
        if not match or int(match[1]) < 17:
            continue
        for device in devices:
            kind = device.get('deviceTypeIdentifier', '')
            if not kind.startswith('com.apple.CoreSimulator.SimDeviceType.iPhone-') or not device.get('isAvailable', True):
                continue
            large = int('Pro-Max' in kind or 'Plus' in kind)
            candidates.append((large, tuple(map(int, match.groups('0'))), kind, runtime))
    if not candidates:
        raise SystemExit("An available iPhone simulator with iOS 17 or newer is required.")
    print(*max(candidates)[2:])


def collect(source, dest):
    """Extract only the 12 named fixture images, never the host container."""
    if source.is_symlink():
        raise ValueError('Unexpected symbolic link.')
    dest.mkdir(mode=0o700)
    for name, width, height in [('ru', 375, 812), ('en-dark', 414, 896),
                                ('ar-rtl', 375, 812), ('ru-ax', 414, 896)]:
        for surface in ['deck', 'compare', 'detail']:
            path = source/f'{name}-{surface}.png'
            if path.is_symlink() or not path.is_file():
                raise ValueError('Missing snapshot '+path.name)
            data = path.read_bytes()
            if (data[:8] != b'\x89PNG\r\n\x1a\n' or len(data) < 2048 or
                    struct.unpack('>II', data[16:24]) != (2*width, 2*height)):
                raise ValueError('Invalid image or geometry '+path.name)
            (dest/path.name).write_bytes(data)
    print('PASS 12 native PNGs at 2x. Review the layout, wrapping and RTL manually.')


if __name__ == '__main__':
    command = sys.argv[1]
    if command == 'stage':
        stage(Path(sys.argv[2]).resolve())
    elif command == 'simulator':
        simulator()
    elif command == 'collect':
        collect(Path(sys.argv[2]), Path(sys.argv[3]))
    else:
        raise SystemExit('Unknown action.')
