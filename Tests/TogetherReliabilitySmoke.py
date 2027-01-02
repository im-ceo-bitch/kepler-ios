"""Run production store and alert coordinator with confined files and fake Apple/HTTP dependencies."""
from pathlib import Path
import subprocess, tempfile

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / "Sources/Core"
# Only replace platform imports, unavailable Apple adapters and on-disk paths.
store = (ROOT / 'Sources/State/TogetherStore.swift').read_text()
alerts = (ROOT / 'Sources/Services/TogetherAlerts.swift').read_text()
sources = '\n'.join(line for line in (store+'\n'+alerts).splitlines() if not line.startswith('import '))
sources = sources.replace('FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)', '[URL(fileURLWithPath: CommandLine.arguments[1])]')
driver = r"""
import Foundation
@propertyWrapper struct Published<T> { var wrappedValue: T }
protocol ObservableObject {}
enum SHA256 { static func hash(data:Data) -> Data { data } }
enum IumrahFamilyPolicy {
    static func invite(_ key:String) -> Bool { key.count == 64 }
}
struct AppSettingsStore { enum Language { case russian } }
struct FamilyAccessError:Error {
    var code: String
    static let unavailable = Self(code: "FAMILY_UNAVAILABLE")
    static let invalid = Self(code: "INVALID_REQUEST")
    static let offline = Self(code: "OFFLINE")
    static func sanitized(_ error:Error) -> Self { error as? Self ?? .unavailable }
    func message(_ language: AppSettingsStore.Language) -> String { code }
}
struct FamilyInvitation {}
struct FamilyLocationCopy { var language: AppSettingsStore.Language; let denied="denied", timeout="timeout" }
enum FamilySenderPolicy { static func cleanLabel(_ s:String) -> String {s} }
struct FamilyAccessVault {
    func existing() -> String? { String(repeating:"a",count:64) }
    func forAcceptance() throws -> String {existing()!}
}
enum FamilyAccessRandom { static func secret() throws -> String { String(repeating:"b",count:64) } }
@MainActor final class IumrahAccountStore { var bearerToken:String?; var iumrahID:String? }
struct FamilyStopIntent: Hashable { var id:String; var key:String?; var until:Double
    init(room:String,key:String?,until:Double) {id=room;self.key=key;self.until=until}
}
@MainActor final class FamilyStopQueue {
    init(url:URL?){}
    func pending(for key:String)->Set<FamilyStopIntent> { [] }
    func set(_ item:FamilyStopIntent,pending:Bool,for owner:String){}
}
@MainActor final class TogetherPublisher {
    let roomID="unused", targets:[String]=[], background=false
    var onConfirmed: ((TogetherRoom)->Void)?
    var canResume: (()->Bool)?
    var validScope: (()->Bool)?
    var stopCommand: TogetherCommand { .init(op:"stop") }
    init?(room:TogetherRoom,auth:TogetherService.Credentials,hours:Int,targets:[String],battery:Bool,background:Bool){
        preconditionFailure("Viewing, opening and toggling notifications must never start the locator")
    }
    func begin(_ f:@escaping (FamilyAccessError?)->Void){}
    func valid(in room:TogetherRoom)->Bool {false}
    func reconcile(){}
    func accessInterrupted(){}
    func end(){}
}
@MainActor final class PushNotificationManager {
    static let shared = PushNotificationManager()
    enum Status { case allowed, denied }
    var authorizationStatus:Status = .allowed
    var isAuthorized:Bool { authorizationStatus == .allowed }
    let authorizationChecked=true
    var deviceToken:String? = String(repeating:"f",count:64)
    var lastError:String?
    func ensureAuthorizationForClientNotifications() async {}
}
@MainActor final class UNUserNotificationCenter {
    static func current()->UNUserNotificationCenter { .init() }
    struct Record { let identifier="i"; var request:Record {self}; var content:Record {self}; var userInfo:[AnyHashable:Any] {[:]} }
    func deliveredNotifications() async ->[Record]{[]}
    func removeDeliveredNotifications(withIdentifiers ids:[String]){}
}
@MainActor enum TogetherService {
    struct Credentials:Equatable { let token,guest:String? }
    static let ms=Date.now.timeIntervalSince1970*1000
    static let room=TogetherRoom(id:"party",bookingID:nil,me:"me",owner:"you",until:ms+300000,
        members:[.init(id:"me",name:"guest",sound:false,nearbyFrom:"you",nearbyAt:ms),.init(id:"you",name:"host",sound:false)])
    static var slow:String?
    static var sent:[TogetherCommand]=[]
    static var resume:CheckedContinuation<Void,Never>?
    static func send(_ cmd:TogetherCommand,credentials:Credentials) async throws -> TogetherResponse {
        sent.append(cmd)
        if cmd.op == slow { await withCheckedContinuation { resume=$0 } }
        if cmd.op=="push",cmd.enabled==false {precondition(credentials == Credentials(token:nil,guest:nil))}
        return .init(ok:true,claimed:nil,rooms:[room],room:room,code:nil,expiresAt:nil,host:nil,peer:nil,kind:"askNearby")
    }
    static func wait() async { while resume==nil { await Task.yield() } }
    static func release(){ let task=resume;resume=nil;slow=nil;task?.resume() }
}
"""
checks = r"""
@main struct Smoke {
    @MainActor static func main() async throws {
        let store=TogetherStore(), user=IumrahAccountStore(), alerts=TogetherAlerts.shared
        func setup(){store.configure(user,booking:nil,preview:false,language:.russian)}
        func sync(_ online:Bool=true) async { await alerts.synchronize(store,connected:online,locale:"ru") }
        setup()
        await store.refresh()
        precondition(store.hasMembership && !alerts.enabled)
        await sync()
        precondition(TogetherService.sent.map(\.op)==["list"])
        alerts.change(true,for:store)
        await sync()
        await sync()
        precondition(alerts.status == .active && TogetherService.sent.count==2)
        let revision=TogetherService.sent.last!.revision!
        PushNotificationManager.shared.deviceToken=String(repeating:"d",count:64)
        await sync()
        precondition(TogetherService.sent.count==3 && TogetherService.sent.last!.revision!>revision)
        let payload:[AnyHashable:Any]=["type":"family_together","eventID":UUID().uuidString]
        precondition(alerts.receive(payload,opened:true))
        precondition(!alerts.receive(payload,opened:true))
        let event=alerts.receipt!, previous=store.joined
        store.scan()
        try await store.open(event)
        precondition(store.sheet==nil && store.joined != previous && store.selected=="party")
        alerts.finish(event)
        TogetherService.slow="signal"
        let write=Task { await store.send(.init(op:"signal",roomID:"party",kind:"help")) }
        await TogetherService.wait()
        store.backgrounded()
        TogetherService.release()
        let updated=await write.value
        precondition(!updated && store.rooms.isEmpty)
        store.resumed()
        await store.refresh()
        precondition(store.room?.me=="me")
        TogetherService.slow="list"
        let pending=Task { await store.refresh() }
        await TogetherService.wait()
        store.connectionChanged(online:false)
        TogetherService.release()
        await pending.value
        precondition(store.rooms.isEmpty && store.hasMembership && store.error=="OFFLINE")
        store.connectionChanged(online:true)
        await store.refresh()
        precondition(store.room?.id=="party" && store.error==nil)
        TogetherService.slow="resolve"
        precondition(alerts.receive(["type":"family_together","eventID":UUID().uuidString],opened:true))
        let stale=alerts.receipt!
        let resolve=Task { try await store.open(stale) }
        await TogetherService.wait()
        user.iumrahID="owner"
        user.bearerToken="session"
        setup()
        await sync(false)
        TogetherService.release()
        do { try await resolve.value; preconditionFailure("late tap authorized") } catch {}
        precondition(!alerts.enabled && alerts.receipt==nil && store.rooms.isEmpty && !store.hasMembership)
        await sync()
        precondition(TogetherService.sent.last!.enabled==false && alerts.status == .idle)
        await store.refresh()
        alerts.change(true,for:store)
        await sync()
        PushNotificationManager.shared.authorizationStatus = .denied
        await sync()
        precondition(!alerts.enabled && TogetherService.sent.last!.enabled==false)
        print("PASS Family 08 cold route, token rotation, consent, throttling, interruption, late replies, logout and offline revocation")
    }
}
"""
with tempfile.TemporaryDirectory() as tmp:
    test = Path(tmp)/"StoreTest.swift"
    test.write_text(driver+sources+checks)
    files = [CORE/(k+'.swift') for k in ['FamilyGrant','TogetherModels','TogetherReliability']]
    exe = Path(tmp)/"test"
    subprocess.run(['swiftc','-swift-version','6',*files,test,'-o',exe],check=True)
    subprocess.run([exe,tmp],check=True,timeout=15)
