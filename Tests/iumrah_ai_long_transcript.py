"""Release Swift CPU checks for the real archive value types and Markdown parser.
No SwiftUI, network, Keychain or file encryption. Timings are informational only.
"""
from pathlib import Path
import subprocess
import tempfile

intelligence = Path(__file__).resolve().parents[1] / "Sources" / "Intelligence"
chat = intelligence / "Chat"
store = (chat / "IumrahAIStore.swift").read_text()
values, marker, _ = store.partition("@MainActor\nfinal class IumrahAIStore:")
assert marker and values.startswith("#if IUMRAH_AI_PILOT\nimport SwiftUI\n")
values = values.replace("import SwiftUI", "import Foundation") + "\n#endif\n"

# Compile the probe in the same file so that only the store's own fileprivate
# mutations produce replies and scores. No reimplementation of the parser/codec.
probe = r'''
@main enum LongTranscript {
    static let icon = "🧑🏽‍🦽👨‍👩‍👧‍👦e\u{301}"
    static let headline = "المدينة المنوّرة"
    static let note = "[путь](javascript:probe(9)) ![صورة](data:image/png;base64,AA) [ок](app://reset) [map](https://example.invalid/a(b))"
    static let longLine = String(repeating:"عُمْرَة \(icon) **Медина** ", count:28)
    static let rhs = String(repeating:"\u{301}",count:480)
    static let hotel = try! JSONDecoder().decode(IumrahAIHotel.self,
        from:Data(#"{"city":"Madinah","id":"demo","name":"Hotel","stars":4,"coverPath":"/api/catalog/hotels/demo/images/sample"}"#.utf8))
    static func answer(_ n: Int, full: Bool) -> AIAnswer {
        var q = AIAnswer(id:"turn-\(n)",question:"\(n) Сравните варианты в \(headline) \(icon)",city:nil)
        if n.isMultiple(of:7) {
            q.append("Previous \(n)")
            q.finish(nil)
            q.rate(false)
            q.beginAlternative()
        }
        let lines = [
            "## \(headline) **\(n)**",
            "",
            "١. عُمْرَة \(icon)",
            "  - **Мекка** и _Медина_",
            "> ~~Старая~~ версия",
            note,
            "---",
            "~~~js",
            "const sample = '<script>literal</script>';",
            "~~~",
            "Строка e\(rhs) \(icon)",
            full ? Array(repeating:longLine, count:24).joined(separator:"\n") : "коротко",
            "Точный итог \(n)"
        ]
        let source = lines.joined(separator: n.isMultiple(of:2) ? "\r\n" : "\n")
        precondition(source.utf8.count <= 64000)
        q.append(source)
        q.present([hotel])
        q.finish(nil)
        q.rate(n.isMultiple(of:2))
        return q
    }
    static func fixture() -> AIHistory {
        var h = AIHistory()
        var dialogs:[AIDialog] = []
        for d in 0..<20 {
            var chat = AIDialog()
            chat.draft = "Черновик \(d) \(headline) \(icon)"
            if d == 1 { chat.draft = String(repeating:"🕌",count:8192) }
            let count = d == 0 ? 60 : 3
            chat.turns = (0..<count).map { answer(100*d+$0, full:d == 0) }
            chat.readingID = d == 19 ? nil : chat.turns[d == 0 ? 36 : d%3].id
            dialogs.append(chat)
        }
        h.dialogs = dialogs
        h.selectedID = dialogs[12].id
        precondition(h.hasCapacity && h.selectedIndex == 12)
        return h
    }
    static func roundTrip(_ source: AIHistory, _ result: AIHistory) {
        precondition(result.dialogs.count == 20 && result.selectedID == source.selectedID)
        precondition(result.dialogs[0].turns.count == 60 && result.dialogs[1].draft.utf8.count == 32768)
        precondition(Set(result.dialogs.map(\.draft)).count == 20)
        for (old,new) in zip(source.dialogs,result.dialogs) {
            precondition(new.id == old.id && new.updatedAt == old.updatedAt && new.title == old.title)
            precondition(new.readingID == old.readingID && new.draft.utf8.elementsEqual(old.draft.utf8))
            precondition(new.turns == old.turns)
            for (a,b) in zip(old.turns,new.turns) {
                precondition(a.text.utf8.elementsEqual(b.text.utf8) && b.complete && b.error == nil)
                precondition(b.hotels == [hotel])
            }
        }
        var q = result.dialogs[0].turns[0]
        precondition(q.variantIndex == 1 && q.feedback == true)
        q.select(0)
        precondition(q.text == "Previous 0" && q.feedback == false)
    }
    static func corruption(_ data: Data) throws {
        let decoder = JSONDecoder()
        func rejects(_ raw: Data) {
            precondition((try? decoder.decode(AIHistory.self,from:raw)) == nil)
        }
        rejects(data.prefix(data.count/2))
        let valid = #"{"id":"t","question":"q","replies":[{"text":"x","complete":true}],"variantIndex":0}"#
        func archive(_ turn: String, bookmark: String = "t") -> Data {
            Data("""
            {"version":2,"selectedID":"d","dialogs":[{"id":"d","draft":"ok","readingID":"\(bookmark)","turns":[\(turn)]}]}
            """.utf8)
        }
        rejects(archive(valid+","+valid))
        rejects(archive(valid.replacingOccurrences(of:"Index\":0",with:"Index\":1")))
        rejects(Data(#"{"version":3,"selectedID":"d","dialogs":[]}"#.utf8))
        rejects(Data(#"{"version":2,"selectedID":"x","dialogs":[{"id":"d","draft":"","turns":[]}]}"#.utf8))
        let dangling = try decoder.decode(AIHistory.self,from:archive(valid,bookmark:"other-dialog"))
        precondition(dangling.dialogs.first?.readingID == nil && dangling.dialogs.first?.draft == "ok")
        let unsafe = #"{"id":"t","question":"q","complete":true,"text":"ok","hotels":[{"id":"../bad","name":"H","city":"Makkah"}]}"#
        rejects(archive(unsafe))
        for path in ["javascript:bad()", "https://example.invalid/x", "/api/catalog/hotels/else/images/x",
                     "/api/catalog/hotels/id/images/../bad", "/api/catalog/hotels/id/images/%2F"] {
            let turn = """
            {"id":"t","question":"q","complete":true,"text":"ok","hotels":[{"id":"id","name":"H","city":"Makkah","coverPath":"\(path)"}]}
            """
            let decoded = try decoder.decode(AIHistory.self,from:archive(turn))
            let cards = decoded.dialogs[0].turns[0].hotels
            precondition(cards?.count == 1 && cards?.first?.coverPath == nil)
        }
    }
    static func boundary() throws {
        var h = AIHistory()
        let limit = 4*1024*1024, reserve = AIHistory.replyReserve
        precondition(reserve == 128*1024 && reserve >= 6000 + 64000 + 48*1024 + 4096)
        var bytes = 0, i = 0
        while bytes < limit-reserve {
            precondition(h.hasCapacity)
            if i == 60 { h.dialogs.append(AIDialog()) }
            var turn = AIAnswer(id:"id-\(i)",question:"q",city:nil)
            let length = min(64000,limit-reserve-bytes-turn.weight)
            precondition(length > 0)
            turn.append(String(repeating:"A",count:length))
            turn.finish(nil)
            bytes += turn.weight
            h.dialogs[i/60].turns.append(turn)
            i += 1
        }
        precondition(bytes == limit-reserve && h.hasCapacity)
        h.dialogs[1].turns[i-61].append("x")
        precondition(!h.hasCapacity)
        let full = try JSONDecoder().decode(AIHistory.self,from:JSONEncoder().encode(h))
        precondition(!full.hasCapacity && full.dialogs[0].turns.count == 60)
        precondition(full.dialogs[1].turns.last?.text.hasSuffix("x") == true)
        print("Budget \(limit) B, reserve \(reserve) B, accepted at \(bytes) B, next request blocked at \(bytes+1) B")
    }
    static func read(_ text: String) -> AIMarkdownDocument {
        var p = AIMarkdownParser()
        return p.render(text,complete:true)
    }
    static func validateMarkdown(_ turns: [AIAnswer]) {
        precondition(AIMarkdownDocument.plainText(note) == "путь صورة ок map")
        for (n,turn) in turns.enumerated() {
            let doc = read(turn.text), rows = doc.blocks
            precondition(rows.count <= 385 && Set(rows.map(\.id)).count == rows.count)
            precondition(rows.first?.kind == .heading(level:2))
            precondition(rows.last?.plain == "Точный итог \(n)")
            precondition(rows.contains { $0.kind == .item(marker:"١.",depth:0) && $0.plain.contains(icon) })
            precondition(rows.contains { $0.kind == .code(language:"js") && $0.plain.contains("<script>literal</script>") })
            precondition(rows.contains { $0.plain == "путь صورة ок map" })
            precondition(!rows.contains { $0.plain.contains("javascript:") || $0.plain.contains("example.invalid") })
        }
    }
    @inline(never) static func differences(_ a: [AIAnswer], _ b: [AIAnswer]) -> Int {
        var count = 0
        for (first,second) in zip(a,b) where first != second { count += 1 }
        return count
    }
    static func median(_ samples:[UInt64]) -> String {
        let sorted = samples.sorted()
        return String(format:"%.3f",Double(sorted[sorted.count/2])/1e6)
    }
    static func timed<T>(_ action: () throws -> T) rethrows -> (T,UInt64) {
        let start = DispatchTime.now().uptimeNanoseconds
        let result = try action()
        return (result,DispatchTime.now().uptimeNanoseconds-start)
    }
    static func main() throws {
        let h = fixture(), encoder = JSONEncoder(), decoder = JSONDecoder()
        let source = h.dialogs[0].turns
        let bytes = source.reduce(0) { $0 + $1.text.utf8.count }
        let data = try encoder.encode(h)
        let result = try decoder.decode(AIHistory.self,from:data)
        roundTrip(h,result)
        try corruption(data)
        try boundary()
        validateMarkdown(source)
        var encode:[UInt64] = [], decode:[UInt64] = [], parse:[UInt64] = [], compare:[UInt64] = []
        let loaded = result.dialogs[0].turns
        var changed = loaded
        changed[59].beginAlternative()
        changed[59].append("**Новый ответ**")
        changed[59].finish(nil)
        var count = 0
        for _ in 0..<5 {
            let (raw,e) = try timed { try encoder.encode(h) }
            let (copy,d) = try timed { try decoder.decode(AIHistory.self,from:raw) }
            let (blocks,p) = timed { copy.dialogs[0].turns.reduce(0) { $0 + read($1.text).blocks.count } }
            let (delta,c) = timed { differences(source,changed) }
            precondition(delta == 1 && blocks > 0)
            count = blocks
            encode.append(e); decode.append(d); parse.append(p); compare.append(c)
        }
        var parser = AIMarkdownParser()
        let latest = loaded[59].text
        var p = "", ticks:[UInt64] = []
        var chunks = 0
        for scalar in latest.unicodeScalars {
            p.unicodeScalars.append(scalar)
            if p.utf8.count >= (chunks+1)*256 {
                let (snapshot,t) = timed { parser.render(p,complete:false) }
                precondition(!snapshot.blocks.isEmpty)
                chunks += 1
                ticks.append(t)
            }
        }
        precondition(parser.render(latest,complete:true) == read(latest))
        precondition(parser.render(changed[59].text,complete:true) == read("**Новый ответ**"))
        precondition(parser.render(latest,complete:true) == read(latest))
        print("Host Swift -O (no UI), 20 dialogs, \(data.count) JSON B, 60-answer transcript \(bytes) UTF-8 B / \(count) blocks")
        print("Median of 5, ms: encode \(median(encode)), decode \(median(decode)), parse all 60 \(median(parse)), compare 60 with 1 change \(median(compare))")
        let p95 = ticks.sorted()[(ticks.count-1)*95/100]
        print("Latest \(latest.utf8.count) B, \(chunks) incremental parses, median \(median(ticks)) ms, p95 \(String(format:"%.3f",Double(p95)/1e6)) ms")
        print("PASS archive identity, anchors, drafts, damage, capacity, RTL, links, inert code, streaming replacement")
    }
}
'''
with tempfile.TemporaryDirectory() as tmp:
    test = Path(tmp) / "LongTranscript.swift"
    test.write_text(values + probe)
    program = Path(tmp) / "transcript"
    subprocess.run(["swiftc", "-swift-version", "5", "-parse-as-library", "-D", "IUMRAH_AI_PILOT",
                    "-O", "-warnings-as-errors", chat / "IumrahAIJourney.swift",chat / "IumrahAIProtocol.swift",
                    intelligence / "Catalog/IumrahAIHotel.swift", chat / "IumrahAIMarkdownDocument.swift",
                    test, "-o", program], check=True)
    subprocess.run([program], check=True, timeout=60)
