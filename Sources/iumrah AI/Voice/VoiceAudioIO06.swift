#if IUMRAH_AI_PILOT
@preconcurrency import AVFoundation
@preconcurrency import Speech
import UIKit
import IumrahVoiceCore

/// Explicit, foreground-only speech adapter. Authorization of the conversation
/// is checked by the caller. No recording, network client or cloud fallback.
@MainActor
final class VoiceAudioIO06 {
    enum Issue: String, Error, Sendable {
        case microphoneDenied, speechDenied, unsupported, unavailable, audio, recognition, synthesis
    }
    enum Event: Sendable {
        case transcript(String, final: Bool)
        case speechBegan, speechEnded, silence
        case playbackBegan, playbackEnded
        case interrupted, routeChanged, failed(Issue)
    }

    let audio = VoiceAudio()
    var onEvent: (@MainActor (Event) -> Void)?

    private var sessionID = UUID()
    private var graph: VoiceIOGraph06?
    private var callbacks: [NSObjectProtocol] = []
    private var poll: Task<Void, Never>?
    private var activity = VoiceActivity06()
    private var preRoll: [AVAudioPCMBuffer] = []
    private var retainedFrames = 0
    private var onset: TimeInterval?
    private var lastInput = 0.0

    private var recognizer: SFSpeechRecognizer?
    private var recognition: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionID: UUID?
    private var listeningSince: TimeInterval?
    private var finishingSince: TimeInterval?

    private var voice: AVSpeechSynthesisVoice?
    private var writer: AVSpeechSynthesizer?
    private var converter: VoiceRateConverter06?
    private var speechID: UUID?
    private var synthesisBudget: VoiceSynthesisBudget08?
    private var speechSince = 0.0
    private var playout = VoicePlayout06()

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// This capability probe never presents a permission prompt. Only locally
    /// installed system voices matching the requested language are eligible.
    private static func resources(_ locale: String) -> (SFSpeechRecognizer, AVSpeechSynthesisVoice)? {
        let requested = Locale(identifier: locale)
        guard !locale.isEmpty, let language = requested.language.languageCode?.identifier,
              let engine = SFSpeechRecognizer(locale: requested),
              engine.locale.language.languageCode?.identifier == language,
              engine.supportsOnDeviceRecognition else { return nil }
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.identifier.hasPrefix("com.apple.") &&
                Locale(identifier: $0.language).language.languageCode?.identifier == language
        }
        guard let chosen = candidates.max(by: { priority($0, requested) < priority($1, requested) }) else {
            return nil
        }
        return (engine, chosen)
    }

    private static func priority(_ voice: AVSpeechSynthesisVoice, _ language: Locale) -> Int {
        let exact = Locale(identifier: voice.language).region == language.region
        return (exact ? 100 : 0) + Int(voice.quality.rawValue)
    }

    static func available(locale: String) -> Bool {
        resources(locale)?.0.isAvailable == true
    }

    func start(locale: String) async throws {
        stop()
        let ticket = sessionID
        guard let (speech, output) = Self.resources(locale) else { throw Issue.unsupported }
        guard speech.isAvailable, UIApplication.shared.applicationState == .active else { throw Issue.unavailable }
        let status = SFSpeechRecognizer.authorizationStatus()
        let authorized: Bool
        if status == .notDetermined {
            authorized = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
            }
        } else { authorized = status == .authorized }
        try check(ticket)
        guard authorized else { throw Issue.speechDenied }
        guard UIApplication.shared.applicationState != .background else { throw Issue.unavailable }
        let microphone = await AVAudioApplication.requestRecordPermission()
        try check(ticket)
        guard microphone else { throw Issue.microphoneDenied }
        // The permission sheet may finish just before UIKit reports active.
        // Do not wait in the background or revive an abandoned request.
        for _ in 0..<20 {
            guard UIApplication.shared.applicationState == .inactive else { break }
            try await Task.sleep(nanoseconds: 50_000_000)
            try check(ticket)
        }
        guard UIApplication.shared.applicationState == .active, speech.isAvailable,
              speech.supportsOnDeviceRecognition else { throw Issue.unavailable }
        let active: VoiceIOGraph06
        do { active = try VoiceIOGraph06(audio: audio) }
        catch { throw Issue.audio }
        do { try check(ticket) }
        catch { active.close(); throw error }
        graph = active
        recognizer = speech
        voice = output
        observe(active, ticket: ticket)
        lastInput = now
        poll = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 10_000_000) }
                catch { return }
                guard self?.sessionID == ticket else { return }
                self?.consume(ticket)
            }
        }
    }

    private func check(_ ticket: UUID) throws {
        try Task.checkCancellation()
        guard sessionID == ticket else { throw CancellationError() }
    }

    func listen() throws {
        guard let graph, graph.engine.isRunning, graph.routeIsCurrent, let recognizer,
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else { throw Issue.unavailable }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else { throw Issue.speechDenied }
        guard speechID == nil else { throw Issue.audio }
        let continuing = onset.map { now - $0 < 0.50 } ?? false
        // Keep only the immediate onset of an interruption. Never append old
        // monitoring audio when the user starts an unrelated turn.
        let initial = continuing ? preRoll : []
        cancelListening()
        let token = UUID()
        let input = SFSpeechAudioBufferRecognitionRequest()
        input.requiresOnDeviceRecognition = true
        input.shouldReportPartialResults = true
        input.taskHint = .dictation
        input.addsPunctuation = true
        input.contextualStrings = ["iumrah", "Mecca", "Makkah", "Madinah", "Jeddah", "Мекка", "Медина", "Джидда"]
        recognitionID = token
        request = input
        activity.listen(continuing: continuing)
        listeningSince = now
        recognition = recognizer.recognitionTask(with: input) { @Sendable [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let final = result?.isFinal == true
            let failed = error != nil
            DispatchQueue.main.async { [weak self] in
                self?.receive(text, final: final, failed: failed, token: token)
            }
        }
        for buffer in initial { input.append(buffer) }
    }

    private func receive(_ text: String?, final: Bool, failed: Bool, token: UUID) {
        guard recognitionID == token, let graph else { return }
        guard UIApplication.shared.applicationState == .active else { stopAndEmit(.interrupted); return }
        // A completion callback can beat a queued interruption, route change or
        // the next input poll. Never promote that result to a network request.
        guard graph.ring.intact else { stopAndEmit(.failed(.audio)); return }
        guard graph.engine.isRunning, graph.routeIsCurrent else { stopAndEmit(.routeChanged); return }
        guard !failed else { stopAndEmit(.failed(.recognition)); return }
        let phrase = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if final && !phrase.isEmpty {
            cancelListening()
            onEvent?(.transcript(phrase, final: true))
        } else if final {
            if !activity.heard {
                cancelListening()
                onEvent?(.silence)
            } else {
                stopAndEmit(.failed(.recognition))
            }
        } else if !phrase.isEmpty {
            activity.recognized()
            onEvent?(.transcript(phrase, final: false))
        }
    }

    /// Speech provides the final transcript asynchronously. A partial result
    /// is never promoted to a final answer after a timeout or interruption.
    func endListening() {
        guard let active = request else { return }
        request = nil
        listeningSince = nil
        finishingSince = now
        active.endAudio()
    }

    func cancelListening() {
        recognitionID = nil
        listeningSince = nil
        finishingSince = nil
        request?.endAudio()
        request = nil
        recognition?.cancel()
        recognition = nil
        activity.monitor()
        clearOnset()
    }

    private func clearOnset() {
        onset = nil
        retainedFrames = 0
        preRoll.removeAll(keepingCapacity: true)
    }

    private func remember(_ pcm: AVAudioPCMBuffer) {
        preRoll.append(pcm)
        retainedFrames += Int(pcm.frameLength)
        let limit = Int(pcm.format.sampleRate * 0.35)
        while retainedFrames > limit || preRoll.count > 60 {
            retainedFrames -= Int(preRoll.removeFirst().frameLength)
        }
    }

    private func consume(_ ticket: UUID) {
        guard let graph else { return }
        guard UIApplication.shared.applicationState == .active else { stopAndEmit(.interrupted); return }
        guard graph.engine.isRunning else { stopAndEmit(.routeChanged); return }
        let time = now
        if let since = finishingSince, time - since > 5 { stopAndEmit(.failed(.recognition)); return }
        if let since = listeningSince, time - since > 50 {
            listeningSince = nil
            onEvent?(.speechEnded)
            guard ticket == sessionID else { return }
        }
        if speechID != nil {
            if time - speechSince > (playout.enqueued ? 85 : 12) {
                stopAndEmit(.failed(.synthesis))
                return
            }
            if graph.meter.hasOutput(), playout.renderedFirstSample() { onEvent?(.playbackBegan) }
        }
        // Bound work per turn. A blocked UI cannot cause an unbounded queue.
        for _ in 0..<16 {
            guard ticket == sessionID else { return }
            guard let pcm = AVAudioPCMBuffer(pcmFormat: graph.input, frameCapacity: graph.packetSize),
                  let samples = pcm.floatChannelData?[0] else { stopAndEmit(.failed(.audio)); return }
            let frames = graph.ring.drain(into: samples, maximum: Int(graph.packetSize))
            guard frames >= 0 else { stopAndEmit(.failed(.audio)); return }
            if frames == 0 { break }
            pcm.frameLength = AVAudioFrameCount(frames)
            lastInput = time
            audio.push(pcm, from: .microphone)
            if let request { request.append(pcm) }
            else if recognitionID == nil { remember(pcm) }
            guard finishingSince == nil else { continue }
            let edge = activity.consume(UnsafeBufferPointer(start: samples, count: frames),
                                        rate: graph.input.sampleRate, playing: playout.rendered)
            switch edge {
            case .began:
                if request == nil { onset = time }
                onEvent?(.speechBegan)
            case .ended: onEvent?(.speechEnded)
            case .silence:
                cancelListening()
                onEvent?(.silence)
            case nil: break
            }
        }
        if ticket == sessionID, time - lastInput > 2 { stopAndEmit(.failed(.audio)) }
    }

    func speak(_ text: String) throws {
        guard let graph, graph.engine.isRunning, graph.routeIsCurrent, let voice else { throw Issue.unavailable }
        guard speechID == nil, recognitionID == nil, !text.isEmpty, text.utf8.count <= 4_096 else {
            throw Issue.synthesis
        }
        let token = UUID()
        speechID = token
        speechSince = now
        playout = VoicePlayout06()
        converter = VoiceRateConverter06(graph.output)
        let writer = AVSpeechSynthesizer()
        self.writer = writer
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        let budget = VoiceSynthesisBudget08()
        synthesisBudget = budget
        writer.write(utterance) { @Sendable [weak self] buffer in
            let pcm = buffer as? AVAudioPCMBuffer
            let decision = budget.reserve(frames: pcm.map { Int($0.frameLength) } ?? -1,
                rate: buffer.format.sampleRate, channels: Int(buffer.format.channelCount),
                bytesPerFrame: Int(buffer.format.streamDescription.pointee.mBytesPerFrame))
            let chunk: VoiceSynthesisChunk06
            switch decision {
            case .accept: chunk = VoiceSynthesisChunk06(buffer)
            case .end: chunk = .end
            case .fail: chunk = .invalid
            case .discard: return
            }
            DispatchQueue.main.async { [weak self] in self?.schedule(chunk, token: token) }
        }
    }

    private func schedule(_ chunk: VoiceSynthesisChunk06, token: UUID) {
        guard speechID == token, !playout.sealed, let graph, let converter else { return }
        guard UIApplication.shared.applicationState == .active else { stopAndEmit(.interrupted); return }
        guard graph.engine.isRunning, graph.routeIsCurrent else { stopAndEmit(.routeChanged); return }
        do {
            switch chunk {
            case .invalid: throw Issue.synthesis
            case .pcm(let input):
                if let pcm = try converter.convert(input) { play(pcm, graph, token) }
            case .end:
                if let tail = try converter.convert(nil) { play(tail, graph, token) }
                playout.end()
                guard playout.enqueued else { throw Issue.synthesis }
                completeIfHeard(token)
            }
        } catch { stopAndEmit(.failed(.synthesis)) }
    }

    private func play(_ pcm: AVAudioPCMBuffer, _ graph: VoiceIOGraph06, _ token: UUID) {
        if !playout.enqueued { graph.meter.arm(true) }
        playout.scheduled()
        graph.player.scheduleBuffer(pcm, at: nil, options: [], completionCallbackType: .dataPlayedBack) {
            @Sendable [weak self] _ in
            // Never stop the player from inside its render completion callback.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.speechID == token else { return }
                self.playout.played()
                self.completeIfHeard(token)
            }
        }
        if !graph.player.isPlaying { graph.player.play() }
    }

    private func completeIfHeard(_ token: UUID) {
        guard speechID == token, playout.finished else { return }
        guard UIApplication.shared.applicationState == .active else { stopAndEmit(.interrupted); return }
        guard let graph, graph.engine.isRunning, graph.routeIsCurrent else {
            stopAndEmit(.routeChanged)
            return
        }
        // A very short phrase may reach the hardware before the first poll.
        if playout.renderedFirstSample() { onEvent?(.playbackBegan) }
        guard speechID == token else { return }
        stopSpeaking()
        onEvent?(.playbackEnded)
    }

    func stopSpeaking() {
        speechID = nil
        synthesisBudget?.cancel()
        synthesisBudget = nil
        graph?.player.stop()
        graph?.meter.arm(false)
        writer?.stopSpeaking(at: .immediate)
        writer = nil
        converter = nil
        playout = VoicePlayout06()
    }

    private func observe(_ graph: VoiceIOGraph06, ticket: UUID) {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
            AVAudioSession.mediaServicesWereLostNotification, AVAudioSession.mediaServicesWereResetNotification,
            .AVAudioEngineConfigurationChange, UIApplication.willResignActiveNotification,
            UIApplication.didEnterBackgroundNotification
        ]
        for name in names {
            let subject: AnyObject? = name == .AVAudioEngineConfigurationChange ? graph.engine : nil
            callbacks.append(center.addObserver(forName: name, object: subject, queue: nil) {
                @Sendable [weak self] notice in
                let raw = notice.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                let reason = notice.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                // Engine notifications can arrive under an internal lock.
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.sessionID == ticket, let current = self.graph else { return }
                    switch name {
                    case AVAudioSession.interruptionNotification:
                        guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
                        self.stopAndEmit(.interrupted)
                    case AVAudioSession.routeChangeNotification, .AVAudioEngineConfigurationChange:
                        if !current.engine.isRunning || !current.routeIsCurrent ||
                           reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                            self.stopAndEmit(.routeChanged)
                        }
                    default: self.stopAndEmit(.interrupted)
                    }
                }
            })
        }
    }

    func stop() {
        sessionID = UUID()
        for token in callbacks { NotificationCenter.default.removeObserver(token) }
        callbacks.removeAll()
        poll?.cancel()
        poll = nil
        cancelListening()
        stopSpeaking()
        graph?.close()
        graph = nil
        recognizer = nil
        voice = nil
        activity = VoiceActivity06()
        audio.reset()
    }

    private func stopAndEmit(_ event: Event) {
        stop()
        onEvent?(event)
    }

    deinit {
        poll?.cancel()
        for token in callbacks { NotificationCenter.default.removeObserver(token) }
        synthesisBudget?.cancel()
        writer?.stopSpeaking(at: .immediate)
        request?.endAudio()
        recognition?.cancel()
        graph?.close()
    }
}
#endif
