"""Create a separate XcodeGen spec and Info.plist. Never touch production signing or the default project."""
from pathlib import Path
import plistlib
import subprocess
import sys
import json
import yaml

root = Path(__file__).resolve().parents[1]
spec = yaml.safe_load((root/'project.yml').read_text())
assert spec['name'] == 'iumrah'
app = spec['targets']['iumrah']
spec['name'] = 'iumrahAIPilot'
tests = 'IumrahAIPilotUITests'
app['scheme'] = {'testTargets':[tests]}
spec['targets'] = {
    'iumrah':app,
    tests:{
        'type':'bundle.ui-testing', 'platform':'iOS',
        'sources':[{'path':'PilotUITests'}],
        'dependencies':[{'target':'iumrah'}],
        'settings':{'base':{
            'PRODUCT_BUNDLE_IDENTIFIER':'com.iumrah.app.aipilot.uitests',
            'GENERATE_INFOPLIST_FILE':True, 'TEST_TARGET_NAME':'iumrah',
            'TARGETED_DEVICE_FAMILY':'1,2', 'SUPPORTS_MACCATALYST':False
        }}
    }
}
app['dependencies'] = [item for item in app['dependencies'] if 'target' not in item]
# Local package and localized usage descriptions belong only to this pilot.
spec['packages']['IumrahVoiceCore'] = {'path': 'Packages/IumrahVoiceCore'}
app['dependencies'].insert(0, {'package':'IumrahVoiceCore'})
for source in app['sources']:
    path = Path(source['path'])
    if path == Path('Sources'):
        # Only the pilot compiles the product. Do not re-enable old overlay paths.
        for rule in ('iumrah AI', 'iumrah AI/**/*.swift'):
            source['excludes'].remove(rule)
    if path.parent == Path('Resources') and path.suffix == '.lproj':
        localized = path.parent / 'VoicePilot' / path.name
        if not (root/localized/'InfoPlist.strings').is_file():
            raise RuntimeError(f'Missing pilot usage descriptions for {path.name}')
        source['path'] = localized.as_posix()
settings = app['settings']['base']
assert settings['PRODUCT_BUNDLE_IDENTIFIER']=='com.iumrah.app'
for name in list(settings):
    if name.startswith('CODE_SIGN_ENTITLEMENTS'):
        del settings[name]
settings.update(PRODUCT_BUNDLE_IDENTIFIER='com.iumrah.app.aipilot', SUPPORTS_MACCATALYST=False,
    INFOPLIST_FILE='Resources/AI-Pilot-Info.plist', SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) IUMRAH_AI_PILOT')
info = plistlib.loads((root/'Resources/Info.plist').read_bytes())
info = {
    'CADisableMinimumFrameDurationOnPhone': True,
    'NSMicrophoneUsageDescription': 'Start the microphone to ask questions and interrupt spoken answers.',
    'NSSpeechRecognitionUsageDescription': 'Speech is recognized on this device. Only text is sent to the chat during a conversation.',
    **info
}
info['CFBundleDisplayName'] = 'iumrah Pilot'
for key in ('GIDClientID','GIDServerClientID','CFBundleURLTypes','UIBackgroundModes','NSSupportsLiveActivities'):
    info.pop(key,None)
(root/'Resources/AI-Pilot-Info.plist').write_bytes(plistlib.dumps(info,sort_keys=False))
# JSON is valid YAML. Avoid implicitly coercing string settings such as YES/NO on a second YAML read.
spec_path = root/'project-ai-pilot.json'
spec_path.write_text(json.dumps(spec, ensure_ascii=False,indent=2)+'\n')
if '--spec-only' not in sys.argv:
    subprocess.run(['xcodegen','generate','--spec',str(spec_path)],check=True,cwd=root)
print('iumrahAIPilot.xcodeproj • scheme iumrah • com.iumrah.app.aipilot')
