#if IUMRAH_AI_PILOT
import Foundation

@main
enum AIProtocolTests {
    static func main() throws {
        let decoder = JSONDecoder()
        let data = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
        let events = try data.split(separator: "\n").map { try decoder.decode(AIWireEvent.self, from: Data($0.utf8)) }
        let id = events[0].runId
        func accepts(_ list: [AIWireEvent], run: String? = nil, city: String? = nil) -> Bool {
            var cursor = AIStreamCursor(run ?? id, expectedCity: city)
            do { for item in list { try cursor.consume(item) }; return cursor.ended }
            catch { return false }
        }
        precondition(accepts(events))
        precondition(events[2].hotels?.first?.name == "Demo • مكة")
        precondition(events[3].text == "Мекка")
        precondition(!accepts(events, run:"wrong"))
        precondition(!accepts(Array(events.dropLast())))
        precondition(!accepts(Array(events.dropFirst())))
        precondition(!accepts(events+[events[4]]))
        precondition(!accepts([events[0],events[2],events[4]]))
        precondition(!accepts([events[0],events[0]]+events))
        let end = AIWireEvent(v:1,runId:id,seq:4,type:"done",text:nil,code:nil,hotels:nil)
        let direct = Array(events.prefix(3)) + [end]
        precondition(accepts(direct, city:"Makkah"))
        precondition(!accepts(direct, city:"Madinah"))
        precondition(!accepts(events, city:"Makkah"))
        let wrong = AIWireEvent(v:1,runId:id,seq:4,type:"done",text:"extra",code:nil,hotels:nil)
        precondition(!accepts(Array(events.prefix(3)) + [wrong]))
        let h = events[2].hotels![0]
        let another = try decoder.decode(IumrahAIHotel.self, from: Data(#"{"city":"Madinah","id":"h","name":"Demo"}"#.utf8))
        for batch in [[h,h], [h,another]] {
            let item = AIWireEvent(v:1,runId:id,seq:3,type:"hotels",text:nil,code:nil,hotels:batch)
            precondition(!accepts([events[0],events[1],item,end]))
        }
        let token = String(repeating:"x",count:42)
        let expiration = Int(Date().timeIntervalSince1970)+3600
        precondition(AIGrant(token:token+"_",expiresAt:expiration).valid)
        precondition(!AIGrant(token:token+"\n",expiresAt:expiration).valid)
        precondition(!AIGrant(token:token+"é",expiresAt:expiration).valid)
        let tooLarge = AIWireEvent(v:1,runId:id,seq:2,type:"delta",text:String(repeating:"Я",count:32001),code:nil,hotels:nil)
        var cursor = AIStreamCursor(id)
        try cursor.consume(events[0])
        do {
            try cursor.consume(tooLarge)
            preconditionFailure("oversized delta accepted")
        } catch let problem as AIFailure { precondition(problem.code=="incomplete") }
        for raw in [#"{"city":"Makkah","id":"../api","name":"Bad"}"#, #"{"city":"Other","id":"hotel","name":"Bad"}"#] {
            precondition((try? decoder.decode(IumrahAIHotel.self,from:Data(raw.utf8))) == nil)
        }
        let hotel = try decoder.decode(IumrahAIHotel.self, from: Data(#"{"city":"Makkah","id":"h","name":"Demo","coverPath":"https://other.invalid/image"}"#.utf8))
        precondition(hotel.coverPath == nil)
        print("PASS Swift wire stream, identity, sequence, truncation, UTF-8, hotel IDs and origins")
    }
}
#endif
