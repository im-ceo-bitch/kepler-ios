#!/usr/bin/env python3
"""Compile the production contact formatting and autofill rules with local fields."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

sources = Path(__file__).resolve().parents[1] / 'Sources'
models = (sources / 'Models/IumrahAccountModels.swift').read_text()
settings = (sources / 'AppShell/AppSettingsStore.swift').read_text()
root = (sources / 'Views/RootView.swift').read_text()
care = (sources / 'Views/Tabs/CareHomeView.swift').read_text()
assert 'settings.syncAccountAutofill(from: oldAccount, to: newAccount)' in root
assert 'showDiscoveryCareRequest = false' in care.split('.onChange(of: account.iumrahID)', 1)[1].split('}', 1)[0]

swift = models.split('struct IumrahAccountProfileUpdateRequest', 1)[0]
swift += """
final class AppSettingsStore {
    var firstName = "", lastName = "", phone = "", email = "", telegram = "", whatsapp = ""
}
"""
swift += settings[settings.index('extension AppSettingsStore {'):]
swift += """
let initial = IumrahAccountProfile(iumrahID: "100", displayName: " ",
    firstName: "Анна", lastName: "Ли", phone: "+998 (90) 000-00-42",
    email: "anna@example.org", telegram: "anna", whatsapp: "")
let update = IumrahAccountProfile(iumrahID: "100", displayName: "Анна Ли",
    firstName: "Анна", lastName: "Ли", phone: "+998900000094",
    email: "new@example.org", telegram: "new", whatsapp: "+998900000027")
precondition(IumrahProfileSummary.name(initial) == "Анна Ли")
precondition(IumrahProfileSummary.initials("  Анна  Ли  ") == "АЛ")
precondition(IumrahProfileSummary.initials("مريم") == "م")
precondition(IumrahProfileSummary.initials("  ") == nil)
precondition(IumrahProfileSummary.contact(phone: initial.phone, email: initial.email) == "+998 •• ••• •• 42")
precondition(IumrahProfileSummary.contact(phone: "", email: initial.email) == "a•••@example.org")
precondition(IumrahProfileSummary.contact(phone: "12", email: "") == nil)
print("PASS profile display name, initials and masked contacts")

let fields = AppSettingsStore()
fields.syncAccountAutofill(to: initial)
precondition(fields.whatsapp == initial.phone && fields.phone == initial.phone)
fields.telegram = "edited"
fields.syncAccountAutofill(from: initial, to: update)
precondition(fields.email == update.email && fields.whatsapp == update.whatsapp && fields.phone == update.phone)
fields.syncAccountAutofill(from: update, to: nil)
precondition(fields.firstName.isEmpty && fields.lastName.isEmpty && fields.email.isEmpty)
precondition(fields.phone.isEmpty && fields.whatsapp.isEmpty && fields.telegram == "edited")
fields.syncAccountAutofill(to: initial)
fields.syncAccountAutofill(from: initial, to: nil)
precondition(fields.whatsapp.isEmpty && fields.phone.isEmpty && fields.telegram == "edited")
print("PASS pull, logout and guest contact isolation including fallback WhatsApp")
"""
with TemporaryDirectory() as tmp:
    main = Path(tmp) / 'main.swift'
    main.write_text(swift)
    binary = Path(tmp) / 'autofill'
    subprocess.run(['swiftc', sources / 'Core/IumrahProfileSummary.swift', main, '-o', binary], check=True)
    subprocess.run([binary], check=True, timeout=10)
