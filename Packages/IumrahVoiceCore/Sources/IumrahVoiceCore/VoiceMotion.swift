import Foundation

public enum VoiceState: Equatable, Sendable {
    case idle, listening, thinking, speaking

    var weights: SIMD3<Float> {
        switch self {
        case .idle: return .zero
        case .listening: return SIMD3(1, 0, 0)
        case .thinking: return SIMD3(0, 1, 0)
        case .speaking: return SIMD3(0, 0, 1)
        }
    }
}

/// Keep the same 8,500 vertices at every scale. The fragment pass and the
/// half-float offscreen target are the parts that scale with the phone's area.
struct VoiceBudget: Equatable, Sendable {
    enum Heat { case cool, warm, hot, critical }
    let fps: Int
    let limit: Int

    init(state: VoiceState, screenFPS: Int, lowPower: Bool, heat: Heat) {
        if heat == .critical {
            fps = 0
            limit = 0
        } else if lowPower || heat == .hot {
            fps = min(30, screenFPS)
            limit = 720
        } else if screenFPS >= 120 && heat == .cool && (state == .listening || state == .speaking) {
            fps = 120
            limit = 960
        } else {
            fps = min(60, screenFPS)
            limit = heat == .warm ? 960 : 1080
        }
    }

    func extent(points: Double, scale: Double) -> Int {
        guard points > 0, scale > 0, limit > 0, points.isFinite, scale.isFinite else { return 0 }
        return Int(min(Double(limit), points * scale).rounded(.up))
    }
}

/// Frame time, independent of SwiftUI update frequency. At 60 Hz the filter
/// retains 60% on attack and 85% on release. Each uniform after the first
/// three is the interpolated value another 1/60 s back, even on ProMotion.
struct VoiceMotion {
    typealias Levels = SIMD4<Float>
    private(set) var state = VoiceState.idle
    private var previous = SIMD3<Float>.zero
    private var current = SIMD3<Float>.zero
    private var blend: Float = 1
    private var time: Double = 0
    private var last: Double?
    private var envelope = Levels.zero
    private var samples = Array(repeating: Levels.zero, count: 20)
    private var phase: Double = 0
    // Metal layout: float4 motion, float4 size, float4 levels[20].
    var uniforms = Array(repeating: Levels.zero, count: 22)

    mutating func transition(to next: VoiceState, newSource: Bool = false) {
        guard next != state || newSource else { return }
        previous = current
        blend = 0
        state = next
        clearLevels()
    }

    mutating func pause() {
        last = nil
        clearLevels()
    }

    private mutating func clearLevels() {
        for i in samples.indices { samples[i] = .zero }
        for i in 2..<uniforms.count { uniforms[i] = .zero }
        envelope = .zero
        phase = 0
    }

    mutating func advance(now: Double, input: Levels) {
        guard now.isFinite else { return }
        let elapsed = last.map { now - $0 } ?? (1.0 / 60.0)
        if elapsed > 0.11 || elapsed < 0 { clearLevels() }
        let dt = elapsed < 0 || elapsed > 0.11 ? 1.0 / 60.0 : elapsed
        last = now
        time += dt
        blend = min(1, blend + Float(dt) / 0.42)
        let ease = blend * blend * (3 - 2 * blend)
        current = previous + (state.weights - previous) * ease
        uniforms[0] = SIMD4(Float(time), current.x, current.y, current.z)

        // Samples are not shared across speakers or carried into silence.
        guard state == .listening || state == .speaking else { return }
        var level = input
        for k in 0..<4 { level[k] = input[k].isFinite ? min(1, max(0, input[k])) : 0 }
        var ticks = dt * 60
        while ticks > 0 {
            let step = min(ticks, 1 - phase)
            let attack = powf(0.60, Float(step))
            let release = powf(0.85, Float(step))
            for k in 0..<4 {
                let retained = level[k] > envelope[k] ? attack : release
                envelope[k] = level[k] + (envelope[k] - level[k]) * retained
            }
            phase += step
            ticks -= step
            if phase >= 1 - 1e-9 {
                phase = 0
                for j in stride(from: samples.count - 1, through: 1, by: -1) {
                    samples[j] = samples[j - 1]
                }
                samples[0] = envelope
            }
        }
        uniforms[2] = envelope
        for delay in 1..<samples.count {
            let a = samples[delay], b = samples[delay - 1]
            uniforms[delay + 2] = a + (b - a) * Float(phase)
        }
    }
}
