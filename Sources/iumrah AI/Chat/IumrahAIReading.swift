#if IUMRAH_AI_PILOT
import Foundation

/// The geometry callback is also fired when the keyboard, a late Markdown block,
/// Dynamic Type or a lazy row changes size. Only a reader gesture can detach.
struct AIReadingPolicy {
    struct Bounds: Equatable {
        let offset: Int
        let viewport: Int
        let height: Int
        var remaining: Int { max(0, height - viewport - offset) }
    }
    enum Command: Equatable { case none, tail, turn(String) }
    private(set) var following = true
    private(set) var visibleID: String?
    private var last: Bounds?
    private var target: String?
    private var interacting = false
    private var changedWhileInteracting = false
    private var restoring = false

    init(readingID: String? = nil) {
        target = readingID
        visibleID = readingID
        restoring = readingID != nil
        following = !restoring
    }
    var bookmark: String? { following ? nil : visibleID }
    mutating func open() -> Command {
        if let id = target {
            target = nil
            return .turn(id)
        }
        return following ? .tail : .none
    }
    mutating func visible(_ id: String) {
        // Ignore the lazy stack's provisional first row on initial restoration.
        if restoring && id != visibleID { return }
        // A keyboard or late Markdown layout can move the reading line over
        // a different row. Only a gesture should replace a detached bookmark.
        if !following && !interacting && !restoring && visibleID != nil { return }
        restoring = false
        visibleID = id
    }
    mutating func began() {
        restoring = false
        interacting = true
    }
    mutating func ended() -> Command {
        interacting = false
        defer { changedWhileInteracting = false }
        return following && changedWhileInteracting ? .tail : .none
    }
    mutating func update(_ bounds: Bounds) -> Command {
        guard bounds.viewport > 0, bounds.height > 0 else { return .none }
        let old = last
        last = bounds
        let resized = old?.height != bounds.height || old?.viewport != bounds.viewport
        if interacting {
            if resized { changedWhileInteracting = true }
            let difference = bounds.offset - (old?.offset ?? bounds.offset)
            if bounds.remaining > 36 && difference < 0 && bounds.height > bounds.viewport {
                following = false
            } else if bounds.remaining <= 14 && difference > 0 && !resized {
                following = true
            }
            return .none
        }
        return following && resized && bounds.remaining > 1 ? .tail : .none
    }
    mutating func latest() -> Command {
        target = nil
        restoring = false
        following = true
        interacting = false
        changedWhileInteracting = false
        return .tail
    }
}
#endif
