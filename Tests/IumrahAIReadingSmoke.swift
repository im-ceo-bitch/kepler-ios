import Foundation

@main
enum ReadingChecks {
    static func main() {
        typealias Bounds = AIReadingPolicy.Bounds
        func screen(_ y: Int,_ h: Int, visible: Int = 650) -> Bounds {
            .init(offset: y, viewport: visible, height: h)
        }
        var view = AIReadingPolicy()
        precondition(view.open() == .tail)
        precondition(view.update(screen(0,340)) == .none)
        precondition(view.update(screen(0,800)) == .tail)
        precondition(view.update(screen(150,800)) == .none)
        precondition(view.update(screen(150,800,visible:320)) == .tail)
        precondition(view.update(screen(480,800,visible:320)) == .none)
        view.began()
        precondition(view.update(screen(414,800,visible:320)) == .none)
        view.visible("row-2")
        precondition(view.ended() == .none && view.bookmark == "row-2")
        // Reflow, late blocks, rotation and keyboard dismissal never steal the user's position.
        for i in 0..<12_000 {
            let event = screen(414, 1000 + 3 * i, visible: i.isMultiple(of: 2) ? 360 : 710)
            precondition(view.update(event) == .none && !view.following)
        }
        var restored = AIReadingPolicy(readingID:view.bookmark)
        restored.visible("row-1")
        precondition(restored.bookmark == "row-2" && restored.open() == .turn("row-2"))
        _ = restored.update(screen(1300,3600))
        restored.visible("row-2")
        precondition(restored.open() == .none)
        restored.began()
        precondition(restored.update(screen(2920,3600)) == .none && !restored.following)
        precondition(restored.update(screen(2948,3600)) == .none && restored.following)
        precondition(restored.ended() == .none)
        precondition(restored.bookmark == nil)
        precondition(restored.update(screen(2950,3750)) == .tail)
        view.began()
        precondition(view.latest() == .tail && view.bookmark == nil)
        precondition(view.update(screen(10,0)) == .none)
        precondition(view.update(screen(10,700)) == .tail)
        view.began()
        precondition(view.update(screen(50,760)) == .none && view.ended() == .tail)
        precondition(AIFrameStats([]) == nil)
        let samples = AIFrameStats((1...200).map { Double($0) } + [.infinity, .nan, 0, -1])
        precondition(samples?.count == 200 && samples?.p95 == 190 && samples?.slowestOnePercentMean == 199.5)
        precondition(AIFrameStats([16.6])?.p95 == 16.6)
        print("PASS metrics arithmetic on fixed inputs only")
        print("PASS reading policy, restoration, keyboard, explicit follow and 12000 detached reflows")
    }
}
