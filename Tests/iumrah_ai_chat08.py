"""Run the production store, codecs and playback text splitter with controlled I/O."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

tests = Path(__file__).resolve().parent
src = tests.parent / "Sources/Intelligence"
chat = src / "Chat"
storage = (tests / "iumrah_ai_store_smoke.py").read_text().split("support=r'''", 1)[1].split("actor IumrahAIConnection {", 1)[0]
store = (chat / "IumrahAIStore.swift").read_text()
harness = r'''
extension IumrahAIStore {
    // Inject expiry after the user's gesture but before its cancel operation.
    func expireDuringGesture() { grant = AIGrant(token:grant!.token, expiresAt:1) }
}
actor IumrahAIConnection {
    static let shared = IumrahAIConnection()
    private var blocked: CheckedContinuation<Void, Never>?
    private(set) var requests = [AITurnRequest]()
    var waiting: Bool { blocked != nil }
    func release() {
        let continuation = blocked!
        blocked = nil
        continuation.resume()
    }
    func pair(code: String) async throws -> AIGrant {
        AIGrant(token: String(repeating: "v", count: 43), expiresAt: Int(Date().timeIntervalSince1970) + 600)
    }
    func end(_ grant: AIGrant, run: String? = nil) async {}
    func status(_ grant: AIGrant) async throws -> Bool { true }
    func selectTrip(_ input: AIChoiceRequest, grant: AIGrant) async throws -> AIChoiceReceipt { fatalError() }
    func stream(_ input: AITurnRequest, grant: AIGrant,
                receive: @escaping @MainActor @Sendable (AIWireEvent) -> Void) async throws {
        requests.append(input)
        let q = input.messages.last?.text
        if q == "blocked" { throw AIFailure("private_input") }
        if let city = input.city {
            await receive(AIWireEvent(v:1,runId:input.runId,seq:2,type:"search",text:nil,code:nil,hotels:nil))
            await receive(AIWireEvent(v:1,runId:input.runId,seq:3,type:"hotels",text:nil,code:nil,hotels:[]))
            await withCheckedContinuation { blocked = $0 }
            if city == "Madinah" { throw AIFailure("timeout") }
            return
        }
        let text = q == "voice" ? "~~~\nsecret()\n~~~\n**Путь** [сюда](https://example.invalid/hidden). Дальше!" : "text"
        await receive(AIWireEvent(v:1,runId:input.runId,seq:2,type:"delta",text:text,code:nil,hotels:nil))
    }
}
@main struct ChatTests {
    @MainActor static func idle(_ store:IumrahAIStore) async {
        while store.connecting || store.restoring || store.generatingDialogID != nil { await Task.yield() }
    }
    @MainActor static func main() async throws {
        let decoder = JSONDecoder(), encoder = JSONEncoder()
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        var count = 0
        for line in data.split(separator:10) {
            let event = try decoder.decode(AIWireEvent.self, from: line)
            var object = try JSONSerialization.jsonObject(with: line) as! [String:Any]
            for key in ["bookingID", "confirmed", "destination", "debug", "code"] {
                object[key] = NSNull()
                let raw = try JSONSerialization.data(withJSONObject: object)
                precondition((try? decoder.decode(AIWireEvent.self, from: raw)) == nil, event.type)
                object[key] = nil
                count += 1
            }
        }
        precondition(count == 25)
        var cursor = AIStreamCursor("r")
        try cursor.consume(AIWireEvent(v:1,runId:"r",seq:1,type:"start",text:nil,code:nil,hotels:nil))
        let ctrl = AIWireEvent(v:1,runId:"r",seq:2,type:"delta",text:"A\u{0}B",code:nil,hotels:nil)
        do { try cursor.consume(ctrl); fatalError("Control character") } catch {}
        let failure = AIWireEvent(v:1,runId:"r",seq:2,type:"error",text:nil,code:"internal debug details",hotels:nil)
        do { try cursor.consume(failure); fatalError("Wire error") } catch let e as AIFailure {
            precondition(e.code == "unavailable")
        }
        print("PASS 25 mixed-frame rejections, control codes and unknown error redaction")
        let disk = IumrahAIStorage(), store = IumrahAIStore(storage: disk), gate = IumrahAIConnection.shared
        store.pair("demo")
        await idle(store)
        store.setHistoryEnabled(true)
        let chat = store.dialog.id
        store.draft = "first"
        store.send(locale:"ru")
        await idle(store)
        store.regenerate(locale:"ru")
        await idle(store)
        let previous = store.dialog.turns.last!
        precondition(previous.variantCount == 2 && previous.variantIndex == 1)
        for (city, cancel) in [("Makkah", true), ("Madinah", false), ("Makkah", false)] {
            store.send(locale:"ru", city:city, label:city)
            while await !gate.waiting { await Task.yield() }
            let turn = store.dialog.turns.last!.id
            store.selectVariant(0, for: previous.id)
            precondition(store.dialog.turns.first!.variantIndex == 1)
            store.newDialog()
            let archived = try decoder.decode(AIHistory.self, from: disk.file!)
            let t = archived.dialogs.first(where: { $0.id == chat })!.turns.last!
            precondition(t.id == turn && t.error == "incomplete" && t.hotels == nil)
            store.selectDialog(chat)
            precondition(store.dialog.turns.last!.hotels == nil)
            if cancel { store.stop() }
            await gate.release()
            await idle(store)
            let response = store.dialog.turns.last!
            if cancel { precondition(response.error == "cancelled" && response.hotels == nil) }
            else if city == "Madinah" { precondition(response.error == "timeout" && response.hotels == nil) }
            else { precondition(response.complete && response.hotels?.isEmpty == true) }
        }
        store.selectVariant(0, for:previous.id)
        precondition(store.dialog.turns.first!.variantIndex == 0)
        let legacy = Data(#"{"id":"old","question":"Q","text":"","hotels":[],"complete":false}"#.utf8)
        let restored = try decoder.decode(AIAnswer.self, from:legacy)
        precondition(restored.error == "incomplete" && restored.hotels == nil)
        print("PASS current branch frozen during reply, no usable catalogue before success, stop/timeout/relaunch and confirmed empty result")
        store.draft = "blocked"
        store.send(locale:"ru")
        await idle(store)
        let before = await gate.requests.count
        store.retry(locale:"ru")
        await idle(store)
        let after = await gate.requests.count
        precondition(after == before && store.dialog.turns.last!.error == "private_input")
        store.newDialog()
        let id = store.dialog.id
        let voice = store.askByVoice("voice",locale:"ru",chat:id,providerRevision:7)!
        await idle(store)
        var phrases = VoicePhrases06()
        let source = store.dialog.turns.last!.text
        precondition(source.contains("secret") && store.dialog.turns.last!.contextText.isEmpty)
        let one = phrases.next(source, complete:true)!
        let two = phrases.next(source, complete:true)!
        func play(_ end:Int,_ words:String) { store.playedVoice(chat:id, turn:voice, variant:0, through:end, spoken:words) }
        play(source.utf8.count+1,"late")
        play(0,"early")
        precondition(store.dialog.turns.last!.contextText.isEmpty)
        play(one.end,one.spoken)
        play(one.end,"duplicate")
        let part = store.dialog.turns.last!
        precondition(part.contextText == "Путь сюда." && part.text == source)
        var object = try JSONSerialization.jsonObject(with: encoder.encode(part)) as! [String:Any]
        var variants = object["replies"] as! [[String:Any]]
        variants[0]["spokenContext"] = nil
        object["replies"] = variants
        let old = try decoder.decode(AIAnswer.self, from: JSONSerialization.data(withJSONObject: object))
        precondition(old.text == source && old.contextText.isEmpty)
        play(two.end,two.spoken)
        store.persist()
        let archive = try decoder.decode(AIHistory.self, from:disk.file!)
        let saved = archive.dialogs[archive.selectedIndex].turns.last!
        precondition(saved.text == source && saved.contextText == "Путь сюда. Дальше!")
        store.draft = "next"
        store.send(locale:"ru")
        await idle(store)
        let sent = await gate.requests.last!
        precondition(sent.messages.map(\.text) == ["voice", "Путь сюда. Дальше!", "next"])
        print("PASS private-input retry blocked and spoken context excludes unplayed Markdown, duplicate callbacks and legacy byte offsets")
        store.send(locale:"ru",city:"Makkah",label:"Мекка")
        while await !gate.waiting { await Task.yield() }
        store.expireDuringGesture()
        store.deleteDialog(id)
        await gate.release()
        precondition(!store.paired && store.generatingDialogID == nil && store.dialogs.count == 1)
        precondition(store.dialog.turns.isEmpty && disk.file == nil && disk.grant == nil)
        print("PASS expired grant while deleting a streaming dialog invalidates old archive indices")
    }
}
'''
with TemporaryDirectory() as folder:
    tmp = Path(folder)
    test = tmp / "Store.swift"
    test.write_text(store.replace("import SwiftUI", storage) + harness)
    binary = tmp / "chat08"
    subprocess.run(["swiftc", "-swift-version", "5", "-D", "IUMRAH_AI_PILOT",
        "-warnings-as-errors", "-parse-as-library", chat/"IumrahAIJourney.swift",
        chat/"IumrahAIProtocol.swift", chat/"IumrahAIMarkdownDocument.swift",
        src/"Voice/VoicePhrases06.swift", src/"Catalog/IumrahAIHotel.swift", test,
        "-o", binary], check=True, timeout=180)
    subprocess.run([binary, tests/"iumrah_ai_stream.ndjson"], check=True, timeout=25)
