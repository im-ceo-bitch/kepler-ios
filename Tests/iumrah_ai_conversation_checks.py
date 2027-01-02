"""Check the actual copy resolver, wiring, integration and pilot-only boundaries."""
from pathlib import Path
import json, re, subprocess, tempfile

root = Path(__file__).resolve().parents[1]
source = root/'Sources'
folder = source/'iumrah AI/Chat'
chat = {f.stem:f.read_text() for f in folder.glob('*.swift')}
for key, content in chat.items():
    assert content.startswith("#if IUMRAH_AI_PILOT") and content.strip().endswith("#endif"), key
    assert all(x not in content for x in ('api.openai.com','Bearer sk-', 'SIWC_CLIENT_SECRET','ACCESS_AUD','openURL(')),key
copy = chat['IumrahAICopy']
resolver=(source/'AppShell/IumrahAdaptiveAppShell.swift').read_text().split('enum IumrahNavigationCopy {')[1].split('    static func pastTrips')[0]
values=(source/'AppShell/AppSettingsStore.swift').read_text().split('enum Language: String, CaseIterable, Identifiable {')[1].split('        var id:')[0]
names=re.findall(r'\bvar (\w+): String \{ t\(',copy)
assert len(names)>=48 and len(set(names))==len(names)
translated = re.findall(r'(?:return |\{ )t\((.*)\)',copy)
for row in translated:
    fields=json.loads('['+row+']')
    assert len(fields)==8 and all(s.strip() and 'iUmrah' not in s for s in fields)
with tempfile.TemporaryDirectory() as td:
    main=Path(td,'main.swift')
    main.write_text("import Foundation\nenum AppSettingsStore { enum Language: String, CaseIterable {\n"+values+
        "}}\nenum IumrahNavigationCopy {"+resolver+"}\n"+
        "for locale in AppSettingsStore.Language.allCases {\nlet c=IumrahAICopy(language:locale)\n"+
        "let list=["+",".join("c."+x for x in names)+"]\n"+
        "precondition(list.allSatisfy { !$0.isEmpty }); precondition(c.error(\"history_full\")==c.full)\n"+
        "precondition(c.helpful != c.unhelpful && c.newChat != c.remove)\n}\n")
    subprocess.run(['swiftc','-D','IUMRAH_AI_PILOT',folder/'IumrahAICopy.swift',main,'-o',Path(td,'checks')],check=True)
    subprocess.run([Path(td,'checks')],check=True)
print("PASS",len(translated),"localized rows x 8 languages, compiled Swift navigation resolver")
page = chat['IumrahAIPage']
scroll = chat['IumrahAITranscript']
msg = chat['IumrahAIMessage']
archive = chat['IumrahAIArchive']
agent=(source/'Views/RootView.swift').read_text()
support=(source/'Views/Tabs/CareHomeView.swift').read_text()
assert '[.home, .hotels, .booking, .care, .account]' in (source/'Core/IumrahAdaptivePageModel.swift').read_text()
assert 'IumrahAIEntry' not in support and 'showIntelligence' not in support
assert 'IumrahAIPage(storage: storage, openTeam: { showTeam = true }, openStaffChat: staffAction)' in support
assert 'navigationDestination(isPresented: $showTeam) { teamPage }' in support
assert 'key == chatKey(for: trip)' in support and 'dismissPilotDestinations()' in support
assert '.id(storage.scope)' in support and 'if !observer && !aiSuppressed {' in support
assert all(f'iumrah.ai.{item}' in page for item in ['team', 'staff', 'options'])
assert 'IumrahAIStore.suspendSession()' in agent and 'IumrahAIStore.backgroundSession()' in agent
assert 'IumrahAIStore.session(storage:' in page and '.id(store.dialog.id)' in page
assert 'store.setDraft($0, in: chatID)' in scroll and 'store.draft(in: chatID)' in scroll
assert '.onChange(of: visible)' in scroll and 'driver.start()' in scroll
assert 'let shown = paused?.id' in scroll and 'paused = nil' in scroll
assert '.localOnly: true' in msg and '.expirationDate:' in msg
assert 'turn.hotels' in msg and 'IumrahAIHotelDeck(hotels: hotels, copy: copy,' in msg
assert 'IumrahAIHotelCard(hotel: hotel)' in ''.join(p.read_text() for p in (source/'iumrah AI/Catalog').glob('*.swift'))
assert '.accessibilityIdentifier("iumrah.ai.history.item."' in archive
spec=json.loads((root/'project-ai-pilot.json').read_text())['targets']['iumrah']
assert 'IUMRAH_AI_PILOT' in spec['settings']['base']['SWIFT_ACTIVE_COMPILATION_CONDITIONS']
assert 'IUMRAH_AI_PILOT' not in (root/'project.yml').read_text()
assert spec['settings']['base']['PRODUCT_BUNDLE_IDENTIFIER']=='com.iumrah.app.aipilot'
assert 'IumrahAIFrameProbe' in chat and 'arguments.contains("-iumrahAIFrames")' in chat['IumrahAIFrameProbe']
print('PASS structural checks for the five tabs, history, pilot isolation, source cards, clipboard, display pause and optional diagnostics')
