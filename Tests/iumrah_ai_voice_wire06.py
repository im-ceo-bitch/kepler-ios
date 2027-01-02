#!/usr/bin/env python3
"""Автономная проверка сессии, разрешения и потока голосового режима в Swift под Linux.

Запуск из корня клиента через python3 -B Tests/iumrah_ai_voice_wire06.py.
Исполняется настоящий IumrahAIConnection в двух временных пакетах. Сетевых
запросов нет. В Linux отсутствующий URLSession.AsyncBytes получает тестовые
ответы из памяти. Для проверки контракта с Kepler используйте необязательный
аргумент с путём к NDJSON подбора, записанному на локальном workerd.
"""
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import iumrah_ai_trip05 as trip

if not sys.platform.startswith("linux"):
    print("SKIP для этого теста нужен Swift под Linux без системного URLSession.AsyncBytes")
    sys.exit(0)

tests = Path(__file__).resolve().parent
src = trip.SOURCE / "iumrah AI"
chat = src / "Chat"
capture = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else tests / "iumrah_ai_rich.ndjson"
shim = r'''
import Foundation
import FoundationNetworking

// Вместо выдачи реального URLSessionTask только фиксируем завершение или отмену.
final class ProbeTask: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    private var observed = 0
    var count: Int { lock.lock(); defer { lock.unlock() }; return observed }
    func recordByte() { lock.lock(); observed += 1; lock.unlock() }
    var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
    func cancel() { lock.lock(); stopped = true; lock.unlock() }
}

struct ProbeBytes: AsyncSequence {
    typealias Element = UInt8
    let data: Data
    let task: ProbeTask
    let wait: Bool
    struct Cursor: AsyncIteratorProtocol {
        var index = 0
        let bytes: ProbeBytes
        mutating func next() async throws -> UInt8? {
            if bytes.wait {
                // Тихий поток завершится только после явной отмены транспорта.
                while !bytes.task.cancelled { await Task.yield() }
                throw CancellationError()
            }
            guard index < bytes.data.count else { return nil }
            bytes.task.recordByte()
            defer { index += 1 }
            return bytes.data[index]
        }
    }
    func makeAsyncIterator() -> Cursor { Cursor(bytes: self) }
}

@MainActor enum Wire {
    static var sample: (String, Int, String, String, Int?, Bool)?
    static var calls = 0
    static var declared: Int?
    static var task: ProbeTask?
    static var frames = [AIWireEvent]()
    static func prepare(_ path: String, _ data: String, _ revision: Int? = nil, status: Int = 200,
                        type: String = "application/json", wait: Bool = false, length: Int? = nil) {
        precondition(sample == nil && task?.cancelled != false)
        sample = (path, status, type, data, revision, wait)
        declared = length
        frames.removeAll()
    }
    static func response(_ request: URLRequest) throws -> (ProbeBytes, URLResponse) {
        guard let (path, code, mime, body, revision, wait) = sample else {
            fatalError("Лишний запрос или скрытая попытка вызвать другой транспорт")
        }
        sample = nil
        calls += 1
        precondition(request.url?.absoluteString == "https://ai-pilot.iumrah.app/v1/" + path)
        precondition(request.httpMethod == "POST")
        let auth = path == "pair" ? nil : "Bearer " + String(repeating:"z",count:43)
        precondition(request.value(forHTTPHeaderField: "Authorization") == auth)
        precondition(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        precondition(request.value(forHTTPHeaderField: "X-Iumrah-Voice-Revision") == revision.map(String.init))
        let payload = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String:Any]
        if path == "pair" {
            precondition(payload as? [String:String] == ["code":"123456"] && request.timeoutInterval == 15)
        } else if path == "session" || path == "leave" {
            precondition(payload.isEmpty && request.timeoutInterval == (path == "session" ? 8 : 12))
        } else if path == "cancel" {
            precondition(payload as? [String:String] == ["runId":VoiceWire.runID] && request.timeoutInterval == 5)
        } else if path == "voice/session" {
            precondition(payload.count == 1 && payload["v"] as? Int == 1 && request.timeoutInterval == 8)
        } else {
            precondition(Set(payload.keys) == ["v","locale","messages","runId","mode","travel"])
            precondition(payload["mode"] as? String == "chat" && payload["locale"] as? String == "ru")
            let messages = payload["messages"] as! [[String:String]]
            precondition(messages == [["role":"user", "text":"Покажите поездки"]])
            let travel = payload["travel"] as! [String:Int]
            precondition(travel == ["render":1,"controls":1,"v":1])
        }
        let probe = ProbeTask()
        task = probe
        var headers = ["Content-Type":mime + "; charset=utf-8"]
        if let declared { headers["Content-Length"] = String(declared) }
        let response = HTTPURLResponse(url:request.url!, statusCode:code, httpVersion:"HTTP/1.1", headerFields:headers)!
        return (ProbeBytes(data: Data(body.utf8), task:probe, wait:wait), response)
    }
}

extension URLSession {
    typealias AsyncBytes = ProbeBytes
    func bytes(for request: URLRequest) async throws -> (AsyncBytes, URLResponse) {
        try await Wire.response(request)
    }
}
'''

driver = r'''
import Foundation
@main @MainActor struct VoiceWire {
    static let connection = IumrahAIConnection.shared
    static let grant = AIGrant(token: String(repeating:"z",count:43), expiresAt:Int(Date().timeIntervalSince1970)+300)
    static let nd = "application/x-ndjson"
    static let runID = UUID().uuidString
    static func sessionRequest(_ path: String) async throws {
        switch path {
        case "pair":
            let paired = try await connection.pair(code:"123456")
            precondition(paired.token == grant.token && paired.expiresAt == grant.expiresAt)
        case "session":
            let ready = try await connection.status(grant)
            precondition(ready)
        case "leave": await connection.end(grant)
        case "cancel": await connection.end(grant,run:runID)
        default: fatalError()
        }
    }
    static func sessionLimits() async throws {
        let pairing = String(decoding:try JSONEncoder().encode(grant),as:UTF8.self)
        for (path,json,limit) in [("pair",pairing,1023), ("session",#"{"modelReady":true}"#,255),
                                  ("leave",#"{"ok":true}"#,255), ("cancel",#"{"ok":true}"#,255)] {
            let exact = json + String(repeating:" ",count:limit-json.utf8.count)
            Wire.prepare(path,exact,length:limit)
            try await sessionRequest(path)
            precondition(Wire.task?.cancelled == true && Wire.task?.count == limit)
            for length in [limit+1, nil, 1] as [Int?] {
                Wire.prepare(path,exact + String(repeating:" ",count:4096),length:length)
                if path == "leave" || path == "cancel" { try await sessionRequest(path) }
                else { await error("unavailable") { try await sessionRequest(path) } }
                let expected = length == limit+1 ? 0 : limit+1
                precondition(Wire.sample == nil && Wire.task?.cancelled == true && Wire.task?.count == expected)
            }
            if path == "pair" || path == "session" {
                Wire.prepare(path,json,status:401)
                await error(path == "pair" ? "invalid_code" : "unpaired") { try await sessionRequest(path) }
                precondition(Wire.task?.cancelled == true && Wire.task?.count == 0)
                Wire.prepare(path,json,type:"text/plain")
                await error("unavailable") { try await sessionRequest(path) }
                precondition(Wire.task?.cancelled == true && Wire.task?.count == 0)
            }
        }
        Wire.prepare("session","",wait:true)
        let waiting = Task { try await sessionRequest("session") }
        while Wire.sample != nil { await Task.yield() }
        waiting.cancel()
        do { try await waiting.value; fatalError("Требовалась отмена") }
        catch is CancellationError {}
        precondition(Wire.task?.cancelled == true)
        print("PASS pair/session/leave/cancel exact limits, declared oversize, missing and understated lengths, auth, MIME and silent cancellation")
    }
    static func error(_ expected: String, _ action: () async throws -> Void) async {
        do { try await action(); fatalError("Ожидался отказ " + expected) }
        catch let e as AIFailure { precondition(e.code == expected, "Ожидалось " + expected + ", получено " + e.code) }
        catch is DecodingError { precondition(expected == "decode") }
        catch { fatalError("Непредвиденный ответ транспорта") }
    }
    static func turn(_ revision: Int?, _ id: String) -> AITurnRequest {
        AITurnRequest(runId:id, locale:"ru", mode:"chat", city:nil,
            messages:[.init(role:"user",text:"Покажите поездки")],
            travel: AIJourneyInput(context:nil,query:nil), voiceRevision: revision)
    }
    static func run(_ request: AITurnRequest, access: AIGrant? = nil) async throws {
        try await connection.stream(request, grant:access ?? grant) { Wire.frames.append($0) }
    }
    static func fixture(_ path: String) throws -> (String,String) {
        let content = try String(contentsOfFile:path,encoding:.utf8)
        let first = content.split(separator:"\n").first!
        return (content,try JSONDecoder().decode(AIWireEvent.self,from:Data(first.utf8)).runId)
    }
    static func main() async throws {
        let (rich,rid) = try fixture(CommandLine.arguments[1])
        let (action,aid) = try fixture(CommandLine.arguments[2])
        if CommandLine.arguments.count == 4 {
            for path in ["pair","session"] { await error("unavailable") { try await sessionRequest(path) } }
            for path in ["leave","cancel"] { try await sessionRequest(path) }
            await error("unavailable") { _ = try await connection.voiceAccess(grant) }
            await error("unavailable") { try await run(turn(7,rid)) }
            precondition(Wire.calls == 0)
            print("PASS ordinary bundle blocked before transport")
            return
        }
        for revision in [nil, 7] as [Int?] {
            let sensitive = AITurnRequest(runId:rid, locale:"ru", mode:"chat", city:nil,
                messages:[.init(role:"user",text:"OTP: 123456"), .init(role:"assistant",text:"OK"),
                          .init(role:"user",text:"Продолжите")], voiceRevision:revision)
            await error("private_input") { try await run(sensitive) }
        }
        precondition(Wire.calls == 0)
        print("PASS sensitive history blocked before chat and voice transport")
        let dead = AIGrant(token:grant.token, expiresAt:0)
        await error("unpaired") { _ = try await connection.voiceAccess(dead) }
        await error("unpaired") { try await run(turn(7,rid),access:dead) }
        for rev in [0,-1] { await error("invalid") { try await run(turn(rev,rid)) } }
        let hotels = AITurnRequest(runId:rid, locale:"ru", mode:"hotels", city:"Makkah", messages:[], voiceRevision:7)
        await error("invalid") { try await run(hotels) }
        var form = turn(7,rid)
        form.travel = AIJourneyInput(context:nil,query:.init(origin:"TAS",start:"2027-04-01",end:"2027-04-04",
            adults:1, children:0, infants:0, rooms:1, route:.makkah, direct:true, budgetUsd:nil, medinaNights:nil, train:nil))
        await error("invalid") { try await run(form) }
        precondition(Wire.calls == 0)
        print("PASS expired pairing, zero/negative revision, hotel mode and manual query rejected before transport")
        try await sessionLimits()

        let good = #"{"v":1,"transport":"device-text-v1","realtime":false,"revision":7,"reason":null}"#
        func changed(_ key:String,_ value:String)->String { good.replacingOccurrences(of:key,with:value) }
        let denied = [
            changed("device-text-v1","off"), changed("device-text-v1","realtime"),
            changed("false","true"), changed("null","\"disabled\""), changed("null","\"provider_off\""),
            changed("\"v\":1","\"v\":2"), changed(":7",":null"), changed(":7",":0"), changed(":7",":-1")
        ]
        for value in denied {
            Wire.prepare("voice/session",value)
            await error("voice_off") { _ = try await connection.voiceAccess(grant) }
        }
        for (code,body,type,failure) in [
            (401,good,"application/json","unpaired"),(503,good,"application/json","unavailable"),
            (200,good,"text/plain","unavailable"),(200,"{}","application/json","decode"),
            (200,good+String(repeating:" ", count:513-good.utf8.count),"application/json","unavailable")
        ] {
            Wire.prepare("voice/session",body,status:code,type:type)
            await error(failure) { _ = try await connection.voiceAccess(grant) }
        }
        Wire.prepare("voice/session",good+String(repeating:" ", count:512-good.utf8.count))
        let revision = try await connection.voiceAccess(grant)
        precondition(revision == 7)
        print("PASS voice/session capability gates, auth, MIME, 512/513 bytes and provider revision")
        Wire.prepare("voice/turn",rich,revision,type:nd)
        try await run(turn(revision,rid))
        precondition(Wire.frames.map(\.type) == ["start","search","travel","delta"])
        precondition(Wire.frames[2].travel?.rich != nil)
        for (status,code) in [(409,"voice_changed"),(503,"voice_off"),(401,"unpaired"),(429,"limit")] {
            Wire.prepare("voice/turn","{\"error\":\""+code+"\"}",revision,status:status)
            await error(code) { try await run(turn(revision,rid)) }
            precondition(Wire.frames.isEmpty)
        }
        Wire.prepare("voice/session",changed(":7",":153"))
        let after = try await connection.voiceAccess(grant)
        precondition(after == 153)
        Wire.prepare("voice/turn",action,after,type:nd)
        try await run(turn(after,aid))
        precondition(Wire.frames.map(\.type) == ["start","search","action","delta"])
        precondition(Wire.frames[2].action?.kind == .trips)
        print("PASS voice/turn, revisions 7 and 153, typed results, no revision or audio in JSON, no fallback on 409/503/401/429")
        Wire.prepare("voice/turn",action,after,type:nd)
        await error("incomplete") { try await run(turn(after,rid)) }
        precondition(Wire.frames.isEmpty)
        Wire.prepare("voice/turn",String(action.dropLast(1)),after,type:nd)
        await error("incomplete") { try await run(turn(after,aid)) }
        Wire.prepare("voice/turn",action,after,type:"application/json")
        await error("incomplete") { try await run(turn(after,aid)) }
        Wire.prepare("voice/turn","",after,type:nd,wait:true)
        let waiting = Task { try await run(turn(after,aid)) }
        while Wire.sample != nil { await Task.yield() }
        waiting.cancel()
        do { try await waiting.value; fatalError("Требовалась отмена") }
        catch is CancellationError {}
        precondition(Wire.task?.cancelled == true && Wire.frames.isEmpty)
        Wire.prepare("turn",action,type:nd)
        try await run(turn(nil,aid))
        precondition(Wire.frames[2].action?.kind == .trips)
        precondition(Wire.sample == nil && Wire.task?.cancelled == true)
        print("PASS foreign run, incomplete stream, MIME, silent-stream cancellation and explicit ordinary text route")
    }
}
'''

with tempfile.TemporaryDirectory() as folder:
    tmp = Path(folder)
    code = (chat / "IumrahAIConnection.swift").read_text()
    # Все вызовы в этой проверке должны работать только через bytes(for:).
    assert "session.data(" not in code
    policy = (src/"Companion/CompanionPolicy07.swift").read_text()
    (tmp / "Privacy.swift").write_text("import Foundation\n" + policy[policy.index("enum CompanionPrivacy08"):policy.index("/// These intents")])
    (tmp / "Connection.swift").write_text("import FoundationNetworking\n" + code)
    (tmp / "Shim.swift").write_text(shim)
    (tmp / "Models.swift").write_text(trip.models())
    (tmp / "Driver.swift").write_text(driver)
    compiled = tmp / "wire"
    subprocess.run(["swiftc","-swift-version","5","-parse-as-library","-D","IUMRAH_AI_PILOT","-warnings-as-errors",
        *trip.CORE,src/"Catalog/IumrahAIHotel.swift",trip.TRIP,
        *(chat/("IumrahAI"+s+".swift") for s in ("Journey","Checkout","Protocol")),
        *sorted(tmp.glob("*.swift")), "-o", compiled], check=True,timeout=180)
    for key in ("com.iumrah.app.aipilot","com.iumrah.app"):
        app = tmp / (key + ".app")
        app.mkdir()
        (app/"Info.plist").write_bytes(plistlib.dumps(dict(CFBundleIdentifier=key,
            CFBundleExecutable="Wire",CFBundlePackageType="APPL")))
        exe = app / "Wire"
        shutil.copy2(compiled,exe)
        subprocess.run([exe,capture,tests/"action-wire.ndjson",*([] if key.endswith(".aipilot") else ["ordinary"])],
                       check=True,timeout=20)
