#if IUMRAH_AI_PILOT
import Foundation
import SwiftUI

/// One foreground owner for the audio graph. It borrows a conversation,
/// never a payment, booking or navigation capability.
@MainActor
final class VoiceDialog06: ObservableObject {
    enum Phase: Equatable {
        case idle, checking, permission, listening, finalizing, thinking, searching, speaking
        case interrupted, paused, denied, offline, failed
    }
    enum Issue: Equatable { case permission, route, provider, unsupported, silence, network, other }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var problem: Issue?
    @Published private(set) var partial = ""
    @Published private(set) var test = false
    @Published private(set) var turn: String?
    @Published private(set) var mic = false
    @Published private(set) var captured = false
    @Published private(set) var fallback = ""
    @Published private(set) var code: String?
    // A recognized local question is consumed before dispatch to the text model.
    var onLocalQuestion: ((String) -> Bool)?
    let io: VoiceAudioIO06
    let chat: String
    let language: String
    let locale: String
    private let store: IumrahAIStore
    private var token: String?
    private var providerRevision: Int?
    private var task: Task<Void, Never>?
    private var deadline: Task<Void, Never>?
    private var generation = UUID()
    private var phrases = VoicePhrases06()
    private var playing: VoicePhrases06.Phrase?
    private var replying = false
    private var submitted: ContinuousClock.Instant?
    private var firstSample = false

    init(store: IumrahAIStore, chat: String, language: String, locale: String) {
        self.store = store
        self.chat = chat
        self.language = language
        self.locale = locale
        self.io = VoiceAudioIO06()
    }

    var canInterrupt: Bool { replying && mic && !test }
    var active: Bool { mic || phase == .checking || phase == .permission }
    var current: AIAnswer? {
        guard valid, store.dialog.id == chat, let turn, let last = store.dialog.turns.last,
              last.id == turn, last.variantIndex == 0 else { return nil }
        return last
    }
    private var valid: Bool {
        guard let token, let grant = store.voiceGrant(in: chat) else { return false }
        return grant.token == token
    }

    func start(local: Bool, online: Bool) {
        // A local test cannot become a network conversation until explicitly closed.
        guard local || !test, !active, store.generatingDialogID == nil, store.choosing == nil,
              let grant = store.voiceGrant(in: chat) else { return }
        guard local || online else { finish(.offline, .network); return }
        guard VoiceAudioIO06.available(locale: locale) else { finish(.failed, .unsupported); return }
        test = local
        partial = ""
        fallback = ""
        code = nil
        turn = nil
        problem = nil
        token = grant.token
        let key = UUID()
        generation = key
        phase = local ? .permission : .checking
        io.onEvent = { [weak self] evt in
            guard let self, key == generation else { return }
            handle(evt)
        }
        task = Task { [weak self] in
            guard let self else { return }
            do {
                if !local {
                    let revision = try await IumrahAIConnection.shared.voiceAccess(grant)
                    guard key == generation, !Task.isCancelled else { return }
                    guard valid else { close(); return }
                    providerRevision = revision
                }
                phase = .permission
                try await io.start(locale: locale)
                guard key == generation, !Task.isCancelled else { return }
                guard valid else { finish(.interrupted); return }
                mic = true
                listen()
            } catch {
                guard key == generation, !Task.isCancelled else { return }
                if let issue = error as? VoiceAudioIO06.Issue { audioFailure(issue) }
                else if let failure = error as? AIFailure, failure.code == "unpaired" {
                    if valid { store.clearSession() }
                    finish(.denied, .permission)
                } else if (error as? AIFailure)?.code == "voice_off" {
                    finish(.failed, .provider)
                } else { finish(.offline, .network) }
            }
        }
    }

    func endPhrase() {
        guard mic, phase == .listening, captured else { return }
        phase = .finalizing
        arm(5)
        io.endListening()
    }

    func interrupt() {
        guard canInterrupt, valid else { return }
        let start = ContinuousClock.now
        io.stopSpeaking()
        let hadAudio = playing != nil
        cancelReply()
        if hadAudio { voiceMeasure("barge.stop.return", since: start) }
        listen()
    }

    func pause() { finish(.paused) }
    func close() {
        finish(.idle)
        test = false
        turn = nil
        partial = ""
        fallback = ""
        code = nil
    }

    func suspend() {
        // System permission sheets can briefly make the app inactive. The view
        // excludes those sheets. Scrub even a paused local test on real exit.
        if active || !partial.isEmpty || !fallback.isEmpty {
            finish(.interrupted, .route)
        }
    }

    func offline() {
        guard active, !test else { return }
        finish(.offline, .network)
    }

    func checkIdentity() {
        if token != nil && !valid { close() }
    }

    var editableFallback: String? {
        guard !active, !test, valid, !fallback.isEmpty else { return nil }
        return fallback
    }

    func receive() {
        guard replying, mic, !test else { return }
        guard valid, let value = current else { close(); return }
        if let failure = value.error {
            code = failure
            switch failure {
            case "voice_changed", "provider_off", "voice_off": finish(.failed, .provider)
            case "unavailable", "incomplete": finish(.offline, .network)
            default: finish(.failed, .other)
            }
            return
        }
        // Only a fully played phrase is recorded as heard. Network completion
        // does not imply playback completion.
        guard playing == nil else { return }
        if let phrase = phrases.next(value.text, complete: value.complete) {
            playing = phrase
            if phase != .speaking { phase = .thinking }
            arm(60)
            do { try io.speak(phrase.spoken) } catch { finish(.failed, .other) }
        } else if value.complete {
            replying = false
            listen()
        } else {
            phase = store.searching ? .searching : .thinking
        }
    }

    private func listen() {
        guard valid, mic else { finish(.interrupted); return }
        deadline?.cancel()
        partial = ""
        captured = false
        phase = .listening
        do { try io.listen() }
        catch { audioFailure((error as? VoiceAudioIO06.Issue) ?? .recognition) }
    }

    private func handle(_ event: VoiceAudioIO06.Event) {
        guard active, valid else { close(); return }
        switch event {
        case .speechBegan:
            if canInterrupt { interrupt() }
            if phase == .listening { captured = true }
        case .speechEnded: endPhrase()
        case .silence:
            if phase == .listening { finish(.paused, .silence) }
        case .transcript(let value, let final):
            guard mic, phase == .listening || phase == .finalizing else { return }
            guard AITurnRequest.textIssue(value) == nil else { finish(.failed, .other); return }
            partial = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !partial.isEmpty { captured = true }
            if final { recognized(partial) }
        case .playbackBegan:
            guard mic, playing != nil else { return }
            phase = .speaking
            if !firstSample, let submitted {
                firstSample = true
                voiceMeasure("recognition.final.to.audio", since: submitted)
            }
        case .playbackEnded:
            guard let phrase = playing, mic else { return }
            playing = nil
            deadline?.cancel()
            if test { finish(.paused); return }
            guard replying, let value = current else { close(); return }
            store.playedVoice(chat: chat, turn: value.id, variant: value.variantIndex, through: phrase.end, spoken: phrase.spoken)
            receive()
        case .interrupted, .routeChanged: finish(.interrupted, .route)
        case .failed(let issue): audioFailure(issue)
        }
    }

    private func recognized(_ text: String) {
        deadline?.cancel()
        guard !text.isEmpty else { finish(.paused, .silence); return }
        submitted = .now
        firstSample = false
        phase = .thinking
        captured = false
        if test {
            // Explicit microphone test. No history, server, or provider request.
            let preview = String(text.prefix(320))
            playing = .init(spoken: preview, end: preview.utf8.count)
            arm(60)
            do { try io.speak(preview) } catch { finish(.failed, .other) }
            return
        }
        if onLocalQuestion?(text) == true {
            close()
            return
        }
        guard let providerRevision, valid, let id = store.askByVoice(text, locale: language, chat: chat,
                                                                   providerRevision: providerRevision) else {
            fallback = text
            code = store.notice
            finish(.failed, .other)
            return
        }
        partial = ""
        turn = id
        phrases = VoicePhrases06()
        replying = true
        receive()
    }

    private func arm(_ seconds: Int) {
        deadline?.cancel()
        let key = generation
        deadline = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard let self, key == generation, active else { return }
            finish(.failed, .other)
        }
    }

    private func cancelReply() {
        let wasReplying = replying
        if replying, let turn, store.running == turn, store.dialog.id == chat { store.stop() }
        playing = nil
        replying = false
        deadline?.cancel()
        deadline = nil
        if wasReplying { store.persist() }
    }

    private func finish(_ state: Phase, _ issue: Issue? = nil) {
        generation = UUID()
        io.onEvent = nil
        task?.cancel()
        task = nil
        io.stop()
        mic = false
        cancelReply()
        if !test && (phase == .listening || phase == .finalizing) && state != .idle { fallback = partial }
        if state == .interrupted || state == .idle || state == .denied {
            partial = ""
            fallback = ""
            turn = nil
        }
        captured = false
        providerRevision = nil
        // Keep a paused transcript bound to its current grant until it is
        // cleared. A late grant change must also invalidate inactive content.
        if turn == nil && partial.isEmpty && fallback.isEmpty { token = nil }
        phase = state
        problem = issue
    }

    private func audioFailure(_ issue: VoiceAudioIO06.Issue) {
        switch issue {
        case .microphoneDenied, .speechDenied: finish(.denied, .permission)
        case .unsupported, .unavailable: finish(.failed, .unsupported)
        default: finish(.failed, .other)
        }
    }

    private func voiceMeasure(_ name: String, since start: ContinuousClock.Instant) {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-iumrahVoiceMetrics") else { return }
        let elapsed = start.duration(to: .now).components
        let ms = Double(elapsed.seconds) * 1_000 + Double(elapsed.attoseconds) / 1e15
        // Numbers only. No voice, transcript, identity, key, or location.
        NSLog("iumrah.voice.%@ %.1f ms", name, ms)
        #endif
    }
}
#endif
