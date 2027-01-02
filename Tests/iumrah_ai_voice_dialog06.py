"""Exercise the production Swift coordinator and store with controllable audio & network boundaries."""
from pathlib import Path
import tempfile, subprocess
root=Path(__file__).resolve().parents[1]
src=root/'Sources/Intelligence'
chat=src/'Chat'
voice=src/'Voice'
storage=(root/'Tests/iumrah_ai_store_smoke.py').read_text().split("support=r'''",1)[1].split('actor IumrahAIConnection {',1)[0]
signal=(voice/'VoiceAudioIO06.swift').read_text().split('final class VoiceAudioIO06 {',1)[1].split('    let audio =',1)[0]
harness=storage+'''
@MainActor final class VoiceAudioIO06 {
'''+signal+r'''
    var onEvent: (@MainActor (Event)->Void)?
    var playing:[String]=[]
    var starts = 0, stops = 0, cancels = 0, listens = 0, finishes = 0
    var isLive = false
    static func available(locale:String)->Bool { locale != "none" }
    func start(locale:String) async throws { starts += 1; isLive = true }
    func stop() { stops += 1; isLive = false }
    func speak(_ text:String) throws { precondition(isLive); playing.append(text) }
    func stopSpeaking() { cancels += 1 }
    func listen() throws { precondition(isLive); listens += 1 }
    func endListening() { finishes += 1 }
    func cancelListening() {}
}

actor IumrahAIConnection {
    static let shared=IumrahAIConnection()
    var requests=[AITurnRequest]()
    var checks=0, revision=7
    func selectTrip(_ input:AIChoiceRequest,grant:AIGrant) async throws -> AIChoiceReceipt { fatalError("no implicit action") }
    func end(_ grant:AIGrant,run:String?=nil) async {}
    func pair(code:String) async throws -> AIGrant {
        AIGrant(token:String(repeating:"a",count:43),expiresAt:Int(Date().timeIntervalSince1970)+1000)
    }
    func status(_ grant:AIGrant) async throws -> Bool { true }
    func set(_ rev:Int) { revision=rev }
    func voiceAccess(_ grant:AIGrant) async throws -> Int {
        checks += 1
        if revision == -1 { try await Task.sleep(for:.milliseconds(150)) }
        guard revision > 0 else { throw AIFailure("voice_off") }
        return revision
    }
    func stream(_ input:AITurnRequest, grant:AIGrant, receive:@escaping @MainActor @Sendable (AIWireEvent)->Void) async throws {
        requests.append(input)
        if let pinned=input.voiceRevision, pinned != revision { throw AIFailure("voice_changed") }
        let question=input.messages.last!.text
        if question=="long" { try await Task.sleep(for:.seconds(5)) }
        if question=="travel" {
            let data=try Data(contentsOf: URL(fileURLWithPath:CommandLine.arguments[1]))
            struct Captured:Decodable { let trip:AIJourneyResult }
            let trip=try JSONDecoder().decode(Captured.self,from:data).trip
            await receive(AIWireEvent(v:1,runId:input.runId,seq:2,type:"travel",text:nil,code:nil,hotels:nil,travel:trip))
        }
        await receive(AIWireEvent(v:1,runId:input.runId,seq:3,type:"delta",
            text:"Первая фраза. Вторая фраза!",code:nil,hotels:nil))
    }
}

@main enum Check {
    @MainActor static func until(_ predicate:()->Bool) async throws {
        for _ in 1...500 { if predicate(){ return }; try await Task.sleep(for:.milliseconds(3)) }
        fatalError("time out")
    }
    @MainActor static func main() async throws {
        var p=VoicePhrases06()
        let phrase="**Сумма** 4 890.50 USD. Второй вариант."
        precondition(p.next("**Сумма** 4 890.",complete:false)==nil)
        let first=p.next(phrase,complete:false)!
        precondition(first.spoken=="Сумма 4 890.50 USD.")
        precondition(p.next(phrase,complete:false)==nil)
        precondition(p.next(phrase,complete:true)?.spoken=="Второй вариант.")
        var code=VoicePhrases06()
        let src="```swift\nprint(123)\n```\nПоездка в Медину."
        precondition(code.next(src,complete:true)?.spoken=="Поездка в Медину.")
        var arabic=VoicePhrases06()
        precondition(arabic.next("هل تحتاج مساعدة؟ نعم",complete:false)?.spoken=="هل تحتاج مساعدة؟")
        print("PASS sentence boundaries, decimal, markup, code fence, Arabic and UTF-8")
        let disk=IumrahAIStorage(), gate=IumrahAIConnection.shared
        let store=IumrahAIStore(storage:disk)
        store.restore()
        try await until { !store.restoring }
        store.pair("device")
        try await until { store.paired }
        let chat=store.dialog.id
        let voice=VoiceDialog06(store:store,chat:chat,language:"ru",locale:"ru-RU")
        store.draft="Мой ручной черновик"
        let io=voice.io
        voice.start(local:true,online:false)
        try await until { voice.mic }
        io.onEvent?(.transcript("Проверка",final:true))
        precondition(io.playing==["Проверка"] && store.dialog.turns.isEmpty)
        io.onEvent?(.playbackBegan)
        precondition(voice.phase == .speaking)
        io.onEvent?(.playbackEnded)
        precondition(voice.phase == .paused && !io.isLive)
        voice.start(local:false,online:true)
        try await Task.sleep(for:.milliseconds(15))
        precondition(voice.test && !voice.active && voice.phase == .paused && io.starts==1)
        voice.close()
        precondition(voice.partial.isEmpty && !voice.test)
        let checks=await gate.checks
        precondition(checks==0)
        await gate.set(0)
        voice.start(local:false,online:true)
        try await until { !voice.active }
        precondition(io.starts==1 && voice.problem == .provider)
        await gate.set(-1)
        voice.start(local:false,online:true)
        voice.close()
        try await Task.sleep(for:.milliseconds(185))
        precondition(!io.isLive && io.starts==1)
        print("PASS local check has zero chat writes or network calls, provider refusal before mic, cancellation during preflight")
        await gate.set(7)
        voice.onLocalQuestion = { $0 == "Что завтра?" }
        voice.start(local:false,online:true)
        try await until { voice.phase == .listening }
        io.onEvent?(.transcript("Что завтра?",final:true))
        let privateRequests = await gate.requests
        precondition(!voice.mic && !io.isLive && store.dialog.turns.isEmpty && privateRequests.isEmpty)
        precondition(store.draft == "Мой ручной черновик")
        print("PASS companion voice interception stops mic before dispatch, no model turn or draft overwrite")
        voice.start(local:false,online:true)
        try await until { voice.phase == .listening }
        io.onEvent?(.speechBegan)
        io.onEvent?(.transcript("куда",final:false))
        io.onEvent?(.speechEnded)
        precondition(voice.phase == .finalizing && io.finishes==1 && store.dialog.turns.isEmpty)
        io.onEvent?(.transcript("travel",final:true))
        io.onEvent?(.transcript("duplicate",final:true))
        try await until { store.running == nil }
        voice.receive()
        precondition(store.dialog.turns.count==1 && store.draft=="Мой ручной черновик")
        precondition(io.playing.last=="Первая фраза.")
        precondition(store.dialog.turns.last!.contextText.isEmpty)
        io.onEvent?(.playbackBegan)
        io.onEvent?(.playbackEnded)
        precondition(io.playing.last=="Вторая фраза!")
        let result=store.dialog.activeJourney!
        io.onEvent?(.speechBegan)
        precondition(voice.phase == .listening && io.cancels==1)
        precondition(store.dialog.turns.last!.contextText.trimmingCharacters(in:.whitespaces)=="Первая фраза.")
        precondition(store.dialog.turns.last!.text.contains("Вторая"))
        io.onEvent?(.transcript("Теперь без поезда",final:true))
        try await until { store.running==nil }
        let sent=await gate.requests
        precondition(sent.count==2 && sent.last?.voiceRevision==7 && sent.last?.travel?.context==result.context)
        precondition(sent.last!.messages[1].text.trimmingCharacters(in:.whitespaces)=="Первая фраза.")
        let encoded=String(data:try JSONEncoder().encode(sent.last!),encoding:.utf8)!
        precondition(!encoded.contains("voiceRevision") && !encoded.contains("Вторая") && !encoded.contains("ручной"))
        voice.receive()
        io.onEvent?(.playbackBegan)
        io.onEvent?(.playbackEnded)
        io.onEvent?(.playbackBegan)
        io.onEvent?(.playbackEnded)
        precondition(voice.phase == .listening)
        print("PASS explicit final, no double dispatch, same trip, only audible prefix in context, complete visual transcript, automatic next turn")
        io.onEvent?(.transcript("long",final:true))
        precondition(store.running != nil)
        io.onEvent?(.speechBegan)
        precondition(voice.phase == .listening && store.running==nil && store.dialog.turns.last?.error=="cancelled")
        let stale=io.onEvent
        io.onEvent?(.routeChanged)
        precondition(!voice.mic && !io.isLive && voice.phase == .interrupted)
        voice.start(local:false,online:true)
        try await until { voice.mic }
        stale?(.transcript("late",final:true))
        precondition(voice.phase == .listening && store.dialog.turns.count==3)
        io.onEvent?(.transcript("фраза",final:false))
        voice.offline()
        precondition(voice.phase == .offline && voice.fallback=="фраза" && !io.isLive)
        voice.start(local:false,online:true)
        try await until { voice.mic }
        io.onEvent?(.failed(.speechDenied))
        precondition(voice.phase == .denied && !io.isLive)
        voice.start(local:false,online:true)
        try await until { voice.mic }
        io.onEvent?(.silence)
        precondition(voice.phase == .paused && !io.isLive)
        voice.start(local:false,online:true)
        try await until { voice.mic }
        await gate.set(8)
        io.onEvent?(.transcript("stale revision",final:true))
        try await until { store.running==nil }
        voice.receive()
        precondition(voice.problem == .provider && !io.isLive)
        voice.start(local:false,online:true)
        try await until { voice.mic }
        store.newDialog()
        voice.checkIdentity()
        precondition(!voice.mic && !io.isLive && voice.turn==nil)
        print("PASS thinking interruption, route change, stale event, offline fallback, denial, silence, model revision and dialog isolation")
    }
}
'''
with tempfile.TemporaryDirectory() as d:
    dest=Path(d)
    (dest/'Check.swift').write_text(harness)
    for script in [chat/'IumrahAIStore.swift',voice/'VoiceDialog06.swift']:
        (dest/script.name).write_text(script.read_text().replace('import SwiftUI','import Foundation'))
    subprocess.run(['swiftc','-swift-version','5','-warnings-as-errors','-parse-as-library','-D','IUMRAH_AI_PILOT',
        *dest.glob('*.swift'),chat/'IumrahAIJourney.swift',chat/'IumrahAIProtocol.swift',
        chat/'IumrahAIMarkdownDocument.swift',voice/'VoicePhrases06.swift',src/'Catalog/IumrahAIHotel.swift',
        '-o',dest/'probe'],check=True)
    subprocess.run([dest/'probe',root/'Tests/Checkout05/selection.json'],check=True,timeout=20)
