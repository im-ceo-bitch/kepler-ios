"""Independent Linux Swift checks of the native value types. No SwiftUI or network."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import sys

tests = Path(__file__).resolve().parent
src = (Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else tests.parent) / "Sources/iumrah AI"
chat = src / "Chat"
store = (chat / "IumrahAIStore.swift").read_text()
values = store.split("@MainActor\nfinal class IumrahAIStore:",1)[0].replace("import SwiftUI","import Foundation") + "\n#endif\n"
probe = r'''
@main struct ConversationEvidence {
    static func main() throws {
        var failures = 0
        func check(_ passed: Bool, _ name: String) {
            print(passed ? "PASS" : "FAIL", name)
            if !passed { failures += 1 }
        }
        let data = try Data(contentsOf: URL(fileURLWithPath:CommandLine.arguments[1]))
        let result = try JSONDecoder().decode(AIWireEvent.self,from:data.split(separator:10)[2]).travel!
        precondition(result.rich != nil && result.offers.count == 2)
        var history = AIHistory()
        let id = history.selectedID
        for i in 0..<101 {
            var turn = AIAnswer(id:String(i),question:"Сравните отели \(i)",city:nil)
            turn.append("Описание \(i) " + String(repeating:"اختبار ",count:30))
            if i < 12 { turn.presentJourney(result) }
            if i == 12 {
                let sample = #"{"id":"hotel","name":"Hotel","city":"Makkah","stars":4}"#
                turn.present([try JSONDecoder().decode(IumrahAIHotel.self,from:Data(sample.utf8))])
            }
            if i < 100 { turn.finish(nil) }
            history.dialogs[0].turns.append(turn)
        }
        history.dialogs[0].readingID = "37"
        history.dialogs[0].draft = "Оставьте даты прежними"
        let encoded = try JSONEncoder().encode(history)
        let restored = try? JSONDecoder().decode(AIHistory.self,from:encoded)
        let chat = restored?.dialogs.first
        let cards = chat?.turns.reduce(0) { n,v in n + (v.journey?.offers.count ?? 0) + (v.hotels?.count ?? 0) }
        check(history.hasCapacity && restored?.selectedID == id && chat?.turns.count == 101 &&
            chat?.readingID == "37" && chat?.draft == history.dialogs[0].draft &&
            chat?.turns.last?.error == "incomplete" && cards == 25,
            "02.08: codec, 200 messages + active turn, 25 cards, bookmark, draft, interrupted answer")
        var turn = AIAnswer(id:"old",question:"Ещё",city:nil)
        turn.append("Прерванный текст")
        turn.finish("timeout")
        turn.retry()
        turn.append("Ответ")
        turn.finish(nil)
        let retried = turn.variantCount == 2 && turn.complete && turn.text == "Ответ"
        turn.select(0)
        check(retried && turn.error == "timeout" && turn.text == "Прерванный текст",
              "02.03: retain the interrupted text as an earlier variant without adding a new question")
        var reader = AIReadingPolicy(readingID:"37")
        _ = reader.open()
        reader.visible("37")
        reader.visible("38")
        check(reader.bookmark == "37", "02.01: ignore a different top row after a passive reflow")
        reader.began()
        reader.visible("38")
        _ = reader.ended()
        check(reader.bookmark == "38", "02.01: user scrolling still updates the bookmark")
        if failures != 0 { exit(1) }
    }
}
'''
with TemporaryDirectory() as folder:
    main = Path(folder)/"Chat.swift"
    main.write_text(values + probe)
    exe = Path(folder)/"iOSChatAudit"
    subprocess.run(["swiftc","-swift-version","5","-D","IUMRAH_AI_PILOT","-parse-as-library",
        "-warnings-as-errors", main, chat/"IumrahAIReading.swift", chat/"IumrahAIJourney.swift",
        chat/"IumrahAIProtocol.swift",src/"Catalog/IumrahAIHotel.swift","-o",exe], check=True,timeout=180)
    sys.exit(subprocess.run([exe, tests/"iumrah_ai_rich.ndjson"],timeout=20).returncode)
