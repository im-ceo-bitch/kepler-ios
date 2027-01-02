"""Execute companion sheet access decisions with a counted fake feed, without UIKit."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
root=Path(__file__).resolve().parents[1]/"Sources/Intelligence"
hub=(root/"Companion/CompanionHub07.swift").read_text()
chat=(root/"Chat/IumrahAITranscript.swift").read_text()
care=(root/"Companion/CompanionCare07.swift").read_text()
voice=(root/"Voice/VoiceDialog06.swift").read_text()
assert voice.index('if onLocalQuestion?(text)') < voice.index('store.askByVoice(text')
assert chat.index('if let intent = localQuestion') < chat.index('store.send(locale: locale)\n')
assert 'feed.scope(observer: observing07) == expected' in chat
assert 'editing = true' in care and 'guard valid, hasBuffer' in care
assert not any(text in care for text in ['URLSession','IumrahAIConnection','sendText','sendPhoto','store.dialog','UserDefaults','UIPasteboard'])
policy=hub[hub.index('    private var authorized:'):hub.index('    init(intent:')]
load=hub[hub.index('    private func refresh(_ key'):hub.index('    private var overview:')]
swift=r'''
import Foundation
enum Mode { case overview, today, tomorrow, documents, care, knowledge, visa }
enum State { case active, inactive, offline }
struct TripFeed07Scope: Hashable { let namespace:String }
struct TripFeed07Snapshot { let online:Bool }
enum CompanionPolicy07 { static func day(_ now:Date,next:Bool) -> String { next ? "next" : "now" } }
@MainActor final class Memory {
    var current=true
    var choice=Prefs()
    struct Prefs { var enabled=false }
}
@MainActor final class Feed {
    var status=State.active
    var visible:TripFeed07Scope? = .init(namespace:"first")
    var profileReads = 0, calls = 0, listReads = 0, fail=false
    func scope(observer:Bool) -> TripFeed07Scope? { profileReads += 1; return visible }
    func snapshot(_ scope:TripFeed07Scope,online:Bool,now:Date) -> TripFeed07Snapshot? { .init(online:online) }
    func refreshAITrips05(force:Bool) async -> Bool { listReads += 1; return true }
    func refresh(_ scope:TripFeed07Scope,force:Bool) async -> Bool {
        precondition(force && visible==scope)
        calls += 1
        try? await Task.sleep(for: .milliseconds(20))
        return !fail
    }
}
@MainActor final class Hub {
    let memory=Memory(), feed=Feed()
    var bookings:Feed { feed }
    var network:Feed { feed }
    var once=false, onceScope:String?, active=true, observer=false, suppressed=false, scene=State.active
    var tick=Date(), tomorrow=false, intent=Mode.overview, request=0, checked:TripFeed07Scope?
    var failed=false, refreshing=false, turn=UUID()
''' + policy + load + r'''
    func test() async throws {
        await refresh(load)
        precondition(snapshot == nil && feed.calls==0 && feed.profileReads==0 && feed.listReads==0)
        once=true; onceScope="first"
        precondition(snapshot?.online == false)
        await refresh(load)
        precondition(snapshot?.online == true && feed.calls==1)
        let obsolete = load
        tomorrow.toggle()
        refreshing = true
        let activeTurn = turn
        await refresh(obsolete)
        precondition(refreshing && turn == activeTurn && checked == selected && feed.calls==1)
        refreshing = false
        print("PASS late task for a different day cannot clear the newer check")
        feed.visible=nil
        precondition(!load.enabled && selected==nil)
        feed.visible = .init(namespace:"second")
        await refresh(load)
        precondition(!load.enabled && snapshot==nil && feed.calls==1 && feed.listReads==0)
        once=false; memory.choice.enabled=true
        intent = .knowledge
        let count = feed.profileReads
        await refresh(load)
        precondition(snapshot==nil && feed.calls==1 && feed.profileReads==count)
        intent = .tomorrow
        let task = Task { await self.refresh(self.load) }
        try await Task.sleep(for: .milliseconds(4))
        observer=true
        await task.value
        precondition(!load.enabled && selected==nil && checked==nil)
        observer=false; network.status = .offline
        let old=feed.calls
        await refresh(load)
        precondition(snapshot?.online==false && feed.calls==old)
        network.status = .active; feed.fail=true
        await refresh(load)
        precondition(failed && snapshot?.online==false)
        feed.fail=false
        let last=Task { await self.refresh(self.load) }
        try await Task.sleep(for:.milliseconds(4))
        memory.current=false
        await last.value
        precondition(checked==nil && snapshot==nil)
        memory.current=true; scene = .inactive
        precondition(!load.enabled && snapshot==nil)
        scene = .active; suppressed=true
        precondition(!load.enabled && snapshot==nil)
        print("PASS actual Swift sheet gates • explicit consent, a missing trip then replacement, guide isolation, stale refresh after observer switch/revocation, offline and failure")
    }
}
@main struct Runner { @MainActor static func main() async throws { try await Hub().test() } }
'''
with TemporaryDirectory() as tmp:
    p=Path(tmp)/'Probe.swift'
    p.write_text(swift)
    out=Path(tmp)/'test'
    subprocess.run(['swiftc','-swift-version','5','-parse-as-library','-warnings-as-errors',p,'-o',out],check=True)
    subprocess.run([out],check=True,timeout=12)
