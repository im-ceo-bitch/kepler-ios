#!/usr/bin/env python3
"""Executable Swift checks of the native iumrah AI companion policy and copy.
Use only synthetic phrases, no real identities or provider requests.
"""
import json
import os
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory

src = Path(__file__).resolve().parents[1] / "Sources"
folder = src/"Intelligence/Companion"
chat = src/"Intelligence/Chat"
copy = (folder/"CompanionCopy07.swift").read_text()
language = (src/"AppShell/AppSettingsStore.swift").read_text().split(
    "enum Language: String, CaseIterable, Identifiable {",1)[1].split("        var id:",1)[0]
resolver = (src/"AppShell/IumrahAdaptiveAppShell.swift").read_text().split(
    "enum IumrahNavigationCopy {",1)[1].split("    static func pastTrips",1)[0]
models = (src/"Models/BookingModels.swift").read_text()
item = re.search(r"(?ms)^struct BookingItineraryItem\b.*?^\}", models).group()
strings = re.findall(r"var (\w+): String \{ IumrahNavigationCopy.text\(language,(.*?)\) \}", copy, re.S)
assert len(strings) >= 41 and len(set(k for k,_ in strings)) == len(strings)
for name, raw in strings:
    words = json.loads("["+raw+"]")
    assert len(words) == 8 and all(w.strip() and "iUmrah" not in w and "\ufffd" not in w for w in words),name
checks = r"""
import Foundation
typealias Intent = CompanionIntent07
typealias Policy = CompanionPolicy07
typealias Prefs = CompanionPreferences07
typealias Event = TripFeed07Event

@main struct TestPolicy07 {
    static func runIntentChecks() {
        // Eight native input surfaces × personal data, source material and
        // ordinary searches. These are not language-model acceptance tests.
        let expected: [Intent?] = [.overview,.today,.tomorrow,.documents,.care,.visa,.rituals,nil]
        let cases: [(String,[String])] = [
            ("ru", ["Какой статус бронирования?", "Что у меня сегодня?", "Что завтра по моей поездке?",
                    "Где мои билеты?", "Свяжи меня с поддержкой", "Нужна ли виза для умры?",
                    "Как совершить умру?", "Подбери отель на завтра"]),
            ("en", ["What’s my booking status?", "What’s on my schedule today?", "What’s on my itinerary tomorrow?",
                    "Open my documents", "Contact support", "Do I need a visa?",
                    "How do I perform Umrah?", "Find a hotel tomorrow"]),
            ("uz", ["Bronim holati qanday?", "Bugun jadvalim qanday?", "Ertaga safarimda nima bor?",
                    "Hujjatlarim qayerda?", "Operator bilan bog‘lang", "Viza kerakmi?",
                    "Umra amallari qanday?", "Ertaga mehmonxona topib ber"]),
            ("uz-cyrl", ["Броним ҳолати қандай?", "Бугун жадвалим қандай?", "Эртага сафаримда нима бор?",
                    "Ҳужжатларим қаерда?", "Оператор билан боғланг", "Виза керакми?",
                    "Умра амаллари қандай?", "Эртага меҳмонхона топиб бер"]),
            ("ar", ["ما حالة الحجز؟", "ما هو جدولي اليوم؟", "ما هو جدولي غداً؟",
                    "أين وثائقي؟", "أحتاج إلى الدعم", "هل أحتاج إلى تأشيرة؟",
                    "ما هي مناسك العمرة؟", "ابحث عن فندق غدًا"]),
            ("tr", ["Rezervasyonum ne durumda?", "Bugün programım nasıl?", "Yarın programım nasıl?",
                    "Biletim nerede?", "Destekle görüşmek istiyorum", "Vize gerekiyor mu?",
                    "Umre nasıl yapılır?", "Yarın otel bul"]),
            ("id", ["Status pemesanan saya", "Apa jadwal saya hari ini?", "Apa jadwal saya besok?",
                    "Di mana tiket saya?", "Hubungi dukungan", "Apakah perlu visa?",
                    "Bagaimana cara umrah?", "Cari hotel untuk besok"]),
            ("ms", ["Status tempahan saya", "Apa jadual saya hari ini?", "Apa jadual saya esok?",
                    "Di mana tiket saya?", "Hubungi sokongan", "Adakah saya perlukan visa?",
                    "Bagaimana cara umrah?", "Cari hotel untuk esok"])
        ]
        precondition(Set(cases.map { $0.0 }) == Set(AppSettingsStore.Language.allCases.map(\.rawValue)))
        var mismatches = [String]()
        for (locale, rows) in cases {
            precondition(rows.count == expected.count)
            for (i, row) in rows.enumerated() where Intent.detect(row) != expected[i] {
                mismatches.append(locale + "[\(i)]: " + (Intent.detect(row)?.rawValue ?? "chat"))
            }
        }
        let ordinary = [
            "", "  ", "???", "Что посмотреть в Медине?", "Мне нужен отель с завтраком",
            "Какой завтрак у меня в отеле?", "Расписание завтраков в отеле",
            "Сравни отели с поддержкой на русском", "Сколько стоит пакет с визой?",
            "Book a hotel with my tickets", "Book my flight tomorrow", "My friend’s schedule tomorrow",
            "I have a Visa card", "What flights leave tomorrow?", "What’s the weather today?",
            "Viza bilan paket narxi?", "Виза билан пакет нархи?", "هل السعر شامل التأشيرة؟",
            "Vize dahil paket fiyatı", "Harga paket termasuk visa", "Harga pakej termasuk visa"
        ]
        precondition(Intent.detect("Подбери TAS JED 2027-01-03 2027-01-10") == nil)
        precondition(Intent.detect("2027-01-03 4242 4242 4242 4242") == .privateInput)
        for (i, row) in ordinary.enumerated() where Intent.detect(row) != nil {
            mismatches.append("ordinary[\(i)]: " + (Intent.detect(row)?.rawValue ?? "chat"))
        }
        let mixed:[(String,Intent?)] = [
            ("Что с рейсом завтра по моей поездке?", .tomorrow),
            ("В мою поездку входит трансфер сегодня?", .today),
            ("Show my booking itinerary tomorrow", .tomorrow),
            ("My booking schedule today", .today), ("Оператор", .care), ("Live agent", .care),
            ("Измени мой трансфер завтра", nil), ("Отмени мою поездку", nil),
            ("Cancel my booking", nil), ("Reschedule my flight tomorrow", nil),
            ("My wife’s schedule today", nil), ("Расписание у моей мамы завтра", nil),
            ("Сколько стоит мой трансфер завтра?", nil), ("Мои планы на завтра", .tomorrow)
        ]
        for (i,row) in mixed.enumerated() where Intent.detect(row.0) != row.1 { mismatches.append("mixed[\(i)]") }
        print("Checked \(mixed.count) overlaps between trip info, support, changes and third parties")
        let privateExamples = [
            "Открой документы IUM-2099-ABCDEFG", "my booking AA1234567", "Мой паспорт 1234567",
            "My flight passport 123456", "Contact support OTP: 12345", "CVV 123",
            "１２３４ ５６７８ ９０１２ ３４５６", "رحلتي ١٢٣٤٥٦٧٨٩٠١٢٣٤٥٦",
            "Bearer " + String(repeating: "x", count: 24),
            "sk-" + String(repeating: "x", count: 22)
        ]
        for (i, row) in privateExamples.enumerated() where Intent.detect(row) != .privateInput {
            mismatches.append("private[\(i)]")
        }
        precondition(Intent.detect(String(repeating:"x",count:6000) + " my booking") == nil)
        if !mismatches.isEmpty {
            print("FAIL route regressions: " + mismatches.joined(separator:", "))
            exit(1)
        }
        print("PASS Swift intent routes • \(expected.count * cases.count) across 8 languages, \(ordinary.count) ordinary cases, \(privateExamples.count) private input cases")
    }

    static func runEditor() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var prefs = Prefs()
        precondition(!prefs.enabled && prefs.editor(nil).origin.isEmpty && !prefs.editor(nil).direct)
        prefs.mute("stamp-1",now:now)
        precondition(prefs.hidden("stamp-1",now:now))
        precondition(prefs.hidden("stamp-1",now:now.addingTimeInterval(3599.9)))
        precondition(!prefs.hidden("stamp-1",now:now.addingTimeInterval(3600)))
        precondition(!prefs.hidden("stamp-1",now:now.addingTimeInterval(-100)))
        precondition(!prefs.hidden("stamp-2",now:now) && !prefs.hidden("",now:now))
        prefs.resume()
        precondition(!prefs.hidden("stamp-1",now:now) && prefs.until == nil)
        prefs.enabled = true
        prefs.origin = "TAS"
        prefs.direct = true
        prefs.minimumStars = 5
        let fresh = prefs.editor(nil)
        precondition(fresh.origin == "TAS" && fresh.direct && fresh.minStars == 5 && fresh.budget.isEmpty)
        let existing = #"{"revision":2,"draftId":"00000000-0000-4000-8000-000000000004","origin":"SKD","route":"madinahFirst","start":"2028-02-28","end":"2028-03-04","adults":2,"children":1,"rooms":2,"direct":false,"budgetUsd":2400,"minStars":3,"train":true,"medinaNights":2}"#
        let fields = try JSONDecoder().decode(AIJourneyFields.self,from:Data(existing.utf8))
        precondition(fields.valid)
        let edited = prefs.editor(fields)
        precondition(edited.origin == "SKD" && edited.minStars == 3 && !edited.direct)
        precondition(edited.budget == "2400" && edited.adults == 2 && edited.children == 1 && edited.rooms == 2)
        precondition(edited.train && edited.medinaNights == 2 && edited.route == .madinahFirst)
        precondition(edited.start.map(AIJourneyDays.day) == "2028-02-28" && edited.end.map(AIJourneyDays.day) == "2028-03-04")
        let partial = #"{"revision":3,"draftId":"00000000-0000-4000-8000-000000000004"}"#
        let prior = try JSONDecoder().decode(AIJourneyFields.self,from:Data(partial.utf8))
        let unchanged = prefs.editor(prior)
        precondition(unchanged.origin.isEmpty && !unchanged.direct && unchanged.minStars == nil)
        prefs.minimumStars = 6
        prefs.origin = "XXX"
        precondition(prefs.editor(nil).minStars == nil && prefs.editor(nil).origin.isEmpty)
        print("PASS one-hour dismissal, changed facts, clock rollback, resume, prefill only for new drafts, prior and partial editors")
    }

    static func runCalendarAndCopy() throws {
        func date(_ text: String) -> Date { ISO8601DateFormatter().date(from:text)! }
        let now = date("2028-02-28T20:59:59Z")
        let next = now.addingTimeInterval(1)
        precondition(Policy.day(now) == "2028-02-28" && Policy.day(now,next:true) == "2028-02-29")
        precondition(Policy.clock(now) == "23:59" && Policy.clock(next) == "00:00")
        precondition(Policy.day(next) == "2028-02-29" && Policy.day(next,next:true) == "2028-03-01")
        precondition(Policy.day(date("2028-12-31T21:00:00Z")) == "2029-01-01")
        func row(_ id: String, _ day: String, _ time: String?, _ state: String?) -> BookingItineraryItem {
            .init(id:id,bookingID:"synthetic",dateLocal:day,sortOrder:0,title:"Agenda",subtitle:"",
                  icon:"car",location:"JED",notes:"",createdAt:"",updatedAt:"",
                  timeLocal:time,endTimeLocal:nil,kind:"transfer",executionState:state)
        }
        let today = Policy.day(now), tomorrow = Policy.day(next)
        let old = row("past",today,"23:57","confirmed")
        let midnight = row("midnight",tomorrow,"00:00","planned")
        let later = row("later",tomorrow,"01:00","confirmed")
        let rows = [later,row("none",today,nil,"planned"),old,row("removed",today,"23:59","cancelled"),
                    row("unknown",today,"23:59",nil),midnight,row("running",today,"23:59","in_progress")]
        func snapshot(_ phase:IumrahJourneyPhase = .travel, _ items:[BookingItineraryItem] = [],
                      end:String = "2028-03-02", online:Bool = true, schedule:Bool = true) -> TripFeed07Snapshot {
            let p = TripFeed07Policy.Programme(observedAt:now,online:schedule,items:items)
            return TripFeed07Policy.snapshot(source:.journey,id:"synthetic",number:7,phase:phase,
                startDate:today,endDate:end,observedAt:now,deadline:now.addingTimeInterval(600),
                online:online,programme:p,now:now)!
        }
        for (phase, expected) in [(IumrahJourneyPhase.verification,Policy.Reason.verification),
                                  (.payment,.payment),(.preparation,.preparation),(.ready,.ready)] {
            precondition(Policy.suggestion(snapshot(phase),now:now) == expected)
            precondition(Policy.suggestion(snapshot(phase,online:false),now:now) == nil)
        }
        let value = snapshot(.travel,rows)
        let ordered = Policy.events(value,day:tomorrow)
        precondition(ordered.map(\.id) == ["midnight","later"])
        let hint = Policy.Reason.event(ordered[0])
        precondition(Policy.suggestion(value,now:now) == hint)
        precondition(Policy.suggestion(value,now:next) == hint)
        precondition(Policy.suggestion(value,now:next.addingTimeInterval(60)) == .event(ordered[1]))
        precondition(Policy.suggestion(value,now:value.validUntil) == nil)
        precondition(Policy.suggestion(snapshot(.travel,rows,online:false),now:now) == nil)
        precondition(Policy.suggestion(snapshot(.travel,rows,schedule:false),now:now) == nil)
        precondition(Policy.suggestion(snapshot(.completed),now:now) == nil)
        precondition(Policy.suggestion(snapshot(.travel,[old]),now:now) == nil)
        precondition(Policy.suggestion(snapshot(.travel,[old],end:today),now:now) == .returnDay)
        precondition(Policy.suggestion(snapshot(.travel,[old],end:today),now:next) == nil)
        precondition(hint.stamp != Policy.Reason.event(ordered[1]).stamp)
        print("PASS Gregorian Asia/Riyadh midnight, leap day, new year, lifecycle, schedule ordering, stale, offline, unconfirmed, cancelled and return-day eligibility")
        for lang in AppSettingsStore.Language.allCases {
            let entry = IumrahAICopy(language: lang)
            precondition(CompanionIntent07.detect(entry.startLocal09) == .overview)
            precondition(CompanionIntent07.detect(entry.startPrompt09) == nil)
            let copy = CompanionCopy07(language:lang)
            let all = [__COPY__]
            precondition(all.allSatisfy { !$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty })
            precondition(copy.today != copy.tomorrow && copy.planned != copy.confirmed)
            precondition(copy.state("planned") == copy.planned && copy.state("confirmed") == copy.confirmed)
            precondition(copy.state("in_progress") == copy.happening && copy.state(nil) == copy.unknown)
            precondition(copy.state("invalid") == copy.unknown)
            precondition(copy.title(hint, at:now) == [copy.tomorrow,"00:00",copy.planned].joined(separator:" · "))
            precondition(copy.title(hint, at:next) == [copy.today,"00:00",copy.planned].joined(separator:" · "))
            precondition(copy.title(.ready,at:now) == copy.reviewFiles && copy.title(.payment,at:now) == copy.reviewPayment)
        }
        print("PASS 8 booking shortcuts stay local, 8 family prompts stay editable for the model")
        print("PASS __ROWS__ companion strings × 8 languages with actual Swift copy resolver and day labels")
    }

    static func main() throws {
        try runEditor()
        try runCalendarAndCopy()
        runIntentChecks()
    }
}
"""
with TemporaryDirectory() as temp:
    root = Path(temp)
    (root/"Source.swift").write_text("import Foundation\nenum AppSettingsStore { enum Language: String, CaseIterable {\n" +
                                    language + "}}\nenum IumrahNavigationCopy {\n" + resolver + "}\n" + item + "\n")
    (root/"Checks.swift").write_text(checks.replace("__COPY__",",".join("copy."+n for n,_ in strings))
                                          .replace("__ROWS__",str(len(strings))))
    binary = root/"companion"
    files = [src/"Core/IumrahJourneyState.swift", chat/"IumrahAIJourney.swift",chat/"IumrahAIProtocol.swift",
             src/"Intelligence/Catalog/IumrahAIHotel.swift",folder/"TripFeed07Policy.swift",
             folder/"CompanionPolicy07.swift",folder/"CompanionCopy07.swift",folder/"Knowledge07Topic.swift",chat/"IumrahAICopy.swift"]
    subprocess.run(["swiftc","-D","IUMRAH_AI_PILOT","-swift-version","5","-warnings-as-errors",*files,
                    *root.glob("*.swift"),"-o",binary],check=True)
    subprocess.run([binary],check=True,timeout=25,env={**os.environ,"TZ":"Pacific/Honolulu"})
