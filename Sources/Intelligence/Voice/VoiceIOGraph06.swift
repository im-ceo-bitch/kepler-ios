#if IUMRAH_AI_PILOT
@preconcurrency import AVFoundation
import Foundation
import IumrahVoiceCore

/// Only the speech player's mixer feeds this tap. The control thread polls a
/// single flag instead of enqueueing view updates for every render callback.
final class VoiceOutputMeter06: @unchecked Sendable {
    private let lock = NSLock()
    private let audio: VoiceAudio
    private var enabled = false
    private var audible = false

    init(_ audio: VoiceAudio) { self.audio = audio }

    func arm(_ active: Bool) {
        lock.lock()
        enabled = active
        audible = false
        lock.unlock()
        audio.reset(.assistant)
    }

    func hasOutput() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return audible
    }

    func receive(_ pcm: AVAudioPCMBuffer) {
        guard lock.try() else { return }
        defer { lock.unlock() }
        guard enabled, pcm.frameLength > 0, let samples = pcm.floatChannelData?[0] else { return }
        if !audible {
            for i in 0..<Int(pcm.frameLength) where abs(samples[i]) > 0.0003 {
                audible = true
                break
            }
        }
        if audible { audio.push(pcm, from: .assistant) }
    }
}

/// One graph per explicit permission-checked start. The input sink is never
/// connected to an output mixer, so the microphone cannot monitor itself.
/// AVAudioSinkNode receives unit-sized slices even on devices where the
/// system would deliver an input tap in batches of several hundred ms.
final class VoiceIOGraph06 {
    typealias Issue = VoiceAudioIO06.Issue
    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    let meter: VoiceOutputMeter06
    let input: AVAudioFormat
    let output: AVAudioFormat
    let ring: VoiceInputRing06
    let packetSize: AVAudioFrameCount
    private let session = AVAudioSession.sharedInstance()
    private let mixer = AVAudioMixerNode()
    private var hasTap = false
    private var closed = false
    private var original: Previous?
    private var route: [String] = []
    private var rate = 0.0

    private struct Previous {
        let category: AVAudioSession.Category
        let options: AVAudioSession.CategoryOptions
        let mode: AVAudioSession.Mode
        let duration: TimeInterval

        func restore(_ session: AVAudioSession) {
            // Never tear down an audio session another screen has taken over.
            guard session.category == .playAndRecord, session.mode == .voiceChat else { return }
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            try? session.setCategory(category, mode: mode, options: options)
            if duration > 0 { try? session.setPreferredIOBufferDuration(duration) }
        }
    }

    private static func routeIDs(_ session: AVAudioSession) -> [String] {
        session.currentRoute.inputs.map(\.uid) + ["|"] + session.currentRoute.outputs.map(\.uid)
    }

    var routeIsCurrent: Bool {
        session.category == .playAndRecord && session.mode == .voiceChat &&
            Self.routeIDs(session) == route && session.sampleRate == rate
    }

    init(audio: VoiceAudio) throws {
        let session = AVAudioSession.sharedInstance()
        let saved = Previous(category: session.category, options: session.categoryOptions,
                             mode: session.mode, duration: session.preferredIOBufferDuration)
        var configured = false
        defer { if !configured { saved.restore(session) } }
        var options: AVAudioSession.CategoryOptions = [.defaultToSpeaker]
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            options.insert(.allowBluetoothHFP)
        } else {
            options.insert(.allowBluetooth)
        }
        #else
        options.insert(.allowBluetooth)
        #endif
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: options)
        try? session.setPreferredIOBufferDuration(0.010)
        try session.setActive(true)
        guard session.isInputAvailable else { throw Issue.audio }
        let inputNode = engine.inputNode
        try inputNode.setVoiceProcessingEnabled(true)
        guard inputNode.isVoiceProcessingEnabled, !inputNode.isVoiceProcessingBypassed else { throw Issue.audio }
        let client = inputNode.outputFormat(forBus: 0)
        guard client.commonFormat == .pcmFormatFloat32, client.channelCount > 0,
              !client.isInterleaved || client.channelCount == 1,
              (8_000...192_000).contains(client.sampleRate), session.sampleRate > 0,
              let mono = AVAudioFormat(standardFormatWithSampleRate: client.sampleRate, channels: 1),
              let playback = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)
        else { throw Issue.audio }
        input = mono
        output = playback
        packetSize = AVAudioFrameCount((client.sampleRate * 0.010).rounded())
        let queue = VoiceInputRing06(capacity: Int(client.sampleRate * 0.5))
        ring = queue
        let receiver = VoiceOutputMeter06(audio)
        meter = receiver

        // The render callback only copies the first, voice-processed channel
        // into bounded storage. Decoding, recognition and UI run outside it.
        let sink = AVAudioSinkNode { _, frames, list in
            guard frames > 0 else { return noErr }
            guard list.pointee.mNumberBuffers > 0 else { queue.invalidate(); return noErr }
            let first = list.pointee.mBuffers
            guard first.mNumberChannels == 1,
                  Int(first.mDataByteSize) >= Int(frames) * MemoryLayout<Float>.stride,
                  let data = first.mData else { queue.invalidate(); return noErr }
            queue.write(data.assumingMemoryBound(to: Float.self), count: Int(frames))
            return noErr
        }
        engine.attach(sink)
        engine.attach(player)
        engine.attach(mixer)
        engine.connect(inputNode, to: sink, format: client)
        engine.connect(player, to: mixer, format: output)
        engine.connect(mixer, to: engine.mainMixerNode, format: output)
        mixer.installTap(onBus: 0, bufferSize: 960, format: nil) { buffer, _ in receiver.receive(buffer) }
        hasTap = true
        engine.prepare()
        do { try engine.start() }
        catch { close(); throw error }
        guard engine.isRunning, inputNode.isVoiceProcessingEnabled else {
            close()
            throw Issue.audio
        }
        route = Self.routeIDs(session)
        rate = session.sampleRate
        original = saved
        configured = true
    }

    func close() {
        guard !closed else { return }
        closed = true
        engine.stop()
        player.stop()
        if hasTap { mixer.removeTap(onBus: 0); hasTap = false }
        meter.arm(false)
        original?.restore(session)
        original = nil
    }

    deinit { close() }
}

/// The synthesis callback owns its buffers, and can recycle them before the
/// main actor runs. Copy a bounded PCM chunk there and transfer ownership.
enum VoiceSynthesisChunk06: @unchecked Sendable {
    case pcm(AVAudioPCMBuffer)
    case end
    case invalid

    init(_ buffer: AVAudioBuffer) {
        guard let pcm = buffer as? AVAudioPCMBuffer else { self = .invalid; return }
        if pcm.frameLength <= 1 { self = .end; return }
        guard (8_000...192_000).contains(pcm.format.sampleRate),
              (1...2).contains(pcm.format.channelCount),
              pcm.frameLength <= 1_048_576,
              let copy = AVAudioPCMBuffer(pcmFormat: pcm.format, frameCapacity: pcm.frameLength) else {
            self = .invalid
            return
        }
        copy.frameLength = pcm.frameLength
        let from = UnsafeMutableAudioBufferListPointer(pcm.mutableAudioBufferList)
        let to = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        guard from.count == to.count else { self = .invalid; return }
        for index in from.indices {
            let size = Int(to[index].mDataByteSize)
            guard size > 0, Int(from[index].mDataByteSize) >= size,
                  let source = from[index].mData, let target = to[index].mData else {
                self = .invalid
                return
            }
            target.copyMemory(from: source, byteCount: size)
        }
        self = .pcm(copy)
    }
}

/// Keep one rate converter for the entire phrase, including its filter tail.
/// The player's stable 48 kHz bus avoids a live graph reconnect for each voice.
final class VoiceRateConverter06 {
    private let format: AVAudioFormat
    private var converter: AVAudioConverter?
    private var duration = 0.0

    init(_ format: AVAudioFormat) { self.format = format }

    private final class Input: @unchecked Sendable {
        let pcm: AVAudioPCMBuffer?
        var consumed = false
        init(_ pcm: AVAudioPCMBuffer?) { self.pcm = pcm }
    }

    func convert(_ pcm: AVAudioPCMBuffer?) throws -> AVAudioPCMBuffer? {
        let error = VoiceAudioIO06.Issue.synthesis
        if let pcm {
            duration += Double(pcm.frameLength) / pcm.format.sampleRate
            guard duration <= 75 else { throw error }
            if converter == nil {
                guard let instance = AVAudioConverter(from: pcm.format, to: format) else { throw error }
                converter = instance
            }
        }
        guard let converter else { return nil }
        if let pcm, !converter.inputFormat.isEqual(pcm.format) { throw error }
        let frames = Double(pcm?.frameLength ?? 0) * format.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount(ceil(frames)) + 2_048
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { throw error }
        let source = Input(pcm)
        var failure: NSError?
        let status = converter.convert(to: output, error: &failure) { _, state in
            guard let buffer = source.pcm else { state.pointee = .endOfStream; return nil }
            guard !source.consumed else { state.pointee = .noDataNow; return nil }
            source.consumed = true
            state.pointee = .haveData
            return buffer
        }
        guard failure == nil, status != .error, pcm == nil || source.consumed else { throw error }
        return output.frameLength > 0 ? output : nil
    }
}
#endif
