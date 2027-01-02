"""Use unmodified Swift decisions on the same artificial data as Kepler."""
import subprocess,tempfile
from pathlib import Path
tests=Path(__file__).resolve().parent
ai=tests.parent/"Sources/iumrah AI"
chat=ai/"Chat"
policy=(ai/"Companion/CompanionPolicy07.swift").read_text()
privacy=policy[policy.index('enum CompanionPrivacy08'):policy.index('/// These intents')]
models=(chat/'IumrahAIStore.swift').read_text().split('@MainActor\nfinal class IumrahAIStore:',1)[0].replace('import SwiftUI','import Foundation')+'\n#endif\n'
storage=(chat/'IumrahAIStorage.swift').read_text()
assert 'JSONEncoder().encode(Self.scrubDrafts(history))' in storage
assert 'let history = Self.scrubDrafts(decoded)' in storage
sanitize=storage[storage.index('    private static func scrubDrafts('):storage.index('    private func readSession()')]
probe=r'''
@main enum Archive {
''' +sanitize+r'''
    static func main() throws {
        let cases = try JSONDecoder().decode([String:[String]].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        var history = AIHistory()
        var good = AIAnswer(id:"first",question:"Schedule",city:nil)
        good.finish(nil)
        var rejected = AIAnswer(id:"second",question:"redacted",city:nil)
        rejected.finish("private_input")
        history.dialogs[0].turns=[good,rejected]
        history.dialogs[0].readingID="second"
        history.dialogs.append(AIDialog())
        history.dialogs[1].draft="Моя поездка"
        var legacy = AIHistory()
        legacy.dialogs[0].customTitle="OTP 123456"
        legacy.dialogs[0].turns=[good, AIAnswer(id:"old",question:"OTP 123456",city:nil)]
        legacy.dialogs[0].readingID="old"
        let clean=scrubDrafts(legacy)
        precondition(clean.dialogs[0].customTitle == nil && clean.dialogs[0].turns == [good])
        precondition(clean.dialogs[0].readingID == nil)
        print("PASS sensitive legacy question, bookmark and local title removed before persistence")
        for key in ["blocked","ordinary"] {
            let inputs=cases[key]!
            for (i,value) in inputs.enumerated() {
                history.dialogs[0].draft=value
                let saved=scrubDrafts(history)
                precondition(saved.dialogs[0].turns == [good] && saved.dialogs[0].readingID == nil)
                precondition(saved.dialogs[0].draft == (key=="blocked" ? "" : value), "\(key) row \(i)")
                precondition(saved.dialogs[1].draft == "Моя поездка" && history.dialogs[0].draft == value)
                precondition(history.dialogs[0].turns.count==2 && history.dialogs[0].readingID=="second")
            }
            print("PASS \(inputs.count) \(key) inputs, archive filtering, rejected turn and anchor cleanup, original edit buffer retained")
        }
    }
}
'''
with tempfile.TemporaryDirectory() as t:
    main=Path(t)/'Host.swift'
    main.write_text(models+privacy+probe)
    cmd=['swiftc','-swift-version','5','-warnings-as-errors','-D','IUMRAH_AI_PILOT','-parse-as-library',main,
         chat/'IumrahAIJourney.swift',chat/'IumrahAIProtocol.swift',ai/'Catalog/IumrahAIHotel.swift','-o',Path(t)/'check']
    subprocess.run(cmd,check=True)
    subprocess.run([Path(t)/'check',tests/'privacy08.json'],check=True,timeout=20)
