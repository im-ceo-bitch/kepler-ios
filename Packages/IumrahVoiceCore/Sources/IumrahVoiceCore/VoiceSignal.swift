import Foundation

/// Single producer. The adapter holds its writer lock, releases the incoming
/// buffer immediately after measurement, and only publishes four magnitudes.
struct VoiceSignal {
    static let timeout: UInt64 = 110_000_000
    static let microphone = SIMD4<Float>(0.14, 0.13, 0.085, 0.025)
    static let assistant = SIMD4<Float>(0.32, 0.30, 0.19, 0.048)
    private let reference: SIMD4<Float>
    private var lastPCM: UInt64?
    private var sampleRate: Double = 0
    private var channelCount: Int = 0
    private var first = FilterBank(rate: 48_000)
    private var second = FilterBank(rate: 48_000)

    init(reference: SIMD4<Float>) { self.reference = reference }

    mutating func reset() { lastPCM = nil }

    @inline(__always)
    mutating func measure(rate: Double, channels: Int, frames: Int, now: UInt64,
                          read: (Int, Int) -> Double) -> SIMD4<Float> {
        guard rate >= 8_000, rate <= 384_000, (1...2).contains(channels), frames > 0 else {
            reset()
            return .zero
        }
        // Cap work on unexpectedly long buffers. Never separately average
        // channel amplitudes before squaring (opposite phase stereo).
        let start = max(0, frames - 8_192)
        let gap = lastPCM.map { now &- $0 } ?? Self.timeout
        if gap >= Self.timeout || sampleRate != rate || channels != channelCount || start > 0 {
            first = FilterBank(rate: rate)
            second = first
            sampleRate = rate
            channelCount = channels
        }
        lastPCM = now
        var energy = SIMD4<Double>.zero
        for frame in start..<frames {
            let left = read(frame, 0)
            let a = first.process(left.isFinite ? min(1, max(-1, left)) : 0)
            energy += a * a
            if channels == 2 {
                let right = read(frame, 1)
                let b = second.process(right.isFinite ? min(1, max(-1, right)) : 0)
                energy += b * b
            }
        }
        let count = Double((frames - start) * channels)
        let gate = SIMD4<Float>(0.002, 0.001, 0.001, 0.0006)
        var result = SIMD4<Float>.zero
        for k in 0..<4 {
            let rms = Float((energy[k] / count).squareRoot())
            let normalized = (rms - gate[k]) / (reference[k] - gate[k])
            result[k] = powf(min(1, max(0, normalized)), 0.70)
        }
        return result
    }
}

// Persistent second-order Butterworth sections. Cutoffs match the visual
// reference, except for a guard band below Nyquist on low-rate voice streams.
private struct FilterBank {
    var bassHP, bassLP, midHP, midLP, highHP, highLP: Biquad

    init(rate: Double) {
        bassHP = Biquad(rate, 90, highPass: true)
        bassLP = Biquad(rate, 340, highPass: false)
        midHP = Biquad(rate, 340, highPass: true)
        midLP = Biquad(rate, 1_800, highPass: false)
        highHP = Biquad(rate, 1_800, highPass: true)
        highLP = Biquad(rate, 6_500, highPass: false)
    }

    @inline(__always)
    mutating func process(_ input: Double) -> SIMD4<Double> {
        let low = bassHP.process(input)
        let mid = midHP.process(input)
        let high = highHP.process(input)
        return SIMD4(input, bassLP.process(low), midLP.process(mid), highLP.process(high))
    }
}

private struct Biquad {
    let b0, b1, a1, a2: Double
    var z1: Double = 0
    var z2: Double = 0

    init(_ rate: Double, _ cutoff: Double, highPass: Bool) {
        let k = tan(Double.pi * min(0.46, cutoff / rate))
        let q = Double(2).squareRoot() * k
        let norm = 1 / (1 + q + k * k)
        b0 = (highPass ? 1 : k * k) * norm
        b1 = (highPass ? -2 : 2) * b0
        a1 = 2 * (k * k - 1) * norm
        a2 = (1 - q + k * k) * norm
    }

    @inline(__always)
    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b0 * x - a2 * y
        return y
    }
}
