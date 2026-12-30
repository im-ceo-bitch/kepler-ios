import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// A mounted feed may still be covered, offscreen or on a background tab.
struct HomeStoryPlayback {
    let mounted: Bool
    let foreground: Bool
    let tabActive: Bool
    let visible: Bool
    let covered: Bool

    var canPresent: Bool { mounted && foreground && tabActive && visible && !covered }

    static func isVisible(frame: CGRect, viewportHeight: CGFloat) -> Bool {
        let span = min(viewportHeight, frame.height)
        guard span > 0 else { return false }
        let visible = min(frame.maxY, viewportHeight) - max(frame.minY, 0)
        return visible >= span * 0.42
    }

    static func page(after index: Int, by step: Int, count: Int) -> Int {
        guard count > 1 else { return 0 }
        return (index + step % count + count) % count
    }

    static func height(viewport: CGFloat, topInset: CGFloat) -> CGFloat {
        // The viewport excludes the status area and the native tab bar.
        min(860, max(344, viewport * 0.83 + topInset))
    }
}
