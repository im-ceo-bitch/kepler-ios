#if IUMRAH_AI_PILOT
import Foundation

struct AIFrameStats {
    let count: Int
    let p50: Double
    let p95: Double
    let slowestOnePercentMean: Double

    init?(_ durations: [Double]) {
        let samples = durations.filter { $0.isFinite && $0 > 0 }.sorted()
        guard !samples.isEmpty else { return nil }
        count = samples.count
        let midpoint = samples.count / 2
        p50 = samples.count.isMultiple(of: 2)
            ? (samples[midpoint - 1] / 2 + samples[midpoint] / 2) : samples[midpoint]
        p95 = samples[Int(ceil(0.95 * Double(samples.count))) - 1]
        let worst = samples.suffix(max(1, (samples.count + 99) / 100))
        slowestOnePercentMean = worst.reduce(0, +) / Double(worst.count)
    }
}
#endif
