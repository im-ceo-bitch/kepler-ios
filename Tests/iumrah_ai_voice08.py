"""Production Swift signal, phrase and dialog regression checks. No Apple SDK or live model."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

src = Path(__file__).resolve().parents[1] / "Sources/Intelligence"
voice = src / "Voice"
adapter = (voice / "VoiceAudioIO06.swift").read_text()
receive = adapter.split("private func receive(", 1)[1].split("func endListening", 1)[0]
for guard in ("graph.ring.intact", "graph.routeIsCurrent", "guard !failed"):
    assert receive.index(guard) < receive.index("onEvent?(.transcript")
assert adapter.index("budget.reserve(") < adapter.index("VoiceSynthesisChunk06(buffer)")
assert "synthesisBudget?.cancel()" in adapter
screen = (voice / "VoiceScreen06.swift").read_text()
assert "guard visible else" in screen
assert "IumrahAIMarkdown(text: value.text" in screen and "AIMarkdownDocument.plainText" not in screen
api = adapter.split("final class VoiceAudioIO06 {",1)[1].split("    let audio =",1)[0]
script = r"""
import Foundation
import Dispatch

func transport() {
    let queue = VoiceInputRing06(capacity: 7 * 64)
    let writable = DispatchSemaphore(value: 7)
    let readable = DispatchSemaphore(value: 0)
    // The handshakes impose backpressure but allow up to seven active packets.
    // A UI poll overlapping a write must not corrupt or discard either one.
    let packets = 20_000
    DispatchQueue.global().async {
        var next = [Float](repeating: 0, count: 64)
        for i in 0..<packets {
            writable.wait()
            for j in next.indices { next[j] = Float(i * 64 + j) }
            next.withUnsafeBufferPointer { precondition(queue.write($0.baseAddress!, count: 64)) }
            readable.signal()
        }
    }
    var n = 0
    var chunk = [Float](repeating: 0, count: 64)
    for _ in 0..<packets {
        readable.wait()
        for count in [9, 36, 19] {
            let size = chunk.withUnsafeMutableBufferPointer { queue.drain(into: $0.baseAddress!, maximum: count) }
            precondition(size == count)
            for i in 0..<size { precondition(chunk[i] == Float(n)); n += 1 }
        }
        writable.signal()
    }
    precondition(n == 1_280_000 && queue.intact)
    queue.invalidate()
    precondition(!queue.intact && !queue.intact)
    chunk.withUnsafeMutableBufferPointer {
        precondition(!queue.write($0.baseAddress!, count: 3))
        precondition(queue.drain(into: $0.baseAddress!, maximum: 64) == -1)
    }
    let small = VoiceInputRing06(capacity: 4)
    chunk.withUnsafeBufferPointer {
        precondition(small.write($0.baseAddress!, count: 4))
        precondition(!small.write($0.baseAddress!, count: 1))
    }
    precondition(!small.intact)
    print("PASS concurrent PCM FIFO, 1,280,000 frames, partial reads, sticky overflow before next poll")
}

func budget() {
    func chunk(_ budget: VoiceSynthesisBudget08, _ frames: Int, _ rate: Double = 48_000) -> VoiceSynthesisBudget08.Decision {
        budget.reserve(frames: frames, rate: rate, channels: 1, bytesPerFrame: 4)
    }
    let ok = VoiceSynthesisBudget08()
    precondition(chunk(ok, 24_000) == .accept)
    precondition(chunk(ok, 1) == .end)
    precondition(chunk(ok, 24_000) == .discard)
    let cancelled = VoiceSynthesisBudget08()
    cancelled.cancel()
    precondition(chunk(cancelled, 0) == .discard)
    let invalid = VoiceSynthesisBudget08()
    precondition(chunk(invalid, 24, .nan) == .fail)
    precondition(chunk(invalid, 24) == .discard)
    let seconds = VoiceSynthesisBudget08()
    precondition(chunk(seconds, 600_000, 8_000) == .accept)
    precondition(chunk(seconds, 100, 8_000) == .fail)
    let bytes = VoiceSynthesisBudget08()
    for _ in 0..<8 { precondition(chunk(bytes, 1_048_576, 192_000) == .accept) }
    precondition(chunk(bytes, 2) == .fail)
    let count = VoiceSynthesisBudget08()
    for _ in 0..<4096 { precondition(chunk(count, 2) == .accept) }
    precondition(chunk(count, 2) == .fail)
    print("PASS synthesis budget, invalid rate, bytes, duration, callbacks, cancellation and end marker")
}

func phrases() {
    var q = VoicePhrases06()
    let delta = "Первая фраза. Вторая фраза! Третья"
    precondition(q.next(delta, complete: false)?.spoken == "Первая фраза.")
    precondition(q.next(delta, complete: false)?.spoken == "Вторая фраза!")
    precondition(q.next(delta, complete: false) == nil)
    precondition(q.next(delta, complete: true)?.spoken == "Третья")
    precondition(q.next(delta, complete: true) == nil)
    q = VoicePhrases06()
    let hidden = "````swift\r\n" + String(repeating: "س", count: 3000) + "\r\n```\nPRIVATE\n````\nОткрыто."
    precondition(q.next(hidden, complete: true)?.spoken == "Открыто.")
    q = VoicePhrases06()
    let url = "https://test.invalid/" + String(repeating: "X", count: 480)
    precondition(q.next(url, complete: false) == nil)
    precondition(q.next(url + " Выезд.", complete: true)?.spoken == "Выезд.")
    q = VoicePhrases06()
    let price = "Цена ~~900. Старая~~ `500. Код` 430 USD."
    precondition(q.next("Цена ~~900. ", complete: false) == nil)
    precondition(q.next(price, complete: true)?.spoken == "Цена 430 USD.")
    precondition(q.cursor == price.utf8.count)
    q = VoicePhrases06()
    precondition(q.next("السفر\r", complete: false)?.spoken == "السفر")
    precondition(q.next("السفر\r\nغدا", complete: true)?.spoken == "غدا")
    print("PASS multiple phrases in one delta, long UTF-8 code fence, URL, old price, inline code and split CRLF")
}

protocol ObservableObject {}
@propertyWrapper struct Published<T> { var wrappedValue: T }
struct AIGrant { let token: String }
struct AIFailure: Error { let code: String }
struct AIAnswer {
    var id = "", variantIndex = 0, text = "", complete = false
    var error: String?
}
struct AITurnRequest { static func textIssue(_ value: String) -> String? { nil } }
actor IumrahAIConnection {
    static let shared = IumrahAIConnection()
    func voiceAccess(_ grant: AIGrant) async throws -> Int { 1 }
}
@MainActor final class IumrahAIStore {
    struct Dialog { let id = "chat", turns: [AIAnswer] = [] }
    var dialog = Dialog()
    var generatingDialogID: String?, choosing: String?, running: String?, notice: String?
    var searching = false, token = "A", saves = 0
    func voiceGrant(in chat: String) -> AIGrant? { AIGrant(token: token) }
    func persist() { saves += 1 }
    func clearSession() { fatalError() }
    func stop() { fatalError() }
    func askByVoice(_ text: String, locale: String, chat: String, providerRevision: Int) -> String? { fatalError() }
    func playedVoice(chat: String, turn: String, variant: Int, through bytes: Int, spoken: String) { fatalError() }
}
@MainActor final class VoiceAudioIO06 {
""" + api + r"""
    var onEvent: (@MainActor (Event) -> Void)?
    var running = false
    static func available(locale: String) -> Bool { true }
    func start(locale: String) async throws { running = true }
    func stop() { running = false }
    func listen() throws {}
    func endListening() {}
    func stopSpeaking() {}
    func speak(_ text: String) throws {}
}

@main enum Check {
    @MainActor static func main() async throws {
        transport()
        budget()
        phrases()
        let store = IumrahAIStore()
        let dialog = VoiceDialog06(store: store, chat: "chat", language: "ru", locale: "ru-RU")
        let io = dialog.io
        func open(local: Bool) async throws {
            dialog.start(local: local, online: true)
            for _ in 1...100 {
                if dialog.mic { return }
                try await Task.sleep(for: .milliseconds(5))
            }
            fatalError("no microphone")
        }
        try await open(local: true)
        io.onEvent?(.transcript("Only local", final: true))
        io.onEvent?(.playbackEnded)
        precondition(dialog.phase == .paused && !io.running && dialog.partial == "Only local")
        dialog.suspend()
        precondition(dialog.partial.isEmpty && dialog.editableFallback == nil && store.saves == 0)
        dialog.close()
        try await open(local: false)
        io.onEvent?(.transcript("unsent", final: false))
        io.onEvent?(.failed(.speechDenied))
        precondition(dialog.partial.isEmpty && dialog.editableFallback == nil && !io.running)
        try await open(local: false)
        let old = io.onEvent
        io.onEvent?(.transcript("first owner", final: false))
        dialog.offline()
        precondition(dialog.editableFallback == "first owner" && !io.running)
        store.token = "B"
        precondition(dialog.editableFallback == nil)
        dialog.checkIdentity()
        precondition(dialog.partial.isEmpty && dialog.fallback.isEmpty)
        try await open(local: false)
        old?(.transcript("late", final: true))
        precondition(dialog.mic && dialog.partial.isEmpty)
        io.onEvent?(.transcript("private", final: false))
        dialog.pause()
        dialog.suspend()
        precondition(dialog.fallback.isEmpty && !io.running && store.saves == 0)
        print("PASS paused transcript purge on background, denial, owner replacement, stale event and no unsolicited saves")
    }
}
"""

with TemporaryDirectory() as folder:
    tmp = Path(folder)
    test = tmp / "Scenarios.swift"
    test.write_text(script)
    dialog = tmp / "VoiceDialog06.swift"
    dialog.write_text((voice / dialog.name).read_text().replace("import SwiftUI", "import Foundation"))
    files = [voice / "VoiceIOSignal06.swift", voice / "VoicePhrases06.swift",
             src / "Chat/IumrahAIMarkdownDocument.swift", dialog, test]
    subprocess.run(["swiftc", "-swift-version", "5", "-warnings-as-errors", "-parse-as-library", "-D",
                    "IUMRAH_AI_PILOT", *files, "-o", tmp / "test"], check=True)
    subprocess.run([tmp / "test"], check=True, timeout=30)
