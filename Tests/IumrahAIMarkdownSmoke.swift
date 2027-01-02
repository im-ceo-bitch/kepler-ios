#if IUMRAH_AI_PILOT
import Foundation

@main enum IumrahAIMarkdownSmoke {
    typealias Doc = AIMarkdownDocument

    static func read(_ text: String, complete: Bool = true) -> Doc {
        var parser = AIMarkdownParser()
        return parser.render(text, complete: complete)
    }

    static func expect(_ condition: @autoclosure () -> Bool, line: Int = #line) {
        if !condition() { fatalError("Markdown check failed on line \(line)") }
    }

    static func main() {
        structure()
        inline()
        streaming()
        safety()
        benchmark()
        print("PASS Swift Markdown structure, copy, inert content, Unicode, streaming boundaries, limits")
    }

    static func structure() {
        let source = """
        ## Поездка в **Мекку**

        1. Проверьте паспорт
           - ещё `6 месяцев`
        2) حجز الفندق
        > Место уточните заранее.
        ---
        ```swift
          let test = "**plain**"
        ```
        """
        let rows = read(source).blocks
        expect(rows.map(\.kind) == [
            .heading(level: 2), .item(marker: "1.", depth: 0), .item(marker: "•", depth: 1),
            .item(marker: "2)", depth: 0), .quote, .divider, .code(language: "swift")
        ])
        expect(rows[1].separated && !rows[2].separated)
        expect(rows[0].spans.last?.style == .strong)
        expect(rows[2].spans.last?.style == .code)
        expect(rows[6].spans == [.init(text: "  let test = \"**plain**\"")])
        let copy = """
        Поездка в Мекку

        1. Проверьте паспорт
          • ещё 6 месяцев
        2) حجز الفندق
        › Место уточните заранее.
        ———
          let test = "**plain**"
        """
        expect(Doc.plainText(source) == copy)
        expect(Doc.plainText(source.replacingOccurrences(of: "\n", with: "\r\n")) == copy)
        expect(Doc.plainText(source.replacingOccurrences(of: "\n", with: "\r")) == copy)
        expect(Doc.plainText("###FAQ\n2.5 km\n-200 USD\nHY_335\n2030-04-01\n2 * 3") ==
               "###FAQ\n2.5 km\n-200 USD\nHY_335\n2030-04-01\n2 * 3")
        expect(read("\n \t\r\n").blocks.isEmpty)
        expect(read("١١. في المدينة").blocks.first?.kind == .item(marker: "١١.", depth: 0))
        expect(read("~~~json\n{}\n~~~").blocks.first?.kind == .code(language: "json"))
        expect(Doc.plainText("````\n```\n  *list*\n\n````") == "```\n  *list*\n")
        expect(Doc.plainText("```swift\n  let a = 1\n``` extra") == "  let a = 1\n``` extra")
    }

    static func inline() {
        expect(read("**bold** + _italic_ / ~~old~~").blocks.first?.spans == [
            .init(text: "bold", style: .strong), .init(text: " + "),
            .init(text: "italic", style: .emphasis), .init(text: " / "),
            .init(text: "old", style: .strike)
        ])
        expect(read("**bold *and italic***").blocks.first?.spans == [
            .init(text: "bold ", style: .strong), .init(text: "and italic", style: [.strong, .emphasis])
        ])
        expect(read("***كل شيء***").blocks.first?.spans == [.init(text: "كل شيء", style: [.strong, .emphasis])])
        expect(Doc.plainText("__План__ 2 * 3 + A_B_C 5% #١") == "План 2 * 3 + A_B_C 5% #١")
        let amounts = "HY_335_12 • KE_02_R • 1_500_000 UZS • 2*3*4 • ٣*٥*٧"
        expect(Doc.plainText(amounts) == amounts)
        expect(read("_٥_ **2*3*4**").blocks.first?.spans == [
            .init(text: "٥", style: .emphasis), .init(text: " "), .init(text: "2*3*4", style: .strong)
        ])
        expect(Doc.plainText(#"\*a\* \\ \_b\_ C:\travel"#) == #"*a* \ _b_ C:\travel"#)
        expect(Doc.plainText("``one ` two`` and `三`") == "one ` two and 三")
        expect(Doc.plainText("🧑🏽‍🦽 **عُمْرَة** 👨‍👩‍👧‍👦 e\u{301}") == "🧑🏽‍🦽 عُمْرَة 👨‍👩‍👧‍👦 e\u{301}")
    }

    static func streaming() {
        for tail in ["#", "##", "1.", "-", "*", "**", "***", "`", "``", "```json", "> "] {
            expect(read(tail, complete: false).blocks.isEmpty)
        }
        expect(read("**Мек", complete: false).blocks.first?.spans == [.init(text: "Мек", style: .strong)])
        expect(read("**Мек*", complete: false).blocks.first?.plain == "Мек")
        expect(read("~~price~", complete: false).blocks.first?.plain == "price")
        expect(read("`code", complete: false).blocks.first?.spans == [.init(text: "code", style: .code)])
        expect(read("```\nline\n``", complete: false).blocks.first?.plain == "line")
        expect(Doc.plainText("**Мек*") == "**Мек*")
        expect(Doc.plainText("[text](unfinished") == "[text](unfinished")
        expect(Doc.plainText("`code") == "`code")
        expect(Doc.plainText("```\n  let a = 1") == "  let a = 1")
        expect(read("**Мек\n*Далее", complete: false).blocks.first?.plain == "**Мек")
        let source = "# День 1\r\n\r\n- **أهلا** 🏨\r\n> _Yo‘l_\n[**Здесь**](https://x.org/a(b))\n```c++\n**literal**\n```\n尾"
        var parser = AIMarkdownParser()
        var growing = ""
        var first: Doc.Block?
        for scalar in source.unicodeScalars {
            growing.unicodeScalars.append(scalar)
            let step = parser.render(growing, complete: false)
            expect(step == read(growing, complete: false))
            expect(Set(step.blocks.map(\.id)).count == step.blocks.count)
            if let first { expect(step.blocks.first == first) }
            if growing.hasSuffix("\n") && first == nil { first = step.blocks.first }
        }
        expect(parser.render(source, complete: true) == read(source))
        expect(parser.render("new **answer**\n\n123", complete: true) == read("new **answer**\n\n123"))
        expect(parser.render("", complete: false).blocks.isEmpty)
        expect(parser.render("**stopped", complete: false).blocks.first?.plain == "stopped")
        expect(parser.render("**stopped", complete: true).blocks.first?.plain == "**stopped")
    }

    static func safety() {
        let links = "[**Сайт**](https://example.invalid/a(b)) • ![photo](data:image/jpeg;base64,xyz) [test](app://reset)"
        expect(Doc.plainText(links) == "Сайт • photo test")
        expect(read(links).blocks.first?.spans.first?.style == .strong)
        expect(read("Фото [тут](javascript:bad(", complete: false).blocks.first?.plain == "Фото тут")
        expect(Doc.plainText("`[literal](file:///tmp)`") == "[literal](file:///tmp)")
        let html = #"<script>alert("hi")</script><img src="https://example.invalid/page">"#
        expect(Doc.plainText(html) == html) // inert, literal characters
        expect(read("```<script>\nOK\n```").blocks.first?.kind == .code(language: nil))
        let tinyLines = String(repeating: "x\n", count: 31_999) + "y"
        expect(read(tinyLines).blocks.count <= 385)
        expect(Doc.plainText(tinyLines) == tinyLines)
        for sample in ["[*", "_a*", "[x](\\", "``a", "~~~~", "**a** ", "]("] {
            let stress = String(repeating: sample, count: 64_000 / sample.utf8.count)
            expect(read(stress).blocks.allSatisfy { $0.spans.count <= 256 })
        }
    }

    static func benchmark() {
        let line = "- **Гостиница в Медине** — пешком до мечети, уточните стоимость и даты. 🏨 _Семейный номер_ на `3 человека`. تفاصيل الفندق\n"
        let text = String(repeating: line, count: 64_000 / line.utf8.count)
        var parser = AIMarkdownParser()
        var result = Doc(blocks: [])
        let bytes = Array(text.utf8)
        let before = DispatchTime.now().uptimeNanoseconds
        let expected = read(text)
        let once = DispatchTime.now().uptimeNanoseconds
        var updates = 0
        for n in stride(from: 127, through: bytes.count, by: 127) {
            var end = n
            while end < bytes.count && bytes[end] & 0xC0 == 0x80 { end += 1 }
            let input = String(decoding: bytes[..<end], as: UTF8.self)
            result = parser.render(input, complete: false)
            updates += 1
        }
        result = parser.render(text, complete: true)
        let done = DispatchTime.now().uptimeNanoseconds
        expect(result == expected)
        print("Swift parser \(bytes.count) bytes / \(result.blocks.count) blocks",
              "cold \((once-before)/1000) µs, \(updates+1) streaming snapshots \((done-once)/1000) µs total")
    }
}
#endif
