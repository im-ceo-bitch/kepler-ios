"""Compile the production retry journal and exercise durability with synthetic keys only."""
import subprocess, tempfile
from pathlib import Path
root = Path(__file__).resolve().parents[1]
source = root/'Sources/Services/CareAttemptJournal.swift'
model = (root/'Sources/Models/IumrahCareRequestModels.swift').read_text()
view = (root/'Sources/Views/Home/IumrahCareRequestView.swift').read_text()
assert 'var clientRequestID: String?' in model
assert view.index('reserve(fingerprint)') < view.index('request.clientRequestID = attempt') < view.index('service.submit(') < view.index('guard result.ok') < view.index('acknowledge(fingerprint')
with tempfile.TemporaryDirectory() as directory:
    main=Path(directory)/'Recovery.swift'
    main.write_text(r'''
import Foundation
@main struct Recovery {
    static func main() async throws {
        let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let journal = CareAttemptJournal(folder: dir)
        let first = String(repeating: "a", count: 64)
        let other = String(repeating: "b", count: 64)
        var attempts = Set<String>()
        try await withThrowingTaskGroup(of:String.self) { group in
            for _ in 1...32 { group.addTask { try await journal.reserve(first) } }
            for try await id in group { attempts.insert(id) }
        }
        precondition(attempts.count == 1)
        let id = attempts.first!
        let restarted = CareAttemptJournal(folder: dir)
        let recovered = try await restarted.reserve(first)
        let changed = try await restarted.reserve(other)
        precondition(recovered == id && changed != id && UUID(uuidString: id) != nil)
        try await restarted.acknowledge(first, id: id)
        let next = try await restarted.reserve(first)
        precondition(next != id)
        try await restarted.acknowledge(first, id: id)
        let same = try await restarted.reserve(first)
        precondition(same == next)
        try Data("invalid".utf8).write(to:dir.appendingPathComponent(first))
        do { _ = try await restarted.reserve(first); fatalError("corrupt journal rotated key") }
        catch let e as CocoaError { precondition(e.code == .fileReadCorruptFile) }
        do { _ = try await restarted.reserve("../invalid"); fatalError("invalid key") }
        catch let e as CocoaError { precondition(e.code == .fileWriteInvalidFileName) }
        print("PASS 32 concurrent reserves, reopen after lost reply, changed input, ack, stale ack, corrupt file, invalid key")
    }
}
''')
    executable=Path(directory)/'recovery'
    subprocess.run(['swiftc','-swift-version','5',str(source),str(main),'-o',str(executable)],check=True)
    subprocess.run([str(executable),directory],check=True)
