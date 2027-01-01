"""Compile the read-only family summary with its production filters and languages."""
from pathlib import Path
import shutil
import subprocess
import tempfile

project = Path(__file__).resolve().parents[1]
src = project / 'Sources'
shell = src / 'AppShell'
ui = (shell/'FamilySharedSections.swift').read_text()
person = (shell/'FamilyHomeSheet.swift').read_text().split('private struct FamilyHomePersonSheet:')[1].split('private struct FamilyCareLink:')[0]
for forbidden in ['JourneyStore', 'BookingStore', 'FinalPackageView(', '.checkout(', 'UserDefaults',
                  'FamilyAccessService(', 'CLLocationManager', '.requestLocation(', '.onOpenURL(']:
    assert forbidden not in ui + person, forbidden
for expected in ['FamilyTripSummary(person.item)', 'FamilyPackageActions(item: person.item)',
                 'FamilySavedPackagesLink()', 'FamilyTripSummaryAccess(summary: summary)']:
    assert expected in person, expected
assert 'FamilyPackageActions(' not in (shell/'FamilyRecipientPreview.swift').read_text()
assert 'IumrahDisclosureCopy.state' in ui and 'accessibilityReduceMotion' in ui
if not shutil.which('swiftc'):
    print('PASS read-only boundary, Swift execution requires swiftc')
    raise SystemExit

def decl(text, start):
    offset = text.index(start)
    index = text.index('{', offset) + 1
    depth = 1
    while depth:
        depth += (text[index] == '{') - (text[index] == '}')
        index += 1
    return text[offset:index] + '\n'

# Extract language routing only, without linking view or unrelated checkout types.
settings = (shell/'AppSettingsStore.swift').read_text()
language = 'import Foundation\nenum AppSettingsStore {\n'
language += settings[settings.index('enum Language:'):settings.index('var isRightToLeft:')]
language += decl(settings, 'var localeIdentifier:') + '}\n}\n'
navigation = (shell/'IumrahAdaptiveAppShell.swift').read_text()
language += 'enum IumrahNavigationCopy {\n' + decl(navigation, 'static func text(') + '}\n'
catalogue = (src/'Core/AppLocalization.swift').read_text()
language += 'struct L10n {\n' + decl(catalogue, 'static func text(') + catalogue[catalogue.index('private static let dictionary:'):]
files = [src/'Core'/(name+'.swift') for name in ['FamilyAccessModels','FamilyGrant','FamilyHomePolicy']]
files += [src/'FlightEngine/FlightReferenceCatalog.swift']
files += [src/'Core'/(name+'Localization.swift') for name in ['Arabic','Turkish','Indonesian','Malay']]
files += [shell/(name+'.swift') for name in ['FamilyTripSummary','FamilyTripSummaryCopy','FamilyObserverCopy',
                                            'FamilyHomeCopy','FamilySharedCopy']]
files += [project/'Tests/FamilyTripSummarySmoke.swift']
with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp)/'Languages.swift'
    path.write_text(language)
    exe = Path(tmp)/'summary'
    subprocess.run(['swiftc', '-swift-version', '5', '-warnings-as-errors', '-whole-module-optimization', '-typecheck', *files, path], check=True)
    subprocess.run(['swiftc', '-swift-version', '6', '-warnings-as-errors', '-whole-module-optimization', '-Onone',
                    *files, path, '-o', exe],check=True)
    subprocess.run([exe],check=True)
