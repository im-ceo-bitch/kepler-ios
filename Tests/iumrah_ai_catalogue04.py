"""Execute catalogue sorting, localization and media boundaries on Foundation."""
from pathlib import Path
from tempfile import TemporaryDirectory
import json
import re
import subprocess

root = Path(__file__).resolve().parents[1]
sources = root / 'Sources'
catalogue = sources / 'Intelligence/Catalog'
settings = (sources/'AppShell/AppSettingsStore.swift').read_text()
languages = settings.split('enum Language: String, CaseIterable, Identifiable {')[1].split('        var id:')[0]
locales = settings.split('        var localeIdentifier: String {')[1].split('\n    }')[0]
resolver = (sources/'AppShell/IumrahAdaptiveAppShell.swift').read_text().split(
    'enum IumrahNavigationCopy {')[1].split('    static func pastTrips')[0]
presentation = (catalogue/'IumrahAIHotelPresentation.swift').read_text()
for row in re.findall(r'(?:return |\{ )t\((.*)\)', presentation):
    strings = json.loads('['+row+']')
    assert len(strings) == 8 and all(val.strip() for val in strings)
driver = """import Foundation
enum AppSettingsStore { enum Language: String, CaseIterable {
""" + languages + "    var localeIdentifier: String {" + locales + """
} }
enum IumrahNavigationCopy {""" + resolver + "}\n" + r'''
func hotel(_ payload: String) -> IumrahAIHotel {
    try! JSONDecoder().decode(IumrahAIHotel.self, from: Data(payload.utf8))
}
let first = hotel(#"{"id":"site-A","name":"Hotel 12","city":"Madinah","stars":4,"reviewCount":293,"rating":8.75,"coverPath":"/api/catalog/hotels/site-A/images/_v1~x.jpeg"}"#)
let missing = hotel(#"{"id":"site-B","name":"Alpha","city":"Madinah","stars":0,"rating":7.3}"#)
let third = hotel(#"{"id":"site-C","name":"Hotel 2","city":"Madinah","stars":5,"reviewCount":293,"rating":4.99}"#)
let same = hotel(#"{"id":"site-D","name":"Alpha","city":"Madinah","coverPath":"/api/catalog/hotels/site-A/images/_v1~x.jpeg"}"#)
let some = hotel(#"{"id":"site-E","name":"Beta","city":"Madinah","reviewCount":2934}"#)
let rows = [first, missing, third]
precondition(missing.reviewCount == nil && missing.rating == nil && missing.stars == nil)
precondition(same.coverPath == nil)
precondition(AICatalogueOrder.choices(rows) == [.source, .stars, .reviews, .name])
precondition(AICatalogueOrder.choices([missing,same]) == [.source])
precondition(AICatalogueOrder.choices([missing,some]) == [.source,.reviews,.name])
precondition(AppSettingsStore.Language.allCases.count == 8)
for language in AppSettingsStore.Language.allCases {
    let words = AICatalogueText(language: language)
    let texts = [words.compare, words.cards, words.sort, words.hotel, words.stars, words.rating, words.reviews, words.scale, words.missing]
    precondition(texts.allSatisfy { !$0.isEmpty })
    precondition(Set(AICatalogueOrder.allCases.map(words.order)).count == 4)
    precondition(AICatalogueOrder.source.apply(to: rows, locale: words.locale) == rows)
    precondition(AICatalogueOrder.stars.apply(to: rows, locale: words.locale) == [third, first, missing])
    precondition(AICatalogueOrder.reviews.apply(to: rows, locale: words.locale) == [first, third, missing])
    precondition(AICatalogueOrder.reviews.apply(to: [third, some, first], locale: words.locale) == [some, third, first])
    precondition(AICatalogueOrder.name.apply(to: rows, locale: words.locale) == [missing, third, first])
    let spoken = words.description(first, city: "Madinah")
    precondition(spoken.contains(words.stars) && spoken.contains(words.rating) && spoken.contains(words.reviews))
    precondition(!spoken.contains("/10") && words.score(missing) == nil && words.score(some) == nil)
    precondition(words.description(missing, city: "Madinah") == "Alpha. Madinah")
}
let prefix = "/api/catalog/hotels/"
let ok = first.coverPath!
precondition(AIStayMedia.checked(ok) == ok)
for raw in ["", "javascript:alert(1)", "https://external.invalid" + ok, "/" + ok, ok + "/",
            ok + "?query", ok + "#s", ok + "\n", ok + "..", ok + "%20", ok + "\\",
            prefix + "team/images/a", prefix + "client/images/a", prefix + "a/images",
            prefix + "one/images/" + String(repeating: "x", count: 181),
            prefix + "x/images/../y", prefix + "x/images/-a/../../../b"] {
    precondition(AIStayMedia.checked(raw) == nil)
}
precondition(AIStayMedia.checked(nil) == nil)
print("PASS catalogue • real language resolver x 8, stable order, sparse metadata, no assumed scale, bounded local media")
'''
with TemporaryDirectory() as tmp:
    main = Path(tmp) / 'main.swift'
    main.write_text(driver)
    executable = Path(tmp) / "catalogue"
    subprocess.run(['swiftc','-swift-version','5','-D','IUMRAH_AI_PILOT','-warnings-as-errors',
                    catalogue/'IumrahAIHotel.swift', catalogue/'IumrahAIHotelPresentation.swift',
                    main, '-o', executable], check=True)
    subprocess.run([executable], check=True)

for flags in (['-D','IUMRAH_AI_PILOT'], []):
    subprocess.run(['swiftc','-frontend','-parse',*flags,*sorted(catalogue.glob('*.swift'))],check=True)
for path in catalogue.glob('*.swift'):
    body = path.read_text()
    assert body.startswith('#if IUMRAH_AI_PILOT') and body.strip().endswith('#endif')
    assert all(route not in body for route in ['AsyncImage(', 'URLSession(', 'openURL(', 'https://'])
deck = (catalogue/'IumrahAIHotelDeck.swift').read_text()
card = (catalogue/'IumrahAIHotelCard.swift').read_text()
media = (catalogue/'AIStayImage.swift').read_text()
assert 'IumrahAIHotelCard(hotel: hotel)' in deck and '.scrollTargetLayout()' in deck
assert 'typeSize.isAccessibilitySize' in deck and 'ViewThatFits' in deck
assert all('IumrahAIHotelDestination(hotel: hotel)' in view for view in (deck,card))
assert 'matches.count == 1' in card and 'current.city == hotel.city' in card and 'current.status == "published"' in card
assert 'HotelImageCache.shared.image' in media and 'AppConfig.apiURL(key)' in media and 'cover.key == key' in media
assert 'IumrahClientRouting.prepare(&request)' in (sources/'Services/HotelImageCache.swift').read_text()
print('PASS pilot-only Swift syntax, shared detail route and authorized image path. No Apple runtime exercised.')
