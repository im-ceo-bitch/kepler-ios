import AVFAudio
import Dispatch
import Foundation
import os

/// A pair of independent level meters. Feed short PCM buffers at the time
/// they are captured or played. This object neither owns nor retains audio.
public final class VoiceAudio: @unchecked Sendable {
    public enum Source: Sendable {
        case microphone
        case assistant
    }

    private let microphone = Meter(reference: VoiceSignal.microphone)
    private let assistant = Meter(reference: VoiceSignal.assistant)

    public init() {}

    /// Float32 or Int16, planar or interleaved. Use one tap per source.
    /// The two front channels are metered separately to avoid phase cancellation.
    public func push(_ buffer: AVAudioPCMBuffer, from source: Source) {
        meter(source).push(buffer)
    }

    /// An alternative to PCM for an existing normalized amplitude meter.
    /// Values are linear animation levels in 0...1, not dBFS.
    public func push(level: Float, from source: Source) {
        meter(source).push(level: level)
    }

    /// Call outside the audio callback, for example after stopping both taps.
    public func reset() {
        microphone.reset()
        assistant.reset()
    }

    /// Stop one source without dropping the other during a barge-in.
    public func reset(_ source: Source) {
        meter(source).reset()
    }

    // Amplitude, low, mid, high. Smoothing is done by the frame clock.
    func sample(_ source: Source) -> SIMD4<Float> {
        meter(source).sample()
    }

    private func meter(_ source: Source) -> Meter {
        switch source {
        case .microphone: return microphone
        case .assistant: return assistant
        }
    }
}

private final class Meter {
    private struct Reading: Sendable {
        var levels: SIMD4<Float> = .zero
        var timestamp: UInt64 = 0
    }

    private var signal: VoiceSignal
    // The producer never waits on a reader or a concurrent reset. The renderer
    // only locks the small published value, never the per-sample filter loop.
    private let writer = OSAllocatedUnfairLock<Void>()
    private let reading = OSAllocatedUnfairLock(initialState: Reading())
    init(reference: SIMD4<Float>) {
        signal = VoiceSignal(reference: reference)
    }

    func sample() -> SIMD4<Float> {
        let latest = reading.withLock { $0 }
        let age = DispatchTime.now().uptimeNanoseconds &- latest.timestamp
        return age < VoiceSignal.timeout ? latest.levels : .zero
    }

    func reset() {
        writer.lock()
        defer { writer.unlock() }
        signal.reset()
        reading.withLock { $0 = Reading() }
    }

    private func publish(_ levels: SIMD4<Float>) {
        let value = Reading(levels: levels, timestamp: DispatchTime.now().uptimeNanoseconds)
        _ = reading.withLockIfAvailable { $0 = value }
    }

    func push(level: Float) {
        guard writer.lockIfAvailable() else { return }
        defer { writer.unlock() }
        signal.reset()
        let amplitude = level.isFinite ? min(1, max(0, level)) : 0
        publish(SIMD4(amplitude, 0, 0, 0))
    }

    func push(_ buffer: AVAudioPCMBuffer) {
        guard writer.lockIfAvailable() else { return }
        defer { writer.unlock() }

        let format = buffer.format
        let rate = format.sampleRate
        let channels = min(2, Int(format.channelCount))
        let length = Int(buffer.frameLength)
        guard rate >= 8_000, rate <= 384_000, channels > 0, length > 0 else {
            signal.reset()
            publish(.zero)
            return
        }

        let now = DispatchTime.now().uptimeNanoseconds
        let levels: SIMD4<Float>
        let interleaved = format.isInterleaved
        let stride = interleaved ? Int(format.channelCount) : 1
        if let data = buffer.floatChannelData {
            let left = data[0]
            let right = channels == 1 ? left : (interleaved ? left.advanced(by: 1) : data[1])
            levels = signal.measure(rate: rate, channels: channels, frames: length, now: now) { frame, channel in
                let value = (channel == 0 ? left : right)[frame * stride]
                return Double(value)
            }
        } else if let data = buffer.int16ChannelData {
            let left = data[0]
            let right = channels == 1 ? left : (interleaved ? left.advanced(by: 1) : data[1])
            levels = signal.measure(rate: rate, channels: channels, frames: length, now: now) { frame, channel in
                Double((channel == 0 ? left : right)[frame * stride]) / 32_768
            }
        } else {
            signal.reset()
            levels = .zero
        }
        publish(levels)
    }
}
