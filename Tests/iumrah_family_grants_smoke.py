"""Read the production Swift grant catalogue, not a copy of the permission list."""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
project = Path(__file__).resolve().parents[1]
src = project / 'Sources'
shell = src / 'AppShell'
def decl(text, header):
    start = text.index(header)
    level = 1
    pos = text.index('{', start) + 1
    while level:
        level += (text[pos] == '{') - (text[pos] == '}')
        pos += 1
    return text[start:pos] + '\n'
def read(name):
    return (shell / (name + '.swift')).read_text()
for file in ['FamilyRecipientHome','FamilySharedSections','FamilyObserverLanding','FamilyRecipientPreview']:
    content = read(file)
    assert not any(word in content for word in ('CLLocationManager','requestLocation()', 'UserDefaults', 'BookingStore', 'MapUserLocation', 'UserAnnotation('))
assert 'family.clearPrivateProjection()' in read('FamilyRecipientHome')
assert 'FamilySharingReview(access: item.access, recipient: true' in read('FamilyRecipientPreview')
assert 'guard available, scene == .active else' in read('FamilySinglePositionButton')
for word in ['family.sender.pause','family.sender.pauseLocation','family.sender.preview','family.sender.save']:
    assert word in read('FamilySenderSheet')
if not shutil.which('swiftc'):
    print('PASS privacy checks. Swift tests require swiftc.')
    raise SystemExit
settings = read('AppSettingsStore')
main = 'import Foundation\nenum AppSettingsStore {\n' + settings[settings.index('enum Language:'):settings.index('var isRightToLeft:')]
main += decl(settings,'var localeIdentifier:') + '}\n}\n'
main += 'enum IumrahNavigationCopy {\n' + decl(read('IumrahAdaptiveAppShell'), 'static func text(') + '}\n'
main += 'enum IumrahDiscoveryPolicy {\n' + decl((src/'Core/IumrahDiscoveryPolicy.swift').read_text(),'static func date(') + '}\n'
# Exercise the real city dictionary without the unrelated booking error types.
catalogue = (src/'Core/AppLocalization.swift').read_text()
main += 'struct L10n {\n' + decl(catalogue, 'static func text(') + catalogue[catalogue.index('private static let dictionary:'):]
main += '''
let keys = FamilySharingGroup.allCases.flatMap(\\.rights)
precondition(keys.count == 25 && Set(keys).count == keys.count && Set(keys) == Set(FamilyRight.allCases))
precondition(FamilyRight.locationChildren.isSubset(of: Set(FamilySharingGroup.position.rights)))
let instant = try! Date("2030-01-05T09:00:00Z", strategy: .iso8601)
let access = FamilyGrant(rights: [.status, .route, .flights, .pastEvents, .nextEvents, .signals, .hotels], duration: .trip)
let invitation = FamilyAccessItem(id: "test", state: "active", addressed: false, sender: "Amira",
    expiresAt: instant.timeIntervalSince1970 * 1000, match: nil, verificationCode: nil,
    bookingID: nil, tripStatus: "IN_TRIP", startDate: "2030-01-04", endDate: "2030-01-10", maskedContact: nil,
    details: .init(events: [
        .init(kind: "checkIn", at: "2030-01-05T13:00:00Z", phase: "next", leg: "makkah"),
        .init(kind: "landed", at: "2030-01-05T08:59:00Z", phase: "past", source: "carrier", leg: "outbound"),
        .init(kind: "scheduleChanged", at: "2030-01-04T07:00:00Z", phase: "past", source: "change", leg: "outbound")
    ], signal: .init(kind: "help", at: instant.timeIntervalSince1970 * 1000)),
    policy: access, version: 1, suspended: false)
let home = FamilyHomePolicy.snapshot([invitation], now: instant, observerZone: TimeZone(identifier: "Asia/Tashkent")!)
let next = home.next!
precondition(home.events.count == 4 && home.events.allSatisfy { !$0.symbol.isEmpty })
precondition(AppSettingsStore.Language.allCases.count == 8)
for language in AppSettingsStore.Language.allCases {
    precondition(Set(keys.map { $0.title(language) }).count == keys.count)
    precondition(Set(FamilyDuration.allCases.map { $0.title(language) }).count == 3)
    let c = FamilyObserverCopy(language: language)
'''
names = re.findall(r'var (\w+): String \{', read('FamilySharedCopy') + read('FamilyHomeCopy') + read('FamilyPackageCopy'))
main += '    let labels = [' + ', '.join('c.' + k for k in names) + ']\n'
main += '''
    precondition(labels.allSatisfy { !$0.isEmpty && !$0.contains("iumrah ID") })
    precondition(Set(home.events.map { c.source($0) }).count == 4)
    precondition(Set(home.events.map { c.title($0) }).count == 4)
    precondition(c.eventContext(next) == L10n.text("city_makkah", language) && c.eventContext(next) != "city_makkah")
    precondition(c.eventTime(next, zone: next.zone) != c.eventTime(next, zone: next.observerZone!))
    precondition(c.phase(home.people[0]) == c.duringTrip && c.progress(home.people[0]) == c.dayNumber + " 2")
    precondition(c.homeSummary(home)?.contains("Amira") == true && c.homeSummary(home)?.contains(c.helpMessage) == true)
    let errors = ["ACCESS_CHANGED", "ACCESS_DENIED", "INVALID_ACCESS"]
    for error in errors { precondition(!FamilyAccessError(code: error).message(language).isEmpty) }
}
print("PASS: 25 permissions, eight locales, three durations, recipient privacy and observer home presentation")
'''
files = [src/'Core/FamilyAccessModels.swift', src/'Core/FamilyGrant.swift', src/'Core/FamilyHomePolicy.swift',
         src/'FlightEngine/FlightReferenceCatalog.swift']
files += [src/'Core'/(name+'Localization.swift') for name in ['Arabic','Turkish','Indonesian','Malay']]
files += [shell/'FamilyHomeCopy.swift', shell/'FamilyHomePresentation.swift', shell/'FamilyPackageCopy.swift']
files += [shell/(name+'.swift') for name in ['FamilySharingCopy','FamilySharedCopy','FamilySenderCopy','FamilyAccessCopy','FamilyObserverCopy','FamilyRecipientCopy']]
with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp)/'main.swift'
    path.write_text(main)
    executable = Path(tmp)/'grants'
    subprocess.run(['swiftc', '-swift-version', '6', '-whole-module-optimization', '-Onone',
                    *files, path, '-o', executable],check=True)
    subprocess.run([executable],check=True)
