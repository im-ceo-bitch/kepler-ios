"""Compile the actual Swift store, archive codec and V1 types with in-memory I/O.
No application server, Keychain, SwiftUI renderer or iOS filesystem is used.
"""
from pathlib import Path
import tempfile, subprocess

src=Path(__file__).resolve().parents[1]/"Sources"/"iumrah AI"
text=(src/"Chat/IumrahAIStore.swift").read_text()
assert text.count("import SwiftUI")==1
support=r'''
import Foundation
protocol ObservableObject {}
@propertyWrapper struct Published<T> { var wrappedValue:T }
@MainActor final class IumrahAIStorage {
    let scope=UUID().uuidString
    var grant:AIGrant?
    var enabled:Bool?
    var file:Data?
    var failWrite=false
    var writes=0
    var slow=false
    func save(_ input:AIGrant,historyEnabled:Bool) throws { grant=input; enabled=historyEnabled }
    func forget() throws { grant=nil; enabled=nil }
    func restore() async throws -> AIStoredSession? {
        guard let grant else { return nil }
        let enabled = enabled ?? (file != nil)
        let history=try file.map { try JSONDecoder().decode(AIHistory.self,from:$0) } ?? AIHistory()
        let snapshot=AIStoredSession(grant:grant,historyEnabled:enabled,history:history,
                                     needsMigration:self.enabled==nil && file != nil)
        if slow { try? await Task.sleep(for:.milliseconds(150)) }
        return snapshot
    }
    func write(_ history:AIHistory,grant:AIGrant,completion:@escaping @MainActor @Sendable(Bool)->Void) {
        precondition(grant.token==self.grant?.token && enabled != false)
        writes += 1
        if failWrite { completion(false); return }
        file=try! JSONEncoder().encode(history)
        completion(true)
    }
    func erase() throws { file=nil }
}
actor IumrahAIConnection {
    static let shared=IumrahAIConnection()
    private(set) var requests=[AITurnRequest]()
    private var delayed=false
    private var revoked=false
    private(set) var checks=0
    private var failedOnce=false
    private var cancelling=false
    private var alternate=0
    private var plans=0
    private var suggestions=0
    private var pendingSuggestion:CheckedContinuation<Void,Never>?
    func hasSuggestion() -> Bool { pendingSuggestion != nil }
    func resumeSuggestion() {
        guard let pendingSuggestion else { fatalError("no suggestion to release") }
        self.pendingSuggestion=nil
        pendingSuggestion.resume()
    }
    func selectTrip(_ input: AIChoiceRequest, grant: AIGrant) async throws -> AIChoiceReceipt {
        throw AIFailure("unavailable")
    }
    func delay() { delayed=true }
    func revoke() { revoked=true }
    func status(_ grant:AIGrant) async throws -> Bool {
        checks += 1
        if revoked { throw AIFailure("unpaired") }
        if delayed { delayed=false; try? await Task.sleep(for:.milliseconds(100)) }
        return false
    }
    func end(_ grant:AIGrant,run:String?=nil) async {
        if run != nil {
            cancelling=true
            try? await Task.sleep(for:.milliseconds(40))
            cancelling=false
        }
    }
    func pair(code:String) async throws -> AIGrant {
        if code=="fail" { throw AIFailure("invalid_code") }
        if code=="late" { try? await Task.sleep(for:.milliseconds(100)) }
        revoked=false
        return AIGrant(token:String(repeating:"X",count:43),expiresAt:Int(Date().timeIntervalSince1970)+14400)
    }
    func stream(_ input:AITurnRequest,grant:AIGrant,receive:@escaping @MainActor @Sendable (AIWireEvent)->Void) async throws {
        precondition(!cancelling,"new stream raced cancel")
        requests.append(input)
        let q=input.messages.last?.text
        func delta(_ value:String,_ seq:Int=2) async {
            await receive(AIWireEvent(v:1,runId:input.runId,seq:seq,type:"delta",text:value,code:nil,hotels:nil))
        }
        if let plan = input.travel?.query {
            precondition(input.travel?.controls == nil)
            plans += 1
            let request=try JSONSerialization.jsonObject(with:JSONEncoder().encode(plan)) as! [String:Any]
            var state=request
            state["draftId"]="01234567-89ab-4cde-8abc-0123456789ab"
            state["revision"]=plans
            let ctx=String(decoding:try JSONSerialization.data(withJSONObject:state),as:UTF8.self)
            let result:[String:Any]=["v":1,"context":ctx,"revision":plans,"status":"empty","source":"pilot",
                                     "observedAt":1798824292,"offers":[]]
            let payload=try JSONDecoder().decode(AIJourneyResult.self,from:JSONSerialization.data(withJSONObject:result))
            await receive(AIWireEvent(v:1,runId:input.runId,seq:3,type:"travel",text:nil,code:nil,hotels:nil,travel:payload))
            if plans==3 { throw AIFailure("timeout") }
            if q=="stopped" { try? await Task.sleep(for:.milliseconds(150)) }
            await delta("No matches",4)
        } else if input.city != nil {
            precondition(input.travel == nil)
            let sample = #"[{"id":"private-id-1","name":"Safa","city":"Madinah","stars":4},{"id":"private-id-2","name":"Noor","city":"Madinah","stars":5}]"#
            let cards = input.city == "Madinah" ? try JSONDecoder().decode([IumrahAIHotel].self,from:Data(sample.utf8)) : []
            await receive(AIWireEvent(v:1,runId:input.runId,seq:2,type:"hotels",text:nil,code:nil,hotels:cards))
        } else if q == "nav" || q == "nav-error" || q == "nav-stop" {
            precondition(input.travel?.controls == 1)
            if q == "nav" { suggestions += 1 }
            let kind:AISuggestedAction.Kind = suggestions == 1 ? .trips : .care
            await receive(AIWireEvent(v:1,runId:input.runId,seq:2,type:"search",text:nil,code:nil,hotels:nil))
            await receive(AIWireEvent(v:1,runId:input.runId,seq:3,type:"action",text:nil,code:nil,
                hotels:nil,action:AISuggestedAction(v:1,kind:kind)))
            if q == "nav-stop" { await withCheckedContinuation { pendingSuggestion=$0 } }
            await delta("Open a screen",4)
            if q == "nav-error" { throw AIFailure("timeout") }
        } else if q == "pause" {
            await delta("early")
            try? await Task.sleep(for:.milliseconds(190))
            await delta("late",3) // deliver even if already cancelled
        } else if q == "error" && !failedOnce {
            failedOnce=true
            await delta("partial")
            throw AIFailure("provider_off")
        } else if q == "burst" {
            for i in 0..<512 { await delta("Я",i+2) }
            await delta("!",514)
        } else if q == "alternate" {
            alternate += 1
            await delta("variant \(alternate)")
        } else if q == "large" { await delta(String(repeating:"A",count:64000)) }
        else if q == "revoked" { throw AIFailure("unpaired") }
        else if q == "server-cancel" { revoked=true; throw AIFailure("cancelled") }
        else { await delta("OK") }
    }
}

@main enum Test {
    @MainActor static func idle(_ store:IumrahAIStore) async {
        for _ in 1...500 {
            if !store.restoring && !store.connecting && store.generatingDialogID == nil {return}
            try? await Task.sleep(for:.milliseconds(3))
        }
        fatalError("store did not become idle")
    }
    @MainActor static func main() async throws {
        let disk=IumrahAIStorage()
        let store=IumrahAIStore.session(storage:disk)
        precondition(store.restoring)
        precondition(store.importReviewedDraft("Not paired",scope:disk.scope) == .refused)
        store.restore()
        await idle(store)
        store.pair("late")
        await Task.yield()
        store.cancelPairing()
        try? await Task.sleep(for:.milliseconds(120))
        precondition(!store.paired && !store.connecting && disk.grant==nil)
        store.pair("fail")
        await idle(store)
        precondition(!store.paired && store.notice=="invalid_code")
        store.pair("code")
        await idle(store)
        precondition(store.paired && !store.historyEnabled && disk.enabled==false && disk.file==nil)
        await store.refreshAccess()
        precondition(store.modelReady==false)
        await store.refreshAccess(automatic:true)
        let automaticChecks=await IumrahAIConnection.shared.checks
        precondition(automaticChecks==1)
        let initialID = store.dialog.id
        let reviewed = "Ташкент, 7 дней. Сравните варианты."
        precondition(store.importReviewedDraft(reviewed,scope:"wrong") == .refused && store.dialog.id == initialID)
        precondition(store.importReviewedDraft(" ",scope:disk.scope) == .refused)
        precondition(store.importReviewedDraft(String(repeating:"Я", count:3001),scope:disk.scope) == .refused)
        precondition(store.importReviewedDraft(reviewed,scope:disk.scope) == .inserted && store.dialogs.count == 1)
        let fresh = store.dialog.id
        store.setDraft("old input callback",in:initialID)
        precondition(fresh != initialID && store.canUndoDraftImport(in:fresh) && store.draft == reviewed)
        store.undoDraftImport(in:fresh)
        precondition(store.draft.isEmpty && store.dialogs.count == 1)
        store.draft="prior draft"
        precondition(store.importReviewedDraft(reviewed,scope:disk.scope) == .inserted)
        precondition(store.dialogs.count == 2 && store.dialog.turns.isEmpty && store.draft(in:fresh) == "prior draft")
        let undoID = store.dialog.id
        store.undoDraftImport(in:fresh)
        precondition(store.dialog.id == undoID && store.draft == reviewed)
        store.undoDraftImport(in:undoID)
        precondition(store.dialog.id == fresh && store.draft == "prior draft" && store.dialogs.count == 1)
        precondition(store.importReviewedDraft(reviewed,scope:disk.scope) == .inserted)
        store.draft = "user edit"
        store.undoDraftImport(in:store.dialog.id)
        let sent = await IumrahAIConnection.shared.requests.count
        precondition(store.draft == "user edit" && store.hasImportedDraft(in:store.dialog.id) && !store.canUndoDraftImport(in:store.dialog.id) &&
                     disk.file == nil && sent == 0 && store.dialog.turns.isEmpty)
        print("PASS reviewed Smart draft: paired scope, limits, fresh chat, late IME, undo, edits, no transport or disk writes")
        store.reset()
        store.draft="earlier message"
        store.draft=String(repeating:"я",count:3001)
        store.send(locale:"ru")
        precondition(store.draftIssue=="invalid" && store.running == nil && !store.canSend && store.dialog.turns.isEmpty)
        store.draft="a\u{0008}b"
        precondition(store.draftIssue=="invalid_chars" && !store.canSend)
        store.draft=String(repeating:"x",count:160000)
        precondition(!store.canSend && store.draft.utf8.count==32768)
        store.draft=String(repeating:"x",count:32767)+"🕌"
        precondition(store.draft.utf8.count==32767)
        store.draft=String(repeating:"Я",count:3000)
        precondition(store.canSend)

        await IumrahAIConnection.shared.delay()
        let check=Task { await store.refreshAccess() }
        try? await Task.sleep(for:.milliseconds(15))
        store.draft="pause"
        store.send(locale:"ru")
        try? await Task.sleep(for:.milliseconds(15))
        store.stop()
        precondition(store.dialog.turns.last?.text=="early")
        store.draft="hotel"
        store.send(locale:"ru")
        await idle(store)
        await check.value
        try? await Task.sleep(for:.milliseconds(230))
        precondition(store.modelReady == true)
        precondition(store.dialog.turns.count==2 && store.dialog.turns.first?.error=="cancelled")
        precondition(store.dialog.turns.first?.text=="early")
        precondition(store.dialog.turns.last?.complete==true && store.dialog.turns.last?.text=="OK")
        store.draft="черновик"
        store.send(locale:"ru",city:"Makkah",label:"Мекка")
        await idle(store)
        let direct=await IumrahAIConnection.shared.requests.last!
        precondition(direct.messages.isEmpty && direct.city=="Makkah")
        precondition(store.draft=="черновик" && disk.file==nil && disk.writes==0)
        store.setHistoryEnabled(true)
        precondition(disk.enabled==true && disk.file != nil)

        let firstID=store.dialog.id, anchor=store.dialog.turns[1].id
        store.setReadingID(anchor,in:firstID)
        store.newDialog()
        let secondID=store.dialog.id
        precondition(firstID != secondID && store.draft.isEmpty && store.dialog.turns.isEmpty)
        store.setDraft("late IME",in:firstID)
        precondition(store.draft.isEmpty && store.draft(in:firstID)=="late IME")
        store.setDraft("черновик",in:firstID)
        store.draft="  second\n   dialog  "
        precondition(store.dialog.title=="second dialog")
        store.setReadingID(anchor,in:firstID)
        precondition(store.dialog.readingID==nil)
        store.selectDialog(firstID)
        precondition(store.draft=="черновик" && store.dialog.readingID==anchor)
        store.selectDialog(secondID)
        precondition(store.draft=="  second\n   dialog  ")
        store.draft="pause"
        store.send(locale:"ru")
        store.draft="draft B"
        store.selectDialog(firstID)
        precondition(store.running==nil && store.generatingDialogID==secondID && !store.canSend)
        store.send(locale:"ru",city:"Makkah",label:"Мекка")
        store.stop()
        precondition(store.generatingDialogID==secondID)
        precondition(IumrahAIStore.session(storage:disk) === store)
        await idle(store)
        let otherRequest=await IumrahAIConnection.shared.requests.last!
        precondition(otherRequest.messages.map(\.text)==["pause"])
        precondition(store.dialog.id==firstID && store.dialog.turns.count==3 && store.draft=="черновик")
        precondition(store.dialogs.first?.turns.last?.text=="earlylate" && store.dialogs.first?.id==secondID)
        store.suspend()
        precondition(!store.paired && store.dialog.turns.isEmpty && store.draft.isEmpty && disk.grant != nil)
        let different=IumrahAIStore.session(storage:IumrahAIStorage())
        different.restore()
        await idle(different)
        precondition(!different.paired && different.dialog.turns.isEmpty && different.draft.isEmpty)
        let second=IumrahAIStore.session(storage:disk)
        second.restore()
        await idle(second)
        precondition(second.paired && second.historyEnabled && second.dialogs.count==2)
        precondition(second.dialog.id==firstID && second.dialog.readingID==anchor)
        precondition(second.dialog.turns.count==3 && second.draft=="черновик")
        second.selectDialog(secondID)
        precondition(second.draft=="draft B" && second.dialog.turns.last?.text=="earlylate")
        second.selectDialog(firstID)
        second.setReadingID(nil,in:firstID)
        precondition(second.dialog.readingID==nil)
        second.draft="error"
        second.send(locale:"ru")
        await idle(second)
        precondition(second.dialog.turns.last?.error=="provider_off" && second.dialog.turns.last?.text=="partial")
        let next=await IumrahAIConnection.shared.requests.last!
        precondition(next.messages.map(\.text)==["hotel","OK","error"])
        second.draft="next"
        second.retry(locale:"ru")
        await idle(second)
        precondition(second.draft=="next" && second.dialog.turns.count==4)
        precondition(second.dialog.turns.last?.id==next.runId && second.dialog.turns.last?.text=="OK")
        let retry=await IumrahAIConnection.shared.requests.last!
        precondition(retry.runId != next.runId && retry.messages.map(\.text)==next.messages.map(\.text))

        second.renameDialog(firstID,to:"  Май  с семьёй  ")
        precondition(second.dialog.title=="Май с семьёй")
        second.renameDialog(firstID,to:String(repeating:"x",count:71))
        precondition(second.dialog.title=="Май с семьёй")
        second.draft="alternate"
        second.send(locale:"ru")
        await idle(second)
        let original=second.dialog.turns.last!
        second.setFeedback(true,for:original.id)
        second.draft="retained"
        second.regenerate(locale:"ru")
        precondition(second.running==original.id)
        await idle(second)
        let replacement=second.dialog.turns.last!
        precondition(replacement.id==original.id && replacement.variantIndex==1 && replacement.variantCount==2)
        precondition(replacement.feedback==nil && replacement.text=="variant 2" && second.draft=="retained")
        let regenerated=await IumrahAIConnection.shared.requests.last!
        precondition(!String(decoding:try! JSONEncoder().encode(regenerated),as:UTF8.self).contains("Май с семьёй"))
        precondition(!regenerated.messages.map(\.text).contains("variant 1"))
        precondition(regenerated.messages.map(\.text).filter{$0=="alternate"}.count==1)
        second.setFeedback(false,for:original.id)
        second.selectVariant(0,for:original.id)
        precondition(second.dialog.turns.last?.text=="variant 1" && second.dialog.turns.last?.feedback==true)
        second.setFeedback(nil,for:original.id)
        second.selectVariant(1,for:original.id)
        precondition(second.dialog.turns.last?.feedback==false)
        second.suspend()
        second.restore()
        await idle(second)
        precondition(second.dialog.title=="Май с семьёй")
        precondition(second.dialog.turns.last?.feedback==false && second.dialog.turns.last?.variantIndex==1)
        print("PASS local title survives restore, independent of provider input")
        second.selectVariant(0,for:original.id)
        precondition(second.dialog.turns.last?.feedback==nil)
        second.draft="burst"
        let before=second.revision
        second.send(locale:"ru")
        await idle(second)
        precondition(second.dialog.turns.last?.text==String(repeating:"Я",count:512)+"!")
        precondition(second.revision-before<50)
        let burst=await IumrahAIConnection.shared.requests.last!
        precondition(burst.messages.map(\.text)==["hotel","OK","error","OK","alternate","variant 1","burst"])

        second.draft="pause"
        second.send(locale:"ru")
        try? await Task.sleep(for:.milliseconds(75))
        precondition(second.dialog.turns.last?.text=="early")
        second.selectDialog(secondID)
        IumrahAIStore.backgroundSession()
        precondition(second.generatingDialogID==nil)
        second.selectDialog(firstID)
        precondition(second.dialog.turns.last?.error=="cancelled")
        second.retry(locale:"ru")
        let retryID=second.running
        precondition(retryID==second.dialog.turns.last?.id)
        second.selectDialog(secondID)
        second.deleteDialog(firstID)
        second.setDraft("stale",in:firstID)
        precondition(second.draft(in:firstID).isEmpty)
        await idle(second)
        precondition(second.dialog.id==secondID && second.dialogs.count==1 && second.draft=="draft B")
        second.draft="important"
        disk.failWrite=true
        second.persist()
        precondition(second.notice=="storage")
        disk.failWrite=false
        second.persist()
        precondition(second.notice==nil)
        second.setHistoryEnabled(false)
        precondition(!second.historyEnabled && disk.enabled==false && disk.file==nil)
        second.persist()
        try? await Task.sleep(for:.milliseconds(250))
        precondition(second.draft=="important" && second.dialogs.count==1 && disk.file==nil)
        IumrahAIStore.suspendSession()
        precondition(second.dialog.turns.isEmpty && !second.paired)
        let empty=IumrahAIStore.session(storage:disk)
        empty.restore()
        await idle(empty)
        precondition(empty.paired && !empty.historyEnabled && empty.draft.isEmpty && empty.dialog.turns.isEmpty)
        empty.suspend()

        // Exact unversioned v1 JSON after decryption, including a run interrupted by process death.
        disk.enabled=nil
        disk.file=Data(#"{"draft":"saved","turns":[{"id":"answer","question":"old","text":"result","complete":true},{"id":"partial","question":"new","text":"part","complete":false}]}"#.utf8)
        let recovered=IumrahAIStore(storage:disk)
        recovered.restore()
        await idle(recovered)
        precondition(recovered.historyEnabled && recovered.dialogs.count==1 && recovered.draft=="saved")
        precondition(disk.enabled==true)
        precondition(recovered.dialog.turns.first?.text=="result" && recovered.dialog.turns.last?.error=="incomplete")
        recovered.setReadingID("answer",in:recovered.dialog.id)
        recovered.persist()
        let archive=try JSONDecoder().decode(AIHistory.self,from:disk.file!)
        precondition(archive.dialogs[0].readingID=="answer" && archive.dialogs[0].turns==recovered.dialog.turns)
        recovered.reset()
        precondition(recovered.dialog.turns.isEmpty && disk.file==nil)
        recovered.setHistoryEnabled(false)
        for _ in 1..<AIHistory.maxDialogs { recovered.newDialog() }
        recovered.draft = "do not overwrite"
        let retainedIDs=recovered.dialogs.map(\.id)
        precondition(recovered.importReviewedDraft(reviewed,scope:disk.scope) == .full)
        precondition(recovered.draft == "do not overwrite" && recovered.dialogs.map(\.id) == retainedIDs)
        print("PASS full archive preserves old chats and draft during Smart handoff")
        recovered.newDialog()
        precondition(recovered.notice=="history_full" && recovered.dialogs.map(\.id)==retainedIDs)
        recovered.reset()
        for i in 0..<AIHistory.maxTurns {
            recovered.draft=String(i)
            recovered.send(locale:"ru")
            await idle(recovered)
        }
        let capped=await IumrahAIConnection.shared.requests.last!
        precondition(capped.messages.count==9 && capped.messages.first?.text==String(AIHistory.maxTurns-5))
        recovered.draft="limit"
        recovered.send(locale:"ru")
        precondition(!recovered.canSend && recovered.draftIssue=="history_full" && recovered.draft=="limit")
        precondition(recovered.dialog.turns.count==AIHistory.maxTurns && recovered.dialog.turns.first?.question=="0")
        for _ in 1..<AIHistory.maxVariants { recovered.regenerate(locale:"ru"); await idle(recovered) }
        recovered.regenerate(locale:"ru")
        precondition(recovered.notice=="history_full" && recovered.running==nil)
        precondition(recovered.dialog.turns.last?.variantCount==AIHistory.maxVariants)
        recovered.reset()
        for i in 0..<80 {
            if i==60 { recovered.newDialog() } // Force a second chat before the byte budget is full.
            recovered.draft="large"
            if !recovered.canSend { break }
            recovered.send(locale:"ru")
            await idle(recovered)
        }
        precondition(!recovered.canSend && recovered.dialogs.count==2 && recovered.draftIssue=="history_full")
        recovered.reset()
        recovered.draft="large"
        recovered.send(locale:"ru")
        await idle(recovered)
        recovered.draft=" уточнение "
        recovered.send(locale:"ru")
        await idle(recovered)
        let continuation=await IumrahAIConnection.shared.requests.last!
        precondition(continuation.messages.count == 3 && continuation.messages[0].text == "large")
        precondition(continuation.messages[1].text.contains("[…]") && continuation.messages[1].text.utf8.count <= 6000)
        let multilingual = "Первая строка" + String(repeating: "م🧑🏽‍🦽", count: 900) + "Последнее уточнение"
        let excerpt = AITurnRequest.excerpt(multilingual)
        precondition(excerpt.hasPrefix("Первая строка") && excerpt.hasSuffix("Последнее уточнение") &&
            excerpt.utf8.count <= 6000 && !excerpt.contains("�"))
        print("PASS follow-up after 64 KB answer, bounded excerpts and grapheme boundaries")
        recovered.reset()
        recovered.setHistoryEnabled(true)
        recovered.send(locale:"ru",city:"Madinah",label:"Медина")
        await idle(recovered)
        let deck = recovered.dialog.turns.last!
        recovered.setHotelOrder("stars",positions:[1,0],turnID:deck.id,variant:0,chat:recovered.dialog.id)
        recovered.setHotelOrder("stars",positions:[0,0],turnID:deck.id,variant:0,chat:recovered.dialog.id)
        recovered.persist()
        recovered.suspend()
        recovered.restore()
        await idle(recovered)
        precondition(recovered.dialog.turns.last?.orderedHotels.map(\.name) == ["Noor","Safa"])
        recovered.draft="А второй?"
        recovered.send(locale:"ru")
        await idle(recovered)
        let afterSort=await IumrahAIConnection.shared.requests.last!
        precondition(afterSort.messages.count == 3 && afterSort.messages[0].text == "Медина")
        let projected = afterSort.messages[1].text
        precondition(projected.range(of:"Noor")!.lowerBound < projected.range(of:"Safa")!.lowerBound &&
            !projected.contains("private-id") && projected.contains("Madinah"))
        print("PASS public catalogue follow-up retains re-sorted order across restore, no IDs")
        recovered.reset()
        recovered.draft="local"
        recovered.persist()
        await IumrahAIConnection.shared.revoke()
        await recovered.refreshAccess()
        precondition(!recovered.paired && disk.grant == nil && disk.file==nil && recovered.dialog.turns.isEmpty)
        disk.grant=AIGrant(token:String(repeating:"X",count:43),expiresAt:1)
        recovered.restore()
        await idle(recovered)
        precondition(!recovered.paired && disk.grant == nil && recovered.notice == "unpaired")
        recovered.pair("code")
        await idle(recovered)
        recovered.setHistoryEnabled(true)
        recovered.draft="revoked"
        recovered.send(locale:"ru")
        await idle(recovered)
        precondition(!recovered.paired && recovered.notice=="unpaired" && disk.grant==nil && disk.file==nil)
        recovered.pair("code")
        await idle(recovered)
        recovered.setHistoryEnabled(true)
        recovered.draft="server-cancel"
        recovered.send(locale:"ru")
        await idle(recovered)
        for _ in 1...100 where recovered.paired { try await Task.sleep(for:.milliseconds(5)) }
        precondition(!recovered.paired && disk.grant==nil && disk.file==nil)
        recovered.pair("code")
        await idle(recovered)
        recovered.draft="pause"
        recovered.send(locale:"ru")
        recovered.clearSession()
        try? await Task.sleep(for:.milliseconds(220))
        precondition(!recovered.paired && disk.grant==nil && disk.file==nil)
        disk.grant=AIGrant(token:String(repeating:"Y",count:43),expiresAt:Int(Date().timeIntervalSince1970)+100)
        disk.slow=true
        recovered.restore()
        await Task.yield()
        recovered.suspend()
        try? await Task.sleep(for:.milliseconds(170))
        precondition(!recovered.paired && recovered.dialog.turns.isEmpty)
        let disk2=IumrahAIStorage()
        let planner=IumrahAIStore(storage:disk2)
        planner.restore()
        await idle(planner)
        planner.pair("code")
        await idle(planner)
        await planner.refreshAccess()
        precondition(planner.modelReady==false)
        planner.setHistoryEnabled(true)
        planner.draft="UNSENT"
        let tripID=planner.dialog.id
        var edit=AIJourneyEditor()
        edit.origin="SKD"
        edit.budget="1 875"
        edit.budgetScope = .person
        edit.hotelName="Demo · Wadi"
        edit.start=AIJourneyDays.date("2097-03-01")
        edit.end=AIJourneyDays.date("2097-03-07")
        let plan=edit.query(on:Date())!
        planner.plan(plan,label:"Manual",locale:"ru",in:tripID)
        await idle(planner)
        let first=planner.dialog.turns.last!
        precondition(planner.modelReady==false && planner.draft=="UNSENT")
        precondition(first.manualQuery==plan && first.journey?.revision==1)
        let recheck=AIJourneyEditor(first.journey?.fields)
        precondition(recheck.budget == "1875" && recheck.budgetScope == .person)
        precondition(recheck.hotelName == "Demo · Wadi" && recheck.query(on:Date()) == plan)
        let firstRequest=await IumrahAIConnection.shared.requests.last!
        precondition(firstRequest.travel?.query==plan && firstRequest.travel?.context==nil)
        precondition(firstRequest.messages.count==1 && firstRequest.messages.first?.text=="Manual")
        planner.regenerate(locale:"ru")
        await idle(planner)
        precondition(planner.dialog.turns.last?.variantCount==2 && planner.dialog.activeJourney?.revision==2)
        planner.selectVariant(0,for:first.id)
        precondition(planner.dialog.activeJourney?.revision==1)
        planner.plan(plan,label:"Retry",locale:"ru",in:tripID)
        await idle(planner)
        precondition(planner.dialog.turns.last?.error=="timeout" && planner.dialog.turns.last?.journey==nil)
        precondition(planner.dialog.activeJourney?.revision==1)
        planner.retry(locale:"ru")
        await idle(planner)
        let repeated=await IumrahAIConnection.shared.requests.last!
        precondition(repeated.travel?.query==plan && repeated.travel?.context==first.journey?.context)
        precondition(planner.dialog.activeJourney?.revision==4)
        planner.plan(plan,label:"stopped",locale:"ru",in:tripID)
        try? await Task.sleep(for:.milliseconds(20))
        planner.stop()
        try? await Task.sleep(for:.milliseconds(170))
        precondition(planner.dialog.activeJourney?.revision==4 && planner.dialog.turns.last?.journey==nil)
        planner.newDialog()
        planner.plan(plan,label:"wrong conversation",locale:"ru",in:tripID)
        precondition(planner.running==nil && planner.dialog.turns.isEmpty)
        planner.draft="separate"
        planner.send(locale:"ru")
        await idle(planner)
        let isolated=await IumrahAIConnection.shared.requests.last!
        precondition(isolated.travel?.context==nil && isolated.travel?.query==nil)
        planner.selectDialog(tripID)
        planner.draft="change"
        planner.send(locale:"ru")
        await idle(planner)
        let follow=await IumrahAIConnection.shared.requests.last!
        precondition(follow.travel?.context==planner.dialog.activeJourney?.context && follow.travel?.query==nil)
        precondition(follow.messages.allSatisfy { $0.text != "stopped" && $0.text != "UNSENT" })
        let encoded=try JSONEncoder().encode(follow)
        precondition(encoded.count<=32768)
        planner.persist()
        let loaded=try JSONDecoder().decode(AIHistory.self,from:disk2.file!)
        precondition(loaded.dialogs[loaded.selectedIndex].activeJourney?.revision==4)
        print("PASS travel draft • manual without model, variants, timeout/retry, cancellation, cross-chat isolation and follow-ups")

        planner.newDialog()
        planner.draft="nav"
        planner.send(locale:"ru")
        await idle(planner)
        let proposed=planner.dialog.turns.last!
        precondition(proposed.complete && proposed.suggestion?.kind == .trips && proposed.bookingID == nil)
        planner.regenerate(locale:"ru")
        await idle(planner)
        precondition(planner.dialog.turns.last?.suggestion?.kind == .care)
        planner.selectVariant(0,for:proposed.id)
        planner.persist()
        let savedNav=try JSONDecoder().decode(AIHistory.self,from:disk2.file!)
        precondition(savedNav.dialogs[savedNav.selectedIndex].turns.last?.suggestion == proposed.suggestion)
        for corrupt in [0,1,2] {
            var entry=proposed
            if corrupt == 0 { entry.finish("timeout") }
            if corrupt == 1 { entry.present([]) }
            if corrupt == 2 { entry.presentJourney(first.journey!) }
            entry.presentBooking("IUM-2027-ABCDEFG")
            let repaired=try JSONDecoder().decode(AIAnswer.self,from:JSONEncoder().encode(entry))
            precondition(repaired.suggestion==nil && repaired.bookingID==nil)
        }
        planner.draft="nav-error"
        planner.send(locale:"ru")
        await idle(planner)
        let outgoing=await IumrahAIConnection.shared.requests.last!
        let bytes=try JSONEncoder().encode(outgoing)
        precondition(!String(decoding:bytes,as:UTF8.self).contains("suggestion"))
        precondition(outgoing.messages.map(\.text)==["nav","Open a screen","nav-error"])
        precondition(planner.dialog.turns.last?.error=="timeout" && planner.dialog.turns.last?.suggestion==nil)
        planner.draft="nav-stop"
        planner.send(locale:"ru")
        for _ in 0..<500 {
            if await IumrahAIConnection.shared.hasSuggestion() { break }
            try await Task.sleep(for:.milliseconds(2))
        }
        let paused=await IumrahAIConnection.shared.hasSuggestion()
        precondition(paused && planner.dialog.turns.last?.suggestion==nil)
        planner.stop()
        await IumrahAIConnection.shared.resumeSuggestion()
        planner.draft="after cancel"
        planner.send(locale:"ru")
        await idle(planner)
        let lastTwo=planner.dialog.turns.suffix(2)
        precondition(lastTwo.first?.error=="cancelled" && lastTwo.last?.text=="OK")
        precondition(lastTwo.allSatisfy { $0.suggestion==nil && $0.bookingID==nil })
        print("PASS suggestions • success only, variant and archive isolation, delayed completion after stop, no automatic booking")
        print("PASS Swift history, v1 migration, independent drafts and anchors, account isolation, cancellation, variants, local ratings, coalescing, limits, opt-out, expiry and revocation")
    }
}
'''
with tempfile.TemporaryDirectory() as temp:
    tmp=Path(temp)
    (tmp/'App.swift').write_text(text.replace('import SwiftUI',support))
    subprocess.run(['swiftc','-swift-version','5','-D','IUMRAH_AI_PILOT','-parse-as-library',
        str(src/'Chat/IumrahAIJourney.swift'),str(src/'Chat/IumrahAIProtocol.swift'),str(src/'Catalog/IumrahAIHotel.swift'),
        str(tmp/'App.swift'),'-o',str(tmp/'test')],check=True)
    subprocess.run([str(tmp/'test')],check=True,timeout=40)
