#!/usr/bin/env python3
"""Offline, deterministic guide tests, using the real Swift resolver and content."""
import json
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory

src = Path(__file__).resolve().parents[1] / "Sources"
guide = src / "Intelligence/Companion"
model = guide / "Knowledge07Contents.swift"
screen = guide / "Knowledge07View.swift"
topics = guide / "Knowledge07Topic.swift"
shell = (src / "AppShell/IumrahAdaptiveAppShell.swift").read_text()
resolver = shell.split("enum IumrahNavigationCopy {")[1].split("    static func pastTrips")[0]
settings = (src / "AppShell/AppSettingsStore.swift").read_text().split("enum Language: String, CaseIterable, Identifiable {")[1]
values = settings.split("        var id:")[0]
language = "var localeIdentifier: String {" + settings.split("var localeIdentifier: String {")[1].split("\n    }")[0]
production = model.read_text()
view = screen.read_text()
for text in [production, topics.read_text(), view]:
    assert text.startswith("#if IUMRAH_AI_PILOT") and text.rstrip().endswith("#endif")
    assert not any(term in text for term in ("URLSession", "UserDefaults", "BookingStore", "IumrahAIConnection", "accessToken",
                                               "WKWebView", "onAppear", "AsyncImage", "iUmrah", ".task {", ".onSubmit"))
assert "Link(destination: url)" in view and ".disabled(network.status == .offline)" in view
assert ".searchable(" in view and ".isAccessibilitySize" in view and ".rightToLeft" in view
targets = re.findall(r'(?<=https://)[^"]+',production)
assert sorted(targets)==sorted(["umrah.nusuk.sa/Journey", "www.nusuk.sa/service/umrah-permit/",
                      "www.nusuk.sa/en/service/umrah-permit/", "visa.visitsaudi.com/"])
for file in ("Core/IumrahJourneyState.swift", "Intelligence/Travel/AITripSurface05.swift",
             "Views/Wallet/IumrahTravelWalletView.swift", "Views/Package/FinalPackageView.swift",
             "Models/BookingModels.swift","Intelligence/Travel/IumrahAITransferPolicy.swift","Views/Chat/BookingChatView.swift"):
    assert (src/file).is_file() and file in production
rows = re.findall(r'var (\w+): String \{\s+t\((.*?)\)\s*\}',production,re.S)
assert len(rows)>=42 and len({key for key, content in rows})==len(rows)
for key, content in rows:
    text = json.loads('[' + content + ']')
    assert len(text) == 8 and all(value and value.strip()==value for value in text)
    assert re.search('[А-Яа-яЁё]',text[0]) and re.search('[А-Яа-яЁёЎў]',text[3])
    assert re.search('[ء-ي]',text[4])
    assert not re.search('[А-Яа-яЁё]',text[2])
subprocess.run(["swiftc", "-frontend", "-parse", "-D", "IUMRAH_AI_PILOT", topics, model, screen],check=True)
with TemporaryDirectory() as td:
    main=Path(td, "main.swift")
    main.write_text("import Foundation\nenum AppSettingsStore {enum Language:String, CaseIterable {\n" + values + language +
                    "\n}}\nenum IumrahNavigationCopy {" + resolver + "}\n" + r"""
precondition(Knowledge07Copy.publication == "2027-01-02" && Knowledge07Copy.version == "1.0")
precondition(Knowledge07Topic.allCases.count == 8)
let checks: [(AppSettingsStore.Language, Knowledge07Topic, String)] = [
    (.russian, .transfer, "ВОДИТЕЛЯ"), (.english,.terms,"PRICE"),
    (.uzbek, .transfer, "qo'nish"),
    (.uzbekCyrillic,.rituals,"ЭҲРОМ"), (.arabic,.rituals,"العُـمْرة"),
    (.turkish,.support,"İLETİŞİM"), (.indonesian,.itinerary,"BESOK"), (.malay,.visa,"VISA")
]
for (language, topic, query) in checks {
    let copy = Knowledge07Copy(language: language)
    let locale = Locale(identifier: language.localeIdentifier)
    precondition(!copy.editionDate.isEmpty)
    precondition(copy.article(topic).matches(query,locale: locale), "Search failed for " + language.rawValue)
    var titles = Set<String>()
    for key in Knowledge07Topic.allCases {
        let item = copy.article(key)
        precondition(titles.insert(item.title).inserted && item.topic == key)
        precondition(item.first.count > 25 && item.next.count > 25)
        precondition(item.matches(item.title,locale:locale))
        precondition(item.matches("  \n",locale:locale))
        precondition(!item.matches("q9xy7zzz",locale:locale))
        precondition((item.origin != nil) == item.sites.isEmpty)
        if key == .visa { precondition(item.sites == [.visa]) }
        if key == .rituals { precondition(item.sites == [.rites,.permit]) }
        for site in item.sites {
            guard let url = site.destination(arabic:language == .arabic) else { fatalError() }
            precondition(url.scheme == "https" && url.query == nil && url.fragment == nil)
            precondition(url.user == nil && url.password == nil && url.port == nil && !copy.label(site).isEmpty)
            if site == .permit { precondition(url.path.contains("/en/") == (language != .arabic)) }
        }
    }
}
let visas = ["Какая виза нужна для умры?", "Do I need a visa?", "Vizasiz borish mumkinmi?", "Виза керакми?",
             "هَلْ أَحْتَاجُ إِلَى تَأْشِيرَةٍ؟", "Vize gerekli mi?", "Apa persyaratan masuk?", "Syarat kemasukan?"]
let rites = ["Как оформить разрешение на умру?", "How to perform Umrah?", "Ehromga qachon kiriladi?",
             "Тавофни қандай қиламан?", "كَيْفَ أَحْجِزُ تَصْرِيحَ العُمْرَةِ؟", "Umre izni nasıl alınır?",
             "Bagaimana cara izin umrah?", "Bagaimana memohon permit umrah?"]
let skip = ["What's the weather?", "Что завтра?", "Пакет с визой", "Подбери отель рядом с Каабой",
            "Add visa to this quote", "Show my hotel documents", "Can I use a Visa card?", "Say hello",
            "Mehmonxona narxi viza bilan", "Меҳмонхона ҳужжатлари виза билан", "فندق شامل التأشيرة",
            "Otel fiyatına vize dahil mi?", "Paket termasuk visa", "Harga pakej termasuk visa",
            "Advise me", "visage", "Византийская история", "Ищу авиабилет с визой", "", String(repeating:"1",count:6000) + " visa"]
for text in visas { precondition(Knowledge07Topic.reference(in:text) == .visa,text) }
for text in rites { precondition(Knowledge07Topic.reference(in:text) == .rituals,text) }
for text in skip { precondition(Knowledge07Topic.reference(in:text) == nil,text) }
let russian = Knowledge07Copy(language:.russian)
precondition(russian.article(.rituals).matches("Что такое таваф?", locale:Locale(identifier:"ru_RU")))
precondition(!russian.article(.visa).matches("Что такое таваф?", locale:Locale(identifier:"ru_RU")))
print("PASS 8-language routing for permits, rites and entry with exclusions for pricing, hotel, unrelated and payment requests")
print("PASS 8 topics × 8 languages, static sources, explicit links, no remote content, locale search and edition")
""")
    binary=Path(td,"guide")
    subprocess.run(["swiftc","-D","IUMRAH_AI_PILOT","-swift-version","5",topics,model,main,"-o",binary],check=True)
    subprocess.run([binary],check=True)
print("PASS",len(rows),"localized rows × 8 and pilot view parse. Web availability and Apple UI are separate checks.")
