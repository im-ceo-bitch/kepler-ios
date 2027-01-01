"""Exercise the actual observer Care wire format and all in-app languages."""
from pathlib import Path
from tempfile import TemporaryDirectory
import re
import subprocess

root = Path(__file__).resolve().parents[1] / 'Sources'
app = root / 'AppShell'
view = (app/'FamilyHomeCareView.swift').read_text()
for forbidden in ('BookingStore', 'chatToken', 'UserDefaults', 'CLLocationManager', 'account.email', 'account.phone'):
    assert forbidden not in view
for key in ('shareName', 'shareStatus', 'shareDates'):
    assert f'@State private var {key} = false' in view
subprocess.run(['swiftc', '-frontend', '-parse', '-target', 'arm64-apple-ios17.0',
                app/'FamilyHomeCareView.swift'], check=True)


def body(file, start):
    s = file.read_text()
    begin = s.index(start)
    end = s.index('{', begin) + 1
    depth = 1
    while depth:
        depth += (s[end] == '{') - (s[end] == '}')
        end += 1
    return s[begin:end] + '\n'


settings = (app/'AppSettingsStore.swift').read_text()
swift = 'import Foundation\nenum AppSettingsStore {\n'
swift += settings[settings.index('enum Language:'):settings.index('var isRightToLeft:')] + '}\n}\n'
swift += 'enum IumrahNavigationCopy {\n' + body(app/'IumrahAdaptiveAppShell.swift', 'static func text(') + '}\n'
swift += body(root/'Services/FamilyAccessService.swift', 'struct FamilyAccessRequest:')
swift += r'''
let key = String(repeating: "a", count: 64)
func build(_ name: String = "  Adam  ", _ contact: String = "", _ message: String = " Help\nplease ",
           language: String = "ru", nonce: String = key) -> FamilyCarePayload? {
    FamilyCarePayload(requestKey: nonce, language: language, name: name, contact: contact, message: message,
                      shareName: false, shareStatus: false, shareDates: false)
}
let request = build()!
precondition(request.name == "Adam" && request.message == "Help\nplease" && request.contact.isEmpty)
precondition(build("علي", " +٩٩٨ (٩٠) ١٢٣-٤٥-٦٧ ")?.contact == "+998901234567")
precondition(build("Ольга", "  Name+Reply@example.ORG  ")?.contact == "name+reply@example.org")
for invalid in ["@example.org", "a@b", "a@example.c", "two@@example.org", "a@ b.cc", "a\nb@ex.org",
                "foo<bar>@ex.org", "email", "+00", "+0998901234567", "+99890123456700000", "123456789"] {
    precondition(build("Adam", invalid) == nil)
}
precondition(build(" ") == nil && build("A\nB") == nil && build("A", "", " ") == nil)
precondition(build("A", "", "A\u{202E}B") == nil && build(nonce: "X") == nil && build(language: "xx") == nil)
precondition(build(String(repeating: "a", count: 61)) == nil && build("A", "", String(repeating: "ب", count: 601)) == nil)
let maxPayload = build(String(repeating: "🟢", count: 60), "", String(repeating: "🌐", count: 600))!
let wire = FamilyAccessRequest(action: .care, id: key, revision: 1, care: maxPayload)
let data = try JSONEncoder().encode(wire)
precondition(data.count <= 4096)
let object = try JSONSerialization.jsonObject(with: data) as! [String:Any]
precondition(Set(object.keys) == ["action","id","revision","care"])
let care = object["care"] as! [String:Any]
precondition(Set(care.keys) == ["name","contact","requestKey","language","message","shareName","shareStatus","shareDates"])
precondition(AppSettingsStore.Language.allCases.count == 8)
for lang in AppSettingsStore.Language.allCases {
    precondition(build(language: lang.rawValue) != nil)
    let copy = FamilyObserverCopy(language: lang)
'''
copy = app/'FamilyHomeCareCopy.swift'
labels = re.findall(r'var (care\w+): String', copy.read_text())
assert len(labels) >= 17
swift += '    let labels = [' + ', '.join('copy.'+name for name in labels) + ']\n'
swift += '''
    precondition(labels.allSatisfy { !$0.isEmpty && !$0.contains(" ID") })
}
print("PASS: Care request schema, Unicode, anonymous reply, limits, consent defaults and eight languages")
'''
with TemporaryDirectory() as tmp:
    src = Path(tmp)/'main.swift'
    src.write_text(swift)
    executable = Path(tmp)/'Care'
    files = [root/'Core'/f for f in ['FamilyGrant.swift', 'FamilyAccessModels.swift', 'FamilyCarePayload.swift']]
    subprocess.run(['swiftc', '-swift-version', '6', *files, app/'FamilyObserverCopy.swift', copy, src,
                    '-o', executable], check=True)
    subprocess.run([executable], check=True)
