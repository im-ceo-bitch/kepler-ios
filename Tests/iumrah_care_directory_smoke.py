"""Exercise the actual Care directory, localised copy and privacy gates with no UI or network."""
from pathlib import Path
import platform
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1] / 'Sources'
chat = root / 'Views/Chat'
settings = (root / 'AppShell/AppSettingsStore.swift').read_text()
localization = (root / 'AppShell/IumrahAdaptiveAppShell.swift').read_text()
language = settings[settings.index('enum Language:'):settings.index('var isRightToLeft:', settings.index('enum Language:'))]
selector = localization[localization.index('enum IumrahNavigationCopy {'):localization.index('    static func pastTrips')]
cases = r'''
@main struct CareDirectorySmoke {
    @MainActor static func main() {
        let all = CareTarget.anchors(hasChat: true, hasTrip: true, hasPhone: true, hasTelegram: true)
        precondition(all.count == 9)
        for flags in 0..<16 {
            let targets = CareTarget.anchors(hasChat: flags & 1 != 0, hasTrip: flags & 2 != 0,
                                             hasPhone: flags & 4 != 0, hasTelegram: flags & 8 != 0)
            precondition(Set(targets).count == targets.count)
            precondition(targets.contains(.chat) == (flags & 1 != 0))
            for role in [CareTarget.guide, .driver, .agency] {
                precondition(targets.contains(role) == (flags & 2 != 0))
            }
            precondition(targets.contains(.phone) == (flags & 4 != 0))
            precondition(targets.contains(.telegram) == (flags & 8 != 0))
            precondition(targets.contains(.emergency) && targets.contains(.consultant) && targets.last == .help)
        }
        let codes: [SaudiCareService: String] = [
            .unified: "911", .ambulance: "997", .police: "999", .civilDefense: "998", .traffic: "993"
        ]
        precondition(SaudiCareService.allCases.count == codes.count)
        for (service, code) in codes {
            precondition(service.callURL?.absoluteString == "tel:" + code)
            precondition(IumrahCareContacts.telephone(code) == nil)
        }
        for language in AppSettingsStore.Language.allCases {
            let copy = CareCopy(language: language)
            precondition(!copy.country.isEmpty && !copy.regions.isEmpty)
            precondition(Set(all.map(copy.label)).count == all.count)
            for item in SaudiCareService.allCases { precondition(!copy.service(item).isEmpty) }
            for role in [CareTarget.guide, .driver, .agency] {
                precondition(!copy.role(role).isEmpty && !copy.inquiry(role).isEmpty && !copy.purpose(role).isEmpty)
            }
        }
        for phase in IumrahJourneyPhase.allCases {
            let allowed = [IumrahJourneyPhase.preparation, .ready, .travel].contains(phase)
            let member = CareTeamContact(phase: phase, name: " Guide ", phone: "+1 202 555-0123",
                                          alternate: "+1 202 555-0124", telegram: "@testguide", whatsApp: "+1 202 555-0123")
            precondition(member.canContact == allowed && (member.name == "Guide") == allowed)
            precondition(member.phone?.absoluteString == (allowed ? "tel:+12025550123" : nil))
            precondition((member.telegram != nil) == allowed && (member.whatsApp != nil) == allowed)
        }
        let fallback = CareTeamContact(phase: .travel, name: nil, phone: "", alternate: "+1-202-555-0124",
                                       telegram: nil, whatsApp: nil)
        precondition(fallback.phone?.absoluteString == "tel:+12025550124")
        for number in ["", "911", "*1234567#", "12345678,999", "+1234567;ext=888", "tel:1111111111"] {
            let hidden = CareTeamContact(phase: .ready, name: "Public lead guide", phone: number,
                                         telegram: "https://t.me.invalid/user", whatsApp: "https://wa.me@invalid/abc")
            precondition(!hidden.canContact && hidden.name == nil)
        }
        print("PASS: Care anchors, Saudi service mapping, all languages, phase redaction and safe contact URLs")
    }
}
'''
with tempfile.TemporaryDirectory() as tmp:
    fixture = Path(tmp) / 'CareDirectorySmoke.swift'
    fixture.write_text('import Foundation\nenum AppSettingsStore {\n' + language + '} }\n' + selector + '}\n' + cases)
    flags = ['-static-stdlib'] if platform.system() == 'Linux' else ['-target', platform.machine() + '-apple-macosx14.0']
    binary = Path(tmp) / 'care'
    subprocess.run(['swiftc', *flags, '-parse-as-library', root / 'Core/IumrahJourneyState.swift',
                    chat / 'IumrahCareContacts.swift', chat / 'CareDirectory.swift', chat / 'CareCopy.swift',
                    fixture, '-o', binary], check=True)
    subprocess.run([binary], check=True)
