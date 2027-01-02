#!/usr/bin/env python3
"""Run actual preference, credential and UI memory methods with Swift on Linux.
The Keychain and UI bindings are test doubles. No Apple SDK or saved data needed.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
import re
import subprocess

src = Path(__file__).resolve().parents[1] / "Sources/Intelligence"
storage = (src/"Chat/IumrahAIStorage.swift").read_text()
protocol = (src/"Chat/IumrahAIProtocol.swift").read_text()
memory = (src/"Companion/CompanionMemory07.swift").read_text()
policy = (src/"Companion/CompanionPolicy07.swift").read_text()
# Leave the authentication and mutation checks intact. The scope in the test
# uses a literal namespace rather than installing identifiers on this machine.
storage = (storage[storage.index("struct IumrahAIStorage:"):storage.index("    init(account:")] +
           storage[storage.index("    private var credential:"):storage.index("    private func file()")] + "}\n")
prefs = policy[policy.index("struct CompanionPreferences07:"):policy.index("    func editor(")] + "}\n"
memory = memory.replace("import SwiftUI", "import Foundation")
wire = "\n".join(re.search(r"(?ms)^struct " + n + r"\b.*?^\}",protocol).group() for n in ("AIGrant", "AIFailure"))
assert "kSecAttrAccessibleWhenUnlockedThisDeviceOnly" in storage
assert "UserDefaults" not in prefs + memory and "URLSession" not in memory
assert "SecItemAdd(" not in storage.split("func setCompanion",1)[1].split("private func put",1)[0]
mocks = r"""
import Foundation
typealias CFDictionary = [String:Any]
typealias CFTypeRef = Any
let kSecClass="class", kSecClassGenericPassword="generic", kSecAttrService="service", kSecAttrAccount="account"
let kSecValueData="payload", kSecReturnData="read", kSecAttrAccessible="protection"
let kSecAttrAccessibleWhenUnlockedThisDeviceOnly="unlocked-device"
let errSecSuccess=0, errSecDuplicateItem=1, errSecItemNotFound=2, failed=3
enum Device {
    static var bytes: [String:Data] = [:]
    static var denyRead = false, denyWrite = false, removeBeforeUpdate = false
    static var creates = 0
    static func key(_ query: CFDictionary) -> String {
        precondition(query[kSecClass] as? String == kSecClassGenericPassword)
        precondition(query[kSecAttrService] as? String == "app.iumrah.ai.pilot.v1")
        return query[kSecAttrAccount] as! String
    }
    static func object(_ scope: String) throws -> [String:Any] {
        try JSONSerialization.jsonObject(with: bytes[scope]!) as! [String:Any]
    }
}
func SecItemAdd(_ query: CFDictionary,_ result: UnsafeMutablePointer<Any?>?) -> Int {
    let key = Device.key(query)
    guard Device.bytes[key] == nil else { return errSecDuplicateItem }
    precondition(query[kSecAttrAccessible] as? String == kSecAttrAccessibleWhenUnlockedThisDeviceOnly)
    Device.creates += 1
    Device.bytes[key] = query[kSecValueData] as? Data
    return errSecSuccess
}
func SecItemCopyMatching(_ query: CFDictionary,_ result: inout Any?) -> Int {
    guard !Device.denyRead else { return failed }
    guard let bytes = Device.bytes[Device.key(query)] else { return errSecItemNotFound }
    result = bytes
    return errSecSuccess
}
func SecItemUpdate(_ query: CFDictionary,_ fields: CFDictionary) -> Int {
    let key = Device.key(query)
    if Device.removeBeforeUpdate { Device.bytes[key] = nil; Device.removeBeforeUpdate = false }
    guard Device.bytes[key] != nil else { return errSecItemNotFound }
    guard !Device.denyWrite else { return failed }
    Device.bytes[key] = fields[kSecValueData] as? Data
    return errSecSuccess
}
func SecItemDelete(_ query: CFDictionary) -> Int {
    Device.bytes.removeValue(forKey: Device.key(query)) == nil ? errSecItemNotFound : errSecSuccess
}

protocol ObservableObject: AnyObject {}
@propertyWrapper struct Published<Value> { var wrappedValue: Value }
struct Binding<T> {
    let get: () -> T
    let set: (T) -> Void
    var wrappedValue: T {
        get { get() }
        nonmutating set { set(newValue) }
    }
}
struct TripFeed07Scope { let namespace: String }
enum CompanionPolicy07 { struct Reason { let stamp: String } }
enum IumrahTravelWalletVault {
    static func scope(account:String,booking:String) -> String { String((account + booking).hashValue) }
}
@MainActor final class IumrahAIStore {
    let companionStorage07: IumrahAIStorage
    var selected = "one"
    var grant: AIGrant?
    init(_ storage: IumrahAIStorage, _ grant: AIGrant?) {
        self.companionStorage07 = storage
        self.grant = grant
    }
    func voiceGrant(in chat: String) -> AIGrant? {
        guard chat == selected, let grant, grant.valid else { return nil }
        return grant
    }
}
"""

exercise = r"""
import Foundation
@main struct Exercise {
    @MainActor static func main() throws {
        let expiry = Int(Date().timeIntervalSince1970) + 1200
        let a = AIGrant(token:String(repeating:"a",count:43),expiresAt:expiry)
        let b = AIGrant(token:String(repeating:"b",count:43),expiresAt:expiry)
        let rotated = AIGrant(token:a.token,expiresAt:expiry+600)
        let expired = AIGrant(token:a.token,expiresAt:expiry-1201)
        let disk = IumrahAIStorage(scope:"test08-" + UUID().uuidString)
        let second = IumrahAIStorage(scope:"other")
        let off = CompanionPreferences07()
        var on = off
        on.enabled = true
        on.origin = "TAS"
        on.direct = true
        on.minimumStars = 4
        on.mute(String(repeating:"e",count:64),now:Date(timeIntervalSince1970:1_800_000_000))
        func isCurrent(_ storage:IumrahAIStorage, _ grant:AIGrant, _ expected:CompanionPreferences07,
                       _ history:Bool? = nil) throws {
            let value = try storage.companionPreferences(for:grant)
            precondition(value == expected)
            let record = try Device.object(storage.scope)
            precondition(record["historyEnabled"] as? Bool == history)
            if expected == off { precondition(record["companion"] == nil) }
            else {
                let stored = record["companion"] as! [String:Any]
                precondition(Set(stored.keys).isSubset(of:["enabled","origin","direct","minimumStars","snoozed","until"]))
            }
        }
        func rejected(_ grant:AIGrant) throws {
            let original = Device.bytes
            do { _ = try disk.companionPreferences(for:grant); preconditionFailure() }
            catch let failure as AIFailure { precondition(failure.code == "unpaired") }
            do { try disk.setCompanion(on,for:grant); preconditionFailure() }
            catch let failure as AIFailure { precondition(failure.code == "unpaired") }
            do { try disk.setCompanion(off,for:grant); preconditionFailure() }
            catch let failure as AIFailure { precondition(failure.code == "unpaired") }
            precondition(Device.bytes == original)
        }
        try rejected(a)
        // Legacy credential without either preference must remain readable.
        Device.bytes[disk.scope] = try JSONEncoder().encode(a)
        try isCurrent(disk,a,off,nil)
        try disk.setCompanion(on,for:a)
        try isCurrent(disk,a,on,nil)
        try disk.save(a,historyEnabled:true)
        try isCurrent(disk,a,on,true)
        try disk.save(a,historyEnabled:false)
        try isCurrent(disk,a,on,false)
        try second.save(b,historyEnabled:true)
        try isCurrent(second,b,off,true)
        try rejected(b)
        try rejected(expired)
        try rejected(rotated)
        print("PASS legacy credential, opt-in retained on history toggle, account partition, expired and mismatched grants")

        let store = IumrahAIStore(disk,a)
        let memory = CompanionMemory07(store:store,chat:"one")
        memory.restore()
        precondition(memory.loaded && memory.current && !memory.failed && memory.choice == on)
        let toggle = memory.bind(\.enabled)
        toggle.wrappedValue = false
        precondition(!memory.choice.enabled && memory.choice.snoozed.isEmpty && memory.choice.until == nil)
        precondition(memory.choice.direct && memory.choice.origin == "TAS")
        try isCurrent(disk,a,memory.choice,false)
        memory.update { $0 = off }
        try isCurrent(disk,a,off,false)
        toggle.wrappedValue = true
        try isCurrent(disk,a,memory.choice,false)
        store.selected = "two"
        toggle.wrappedValue = false
        precondition(!memory.loaded && !memory.current && memory.choice == off)
        store.selected = "one"
        memory.restore()
        precondition(memory.loaded && memory.choice.enabled)
        // Even if a chat identifier is reused, old controls must neither reveal
        // prior choices nor overwrite a newly paired device.
        try disk.save(rotated, historyEnabled:false)
        store.grant = rotated
        toggle.wrappedValue = true
        precondition(!memory.loaded && !memory.current && memory.choice == off)
        try isCurrent(disk,rotated,off,false)
        try rejected(a)
        let rotatedView = CompanionMemory07(store:store,chat:"one")
        rotatedView.update { $0 = on }
        try isCurrent(disk,rotated,on,false)
        try disk.save(b,historyEnabled:false)
        store.grant = b
        rotatedView.update { $0 = on }
        precondition(!rotatedView.loaded && !rotatedView.current)
        try isCurrent(disk,b,off,false)
        try isCurrent(second,b,off,true)
        print("PASS reset, disable unsnoozes, chat switch, delayed binding after expiry rotation, fresh pairing clears preferences")

        let latest = CompanionMemory07(store:store,chat:"one")
        Device.denyRead = true
        latest.restore()
        precondition(!latest.loaded && latest.failed && !latest.choice.enabled)
        Device.denyRead = false
        latest.update { $0 = on }
        try isCurrent(disk,b,on,false)
        Device.denyWrite = true
        latest.update { $0.direct = false }
        precondition(!latest.loaded && latest.failed && !latest.choice.enabled)
        Device.denyWrite = false
        try isCurrent(disk,b,on,false)
        Device.denyWrite = true
        latest.update { $0.enabled = false }
        let reopened = CompanionMemory07(store:store,chat:"one")
        reopened.restore()
        precondition(!reopened.choice.enabled && reopened.choice == off)
        Device.denyWrite = false
        try disk.save(b,historyEnabled:true)
        let reopenedAgain = CompanionMemory07(store:store,chat:"one")
        reopenedAgain.restore()
        precondition(reopenedAgain.loaded && reopenedAgain.choice == off)
        reopenedAgain.update { $0 = on }
        try isCurrent(disk,b,on,true)
        print("PASS repeated failed opt-out survives reopening with a history toggle, explicit new consent restores access")
        try rejected(a)
        try isCurrent(disk,b,on,true)
        Device.denyRead = true
        reopenedAgain.update { $0.enabled = false }
        Device.denyRead = false
        let restored = CompanionMemory07(store:store,chat:"one")
        restored.restore()
        precondition(restored.loaded && restored.choice == off)
        restored.update { $0 = on }
        try isCurrent(disk,b,on,true)
        print("PASS denied Keychain read during opt-out, invalid old grant cannot veto new preferences")
        let creates = Device.creates
        Device.removeBeforeUpdate = true
        latest.update { $0 = on }
        precondition(latest.failed && !latest.loaded && !latest.choice.enabled && Device.bytes[disk.scope] == nil)
        latest.update { $0 = on }
        try rejected(b)
        precondition(Device.creates == creates)
        try disk.save(a,historyEnabled:true)
        try disk.setCompanion(on,for:a)
        try disk.forget()
        try disk.forget()
        try rejected(a)
        try isCurrent(second,b,off,true)
        precondition(Device.bytes.count == 1)
        print("PASS locked storage, failed write, deletion during update, idempotent forgetting, no credential resurrection by late preference writes")
        print("Host Swift with substituted Keychain, grant source and UI binding. Device Keychain and iOS UI not exercised.")
    }
}
"""

with TemporaryDirectory() as folder:
    tmp = Path(folder)
    (tmp/"Store.swift").write_text(mocks + wire + "\n" + storage + "\n" + prefs)
    (tmp/"Memory.swift").write_text(memory)
    (tmp/"Exercise.swift").write_text(exercise)
    binary = tmp/"preferences"
    subprocess.run(["swiftc","-swift-version","5","-warnings-as-errors","-D","IUMRAH_AI_PILOT",
                    *tmp.glob("*.swift"),"-o",binary],check=True)
    subprocess.run([binary],check=True,timeout=15)
