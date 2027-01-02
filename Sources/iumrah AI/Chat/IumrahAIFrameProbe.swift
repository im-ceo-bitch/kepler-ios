#if IUMRAH_AI_PILOT && DEBUG && canImport(UIKit)
import UIKit
import QuartzCore

/// Opt in using a launch argument in Xcode. Main-loop cadence and arrival-to-row
/// timing only. No networking, disk output, user content, model or IDs in logs.
/// This deliberately leaves the display refresh-rate policy untouched.
@MainActor
final class IumrahAIFrameProbe: NSObject {
    static let shared: IumrahAIFrameProbe? =
        ProcessInfo.processInfo.arguments.contains("-iumrahAIFrames") ? IumrahAIFrameProbe() : nil
    private var link: CADisplayLink?
    private var active: String?
    private var lastTick: CFTimeInterval?
    private var frames = [Double]()
    private var updates = [Double]()
    private var pending: (turn: String, earliest: CFTimeInterval, length: Int)?
    private var began: CFTimeInterval?
    private var run: String?
    private var first: [Double] = []

    func show(_ id: String) {
        if active == id { return }
        if let active { hide(active) }
        self.active = id
        let clock = CADisplayLink(target: self, selector: #selector(tick(_:)))
        clock.add(to: .main, forMode: .common)
        link = clock
    }
    func hide(_ id: String) {
        guard active == id else { return }
        link?.invalidate()
        link = nil
        active = nil
        lastTick = nil
        run = nil
        began = nil
        pending = nil
        report("display-callback", samples: frames)
        report("first-delta-to-row-state", samples: updates)
        report("request-to-first-row-state", samples: first)
        frames.removeAll()
        first.removeAll()
        updates.removeAll()
    }
    private func report(_ label: String, samples: [Double]) {
        guard let stats = AIFrameStats(samples) else { return }
        let p50 = String(format: "%.2f", stats.p50)
        let p95 = String(format: "%.2f", stats.p95)
        let worst = String(format: "%.2f", stats.slowestOnePercentMean)
        print("[iumrah AI QA] \(label) n=\(stats.count) p50_ms=\(p50) p95_ms=\(p95) slowest_1pct_mean_ms=\(worst)")
    }
    @objc private func tick(_ sender: CADisplayLink) {
        let now = CACurrentMediaTime()
        if let lastTick, frames.count < 36_000 { frames.append(1000 * (now - lastTick)) }
        lastTick = now
    }
    func request(dialog: String, turn: String) {
        guard active == dialog else { return }
        pending = nil
        run = turn
        began = CACurrentMediaTime()
    }
    func received(dialog: String, turn: String, length: Int) {
        guard active == dialog, run == turn else { return }
        pending = (turn, pending?.earliest ?? CACurrentMediaTime(), length)
    }
    func rendered(turn: String, length: Int) {
        guard let item = pending, item.turn == turn, item.length == length else { return }
        let now = CACurrentMediaTime()
        if updates.count < 8192 { updates.append(1000 * (now - item.earliest)) }
        if let began { first.append(1000 * (now - began)); self.began = nil }
        pending = nil
    }
}
#endif
