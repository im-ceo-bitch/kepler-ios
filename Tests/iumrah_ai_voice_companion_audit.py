"""Host Swift regression tests. No SDK, audio hardware, network or live model."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

src = Path(__file__).resolve().parents[1] / "Sources/iumrah AI"
voice, companion = src / "Voice", src / "Companion"

# Use the real state and timer, with a minimal identity carrying the same inputs.
policy = (companion / "CompanionPolicy07.swift").read_text()
preferences = policy[policy.index("struct CompanionPreferences07:"):policy.index("    func editor(")] + "}\n"
nudge = (companion / "CompanionNudge07.swift").read_text()
timer = nudge[nudge.index("struct TripTipRecheck07:"):nudge.index("/// Single contextual")]
screen = (voice / "VoiceScreen06.swift").read_text()
assert "active && !observer && !suppressed && store.paired" in screen
assert ".onChange(of: authorized, initial: true)" in screen
adapter = (voice / "VoiceAudioIO06.swift").read_text()
for signature in ("func listen() throws", "func speak(", "private func schedule("):
    assert "graph.routeIsCurrent" in adapter.split(signature, 1)[1].split("\n    }", 1)[0]
for view in (nudge, (companion / "CompanionHub07.swift").read_text()):
    assert "planned.wait(), planned == recheck" in view
    assert ".postpone(key, scope: scope.namespace" in view and ".hide(key)" in view
assert "if includeSchedule &&" in (companion / "TripFeed07.swift").read_text()

probe = r"""
import Foundation
struct TripFeed07Scope: Hashable { let namespace: String; let validUntil: Date }
""" + preferences + timer + r"""
@main struct Probe {
    static func speech(_ source: String, cut: Int) -> String {
        var phrases = VoicePhrases06()
        var audible = [String]()
        let prefix = String(source.prefix(cut))
        while let phrase = phrases.next(prefix, complete: false) { audible.append(phrase.spoken) }
        while let phrase = phrases.next(source, complete: true) { audible.append(phrase.spoken) }
        precondition(phrases.cursor == source.utf8.count)
        return audible.joined(separator: " ")
    }

    static func main() async throws {
        let url = "https://demo.invalid/" + String(repeating: "x", count: 460) + "/(test)?q=PRIVATE_TAIL"
        let lines = [
            "Цена ~~900 USD~~ [Отель. Мекка](\(url)). Доступно 430 USD.",
            "سعر [الفندق](\(url)) 430 USD.",
            "See <\(url)> for 430 USD.",
            "Подробнее [Зал](\(url)) 430 USD.",
            "Cost 430 USD [test](\(url)"
        ]
        var checks = 0
        for line in lines {
            for cut in [0, 1, 10, 19, 25, 41, 45, 319, 320, 321, 376, 482, line.count - 1, line.count] {
                let spoken = speech(line, cut:cut)
                precondition(!spoken.contains("PRIVATE") && !spoken.contains("xxx") && !spoken.contains("900"))
                precondition(spoken.contains("430 USD"))
                checks += 1
            }
        }
        print("PASS \(checks) split speech cases, hidden URL path, crossed-out amount and retained price")

        var p = CompanionPreferences07()
        let now = Date()
        let id = String(repeating:"a", count:64), reason = String(repeating:"b",count:64)
        let trip = TripFeed07Scope(namespace:id, validUntil:now.addingTimeInterval(2700))
        let changed = TripFeed07Scope(namespace:"other", validUntil:trip.validUntil)
        let expired = TripFeed07Scope(namespace:id, validUntil:now.addingTimeInterval(90))
        p.enabled = true
        p.postpone(reason, scope:id, schedule:true, now:now)
        precondition(p.hidden(reason,now:now.addingTimeInterval(1799.9)))
        precondition(!p.hidden(reason,now:now.addingTimeInterval(1800)))
        precondition(!p.hidden(reason,now:now.addingTimeInterval(-0.01)))
        precondition(!p.hidden("changed",now:now))
        precondition(TripTipRecheck07(changed,p) == nil && TripTipRecheck07(expired,p) == nil)
        let scheduled = TripTipRecheck07(trip,p)!
        let waiter = Task { await scheduled.wait() }
        waiter.cancel()
        let cancelled = await waiter.value
        precondition(!cancelled)
        p.showSchedule = false
        precondition(TripTipRecheck07(trip,p) == nil && p.showStatus)
        p.showSchedule = true
        p.enabled = false
        precondition(TripTipRecheck07(trip,p) == nil)
        p.enabled = true
        p.postpone(reason, scope:id, schedule:true, now:Date().addingTimeInterval(-1799.8))
        let woke = await TripTipRecheck07(trip,p)!.wait()
        precondition(woke)
        p.hide(reason)
        p.hide("second")
        p.showStatus = false
        let data = try JSONEncoder().encode(p)
        var restored = try JSONDecoder().decode(CompanionPreferences07.self,from:data)
        precondition(restored.hidden(reason,now:now.addingTimeInterval(86400)))
        precondition(restored.hidden("second",now:now))
        precondition(!restored.hidden("changed",now:now))
        precondition(!restored.showStatus && restored.showSchedule)
        precondition(TripTipRecheck07(trip,restored) == nil)
        restored.resume(reason)
        precondition(!restored.hidden(reason,now:now) && restored.hidden("second",now:now))
        restored.resume()
        precondition(!restored.hasDismissals)
        let prior = Data(#"{"enabled":true,"origin":"","direct":false,"minimumStars":0,"snoozed":""}"#.utf8)
        let migrated = try JSONDecoder().decode(CompanionPreferences07.self,from:prior)
        precondition(migrated.enabled && migrated.showStatus && migrated.showSchedule)
        print("PASS 30-minute policy, accelerated wake, cancellation, scoped recheck, disabled category, hide/restore and credential migration")
    }
}
"""
with TemporaryDirectory() as folder:
    main = Path(folder) / "Probe.swift"
    main.write_text(probe)
    output = Path(folder) / "audit"
    subprocess.run(["swiftc", "-frontend", "-parse", "-D", "IUMRAH_AI_PILOT",
                    *voice.glob("*.swift"), *companion.glob("*.swift")], check=True)
    subprocess.run(["swiftc", "-swift-version", "5", "-warnings-as-errors", "-parse-as-library",
                    "-D", "IUMRAH_AI_PILOT", main, voice / "VoicePhrases06.swift",
                    src / "Chat/IumrahAIMarkdownDocument.swift", "-o", output], check=True)
    subprocess.run([output], check=True, timeout=12)
