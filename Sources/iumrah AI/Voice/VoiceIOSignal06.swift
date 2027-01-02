#if IUMRAH_AI_PILOT
import Foundation
import Dispatch

/// One render producer, one reader. Only the main actor allocates storage.
/// Never block the audio thread behind UI work, speech recognition or a meter.
final class VoiceInputRing06: @unchecked Sendable {
    private let samples: UnsafeMutablePointer<Float>
    private let capacity: Int
    // One publication per successful write or drain. A producer only touches its
    // own cursor and the consumer only touches its own cursor. A signal publishes
    // the preceding copy. Acknowledging a drain returns that exact region, even
    // on a partial read. The producer never competes for a lock with a UI poll.
    private final class Counts: @unchecked Sendable {
        private let ready = DispatchSemaphore(value: 0)
        private let items: UnsafeMutablePointer<Int32>
        private let capacity: Int
        private var head = 0
        private var tail = 0

        init(_ capacity: Int) {
            self.capacity = capacity
            items = .allocate(capacity: capacity)
            items.initialize(repeating: 0, count: capacity)
        }
        deinit { items.deinitialize(count: capacity); items.deallocate() }

        // Each unread entry accounts for at least one outstanding PCM frame,
        // so there are never more entries than the capacity in frames.
        func publish(_ count: Int) {
            items[tail] = Int32(count)
            tail = (tail + 1) % capacity
            ready.signal()
        }

        func take() -> Int {
            var total = 0
            while ready.wait(timeout: .now()) == .success {
                total += Int(items[head])
                head = (head + 1) % capacity
            }
            return total
        }
    }
    private let filled: Counts
    private let freed: Counts
    private let lost = DispatchSemaphore(value: 0)
    private var writing = 0
    private var free: Int
    private var broken = false
    private var reading = 0
    private var available = 0
    private var overrun = false

    init(capacity: Int) {
        precondition(capacity > 0 && capacity <= Int(Int32.max))
        self.capacity = capacity
        free = capacity
        filled = Counts(capacity)
        freed = Counts(capacity)
        samples = .allocate(capacity: capacity)
        samples.initialize(repeating: 0, count: capacity)
    }

    deinit {
        samples.deinitialize(count: capacity)
        samples.deallocate()
    }

    /// Producer only. A true overflow is terminal for this audio graph.
    @discardableResult
    func write(_ source: UnsafePointer<Float>, count: Int) -> Bool {
        guard count > 0, !broken else { return false }
        if free < count { free += freed.take() }
        guard count <= free else { invalidate(); return false }
        let first = min(capacity - writing, count)
        samples.advanced(by: writing).update(from: source, count: first)
        if first < count { samples.update(from: source.advanced(by: first), count: count - first) }
        writing = (writing + count) % capacity
        free -= count
        filled.publish(count)
        return true
    }

    func invalidate() {
        guard !broken else { return }
        broken = true
        lost.signal()
    }

    /// Consumer only. Also checked at the final transcript boundary, which can
    /// run before the next scheduled poll.
    var intact: Bool {
        if !overrun && lost.wait(timeout: .now()) == .success { overrun = true }
        return !overrun
    }

    func drain(into target: UnsafeMutablePointer<Float>, maximum: Int) -> Int {
        guard intact else { return -1 }
        if available < maximum { available += filled.take() }
        let count = min(maximum, available)
        guard count > 0 else { return 0 }
        let first = min(capacity - reading, count)
        target.update(from: samples.advanced(by: reading), count: first)
        if first < count { target.advanced(by: first).update(from: samples, count: count - first) }
        reading = (reading + count) % capacity
        available -= count
        freed.publish(count)
        return count
    }
}

/// Bound synthesis on the writer queue, before making any owned PCM copies.
/// A stopped writer may still deliver callbacks. Only the first rejected buffer
/// produces an error and no later buffers from that writer enter the UI queue.
final class VoiceSynthesisBudget08: @unchecked Sendable {
    enum Decision { case accept, end, fail, discard }
    private let lock = NSLock()
    private var remainingBytes = 32 * 1024 * 1024
    private var seconds = 75.0
    private var remainingChunks = 4096
    private var closed = false

    func cancel() {
        lock.lock()
        closed = true
        lock.unlock()
    }

    func reserve(frames: Int, rate: Double, channels: Int, bytesPerFrame: Int) -> Decision {
        lock.lock()
        defer { lock.unlock() }
        guard !closed else { return .discard }
        if frames == 0 || frames == 1 { closed = true; return .end }
        guard (2...1_048_576).contains(frames), (8_000...192_000).contains(rate),
              (1...2).contains(channels), (1...16).contains(bytesPerFrame),
              frames * channels * bytesPerFrame <= remainingBytes,
              Double(frames) / rate <= seconds, remainingChunks > 0 else {
            closed = true
            return .fail
        }
        remainingBytes -= frames * channels * bytesPerFrame
        seconds -= Double(frames) / rate
        remainingChunks -= 1
        return .accept
    }
}

/// Local onset & endpoint detector. All timing is in seconds of input PCM,
/// independent of callback size, the screen refresh rate and the UI clock.
/// Loudness is assessed on the echo-cancelled signal, never on synthesized text.
struct VoiceActivity06 {
    enum Edge: Equatable { case began, ended, silence }
    private(set) var heard = false
    private(set) var listening = false
    private var notified = false
    private var quiet = 0.0
    private var elapsed = 0.0
    private var attack = 0.0
    private var noise = 0.0016
    private var previous = 0.0
    private var filtered = 0.0
    private var open = false

    mutating func listen(continuing: Bool) {
        self = VoiceActivity06(noise: noise)
        listening = true
        heard = continuing
        open = continuing
    }

    mutating func monitor() { self = VoiceActivity06(noise: noise) }

    /// A partial word is evidence of speech even for a very quiet speaker.
    mutating func recognized() {
        guard listening && !notified else { return }
        if !heard { quiet = 0; heard = true }
    }

    mutating func consume(_ samples: UnsafeBufferPointer<Float>, rate: Double, playing: Bool) -> Edge? {
        guard !samples.isEmpty, rate.isFinite, rate > 0, !notified else { return nil }
        let duration = Double(samples.count) / rate
        elapsed += duration
        let decay = exp(-2 * Double.pi * 105 / rate)
        var energy = 0.0, peak = 0.0, rawPeak = 0.0
        var crossings = 0
        for value in samples {
            let v = value.isFinite ? max(-1.0, min(1.0, Double(value))) : 0.0
            rawPeak = max(rawPeak, abs(v))
            let next = decay * (filtered + v - previous)
            if next.sign != filtered.sign { crossings += 1 }
            previous = v
            filtered = next
            energy += next * next
            peak = max(peak, abs(next))
        }
        let rms = sqrt(energy / Double(samples.count))
        let candidate = rawPeak > 0.001 && rms > max(playing ? 0.012 : 0.0045, noise * (playing ? 3.5 : 2.5))
            && peak < max(0.025, rms * 11)
            && Double(crossings) / duration < 9000
        if !candidate {
            let weight = 1 - exp(-duration / (rms < noise ? 0.18 : 0.7))
            noise = min(0.024, max(0.0006, noise + weight * (rms - noise)))
        }
        if candidate {
            quiet = 0
            attack += duration
            if !open, attack + 1e-8 >= (playing ? 0.080 : 0.050) {
                open = true
                heard = true
                return .began
            }
        } else {
            quiet += duration
            attack = max(0, attack - 2 * duration)
            if quiet >= 0.16 { open = false }
        }
        guard listening else { return nil }
        if heard && quiet + 1e-8 >= 0.95 {
            notified = true
            return .ended
        }
        if !heard && elapsed + 1e-8 >= 12 {
            notified = true
            return .silence
        }
        return nil
    }
}

/// Speech synthesis can end before or after the last playback callback.
/// 'finished' means every submitted buffer reached the output, never merely
/// that the synthesizer ran out of text. Cancellation discards this value.
struct VoicePlayout06 {
    private(set) var pending = 0
    private(set) var sealed = false
    private(set) var rendered = false
    private(set) var enqueued = false
    var finished: Bool { enqueued && pending == 0 && sealed }

    mutating func scheduled() {
        guard !sealed else { return }
        enqueued = true
        pending += 1
    }
    mutating func renderedFirstSample() -> Bool {
        guard !rendered, enqueued else { return false }
        rendered = true
        return true
    }
    mutating func played() {
        if pending > 0 { pending -= 1 }
    }
    mutating func end() { sealed = true }
}
#endif
