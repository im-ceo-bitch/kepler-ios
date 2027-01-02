#if IUMRAH_AI_PILOT
import SwiftUI
import IumrahVoiceCore

@MainActor
struct VoiceScreen06: View {
    @ObservedObject var store: IumrahAIStore
    @StateObject private var dialog: VoiceDialog06
    let copy: IumrahAICopy
    let online: Bool
    let showTrip: (AITripPanel) -> Void
    let editTrip: () -> Void
    let returnToChat: (String?) -> Void
    let routePrivate: (CompanionIntent07) -> Void
    @Environment(\.scenePhase) private var scene
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var testConfirmation = false

    init(store: IumrahAIStore, chat: String, copy: IumrahAICopy, online: Bool,
         showTrip: @escaping (AITripPanel) -> Void, editTrip: @escaping () -> Void, returnToChat: @escaping (String?) -> Void,
         routePrivate: @escaping (CompanionIntent07) -> Void) {
        self.store = store
        self.copy = copy
        self.online = online
        self.showTrip = showTrip
        self.editTrip = editTrip
        self.returnToChat = returnToChat
        self.routePrivate = routePrivate
        _dialog = StateObject(wrappedValue: VoiceDialog06(store: store, chat: chat, language: copy.language.rawValue,
            locale: copy.language.localeIdentifier.replacingOccurrences(of: "_", with: "-")))
    }

    private var pose: VoiceState {
        switch dialog.phase {
        case .listening, .finalizing: return .listening
        case .thinking, .searching, .checking: return .thinking
        case .speaking: return .speaking
        default: return .idle
        }
    }
    private var title: String {
        switch dialog.phase {
        case .idle: return copy.voiceReady
        case .checking: return copy.voiceChecking
        case .permission: return copy.voicePermission
        case .listening: return dialog.test ? copy.voiceStartTest : copy.voiceListening
        case .finalizing: return copy.voiceFinishing
        case .thinking: return copy.thinking
        case .searching: return copy.searching
        case .speaking: return copy.voiceSpeaking
        case .paused: return copy.voicePaused
        case .denied, .failed: return copy.voiceUnavailable
        case .interrupted: return copy.voiceInterrupted
        case .offline: return copy.voiceOffline
        }
    }

    private var explanation: String? {
        switch dialog.problem {
        case .permission: return copy.voiceDenied
        case .route: return copy.voiceChanged
        case .unsupported: return copy.voiceUnsupported
        case .provider: return copy.voiceProvider
        case .silence: return copy.voiceSilence
        case .network: return copy.noNetwork
        case .other: return dialog.code.map(copy.error) ?? copy.voiceProblem
        case nil:
            if dialog.test { return copy.voiceTestDetail }
            if dialog.phase == .idle {
                if !online { return copy.noNetwork }
                if store.modelReady == false { return copy.voiceProvider }
                return copy.voicePrivacy
            }
            return nil
        }
    }
    private var authorized: Bool {
        active && !observer && !suppressed && store.paired && store.dialog.id == dialog.chat
    }
    private var visible: Bool { scene == .active && authorized }

    var body: some View {
        GeometryReader { g in
            let accessible = size.isAccessibilitySize
            let compact = g.size.height < 540
            let withAnswer = dialog.current != nil || !dialog.partial.isEmpty
            let usableWidth = max(0, g.size.width - 40)
            let diameter = min(usableWidth, min(394, g.size.height * (accessible || compact ? 0.30 : withAnswer ? 0.33 : 0.46)))
            VStack(spacing: 0) {
                header(compact: compact)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 14) {
                            IumrahVoiceCore(state: pose, audio: dialog.io.audio, isActive: visible)
                                .frame(width: diameter, height: diameter)
                                .frame(maxWidth: .infinity)
                                .animation(reduced ? nil : .easeInOut(duration: 0.32), value: withAnswer)
                            Text(title).font(.title2.bold()).multilineTextAlignment(.center)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("iumrah.ai.voice.state")
                            if let explanation {
                                Text(explanation).font(.callout).foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center).frame(maxWidth: 410)
                            }
                            captions
                            Color.clear.frame(height: 1).id("voice.captions")
                            if let value = dialog.current, value.complete, value.error == nil {
                                result(value)
                            }
                            if accessible || compact { controls }
                        }
                        .frame(maxWidth: 620).padding(.horizontal, 20).padding(.bottom, 16)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                    .onChange(of: dialog.turn) { _, turn in
                        if turn != nil && !voiceOver && !accessible { proxy.scrollTo("voice.captions", anchor: .bottom) }
                    }
                }
                if !accessible && !compact { controls.padding(.horizontal, 20).padding(.bottom, 12) }
            }
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .opacity(visible ? 1 : 0)
        .privacySensitive()
        .interactiveDismissDisabled(dialog.active)
        .confirmationDialog(copy.voiceTesting, isPresented: $testConfirmation, titleVisibility: .visible) {
            Button(copy.voiceReplay) {
                guard visible else { return }
                dialog.start(local: true, online: online)
            }.accessibilityIdentifier("iumrah.ai.voice.test.start")
            Button(copy.cancelPlan, role: .cancel) {}
        } message: {
            Text(copy.voiceStartTest + ". " + copy.voiceTestDetail)
        }
        .onChange(of: store.revision) { _, _ in dialog.checkIdentity(); dialog.receive() }
        .onChange(of: store.searching) { _, _ in dialog.receive() }
        .onChange(of: authorized, initial: true) { _, allowed in if !allowed { close() } }
        .onChange(of: copy.language.rawValue) { _, id in if id != dialog.language { close() } }
        .onChange(of: online) { _, available in if !available { dialog.offline() } }
        .onChange(of: scene) { _, stage in
            if stage == .background || (stage != .active && dialog.phase != .permission) { dialog.suspend() }
            if stage == .active { dialog.checkIdentity() }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("iumrah.pilot.access.ended"))) { message in
            if message.object as? String == store.pilotScope { close() }
        }
        .onAppear {
            dialog.onLocalQuestion = { [routePrivate, dismiss] text in
                guard let request = CompanionIntent07.detect(text) else { return false }
                routePrivate(request)
                dismiss()
                return true
            }
        }
        .onDisappear { dialog.onLocalQuestion = nil; dialog.close() }
    }

    private func header(compact: Bool) -> some View {
        HStack(spacing: 12) {
            Button { close() } label: {
                Image(systemName: "chevron.down").font(.body.weight(.semibold)).frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.11), in: Circle())
            }.accessibilityLabel(copy.voiceToChat).accessibilityIdentifier("iumrah.ai.voice.close")
            VStack(spacing: 3) {
                Text(dialog.test ? copy.voiceTesting : "iumrah AI").font(.headline)
                Label(dialog.mic ? copy.voiceMicOn : copy.voicePaused, systemImage: dialog.mic ? "mic.fill" : "mic.slash")
                    .font(.caption).foregroundStyle(dialog.mic ? Color.mint : Color.secondary)
                    .multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity)
            if dialog.mic && (size.isAccessibilitySize || compact) {
                Button { dialog.pause() } label: {
                    Image(systemName: "mic.slash.fill").font(.body.weight(.medium))
                        .frame(width: 48, height: 48)
                        .background(Color.white.opacity(0.14), in: Circle())
                }.accessibilityLabel(copy.voicePause).accessibilityIdentifier("iumrah.ai.voice.quickPause")
            } else {
                Color.clear.frame(width: 48, height: 48).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    @ViewBuilder private var captions: some View {
        if !dialog.partial.isEmpty {
            Text(verbatim: dialog.partial).font(.title3.weight(.medium)).multilineTextAlignment(.center)
                .accessibilityIdentifier("iumrah.ai.voice.partial")
        } else if let value = dialog.current {
            VStack(alignment: .leading, spacing: 13) {
                Text(verbatim: value.question).font(.callout).foregroundStyle(.secondary)
                if !value.text.isEmpty {
                    // Share the chat formatter. Flattening Markdown here could
                    // present a crossed-out amount as a second valid price.
                    IumrahAIMarkdown(text: value.text, complete: value.complete || value.error != nil,
                                     turnID: value.id, isAnswer: value.complete && value.error == nil)
                        .id(value.id)
                        .accessibilityIdentifier("iumrah.ai.voice.transcript")
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func result(_ value: AIAnswer) -> some View {
        if let trip = value.journey, trip.rich != nil {
            AITripDeck(result: trip, choice: value.choice, copy: copy, enabled: online,
                       open: { offer in
                guard visible, dialog.current?.id == value.id else { return }
                let panel = AITripPanel(chat: dialog.chat, turn: value.id, variant: value.variantIndex, offer: offer)
                dialog.close()
                showTrip(panel)
                dismiss()
            }, edit: {
                guard visible else { return }
                dialog.close()
                editTrip()
                dismiss()
            })
            .id(value.id)
            Text(copy.voiceConfirmText).font(.footnote).foregroundStyle(.secondary)
        } else if let hotels = value.hotels, !hotels.isEmpty {
            Button { close() } label: {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(hotels) { hotel in
                        Label(hotel.name, systemImage: "bed.double").multilineTextAlignment(.leading)
                    }
                    Label(copy.voiceCard, systemImage: "arrow.forward").fontWeight(.semibold)
                }.frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18).background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 24))
            }.buttonStyle(.plain)
        } else if value.suggestion != nil || value.journey != nil {
            Button { close() } label: {
                Label(copy.voiceCard, systemImage: "text.bubble").font(.headline).frame(minHeight: 52)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            if dialog.active {
                HStack(spacing: 20) {
                    round(dialog.test ? copy.voiceTestDone : copy.voicePause, "mic.slash.fill", "pause") { dialog.pause() }
                    if dialog.canInterrupt {
                        round(copy.voiceBarge, "waveform", "barge", primary: true) { dialog.interrupt() }
                    } else if dialog.phase == .listening {
                        round(copy.voiceSend, "arrow.up", "send", primary: true) { dialog.endPhrase() }
                            .disabled(!dialog.captured).opacity(dialog.captured ? 1 : 0.42)
                    } else {
                        ProgressView().tint(.white).frame(width: 68, height: 68)
                    }
                    round(copy.voiceEnd, "xmark", "end") { close() }
                }
                if dialog.canInterrupt { Text(copy.voiceBarge).font(.footnote).foregroundStyle(.secondary) }
            } else {
                if dialog.editableFallback != nil {
                    Button(copy.voiceRetryText) {
                        guard visible else { return }
                        close(dialog.editableFallback)
                    }.frame(minHeight: 44)
                }
                if dialog.test {
                    primary(copy.voiceTestDone) { dialog.close() }
                    if dialog.problem != .permission && dialog.problem != .unsupported {
                        Button(copy.voiceTesting) {
                            guard visible else { return }
                            dialog.start(local: true, online: online)
                        }.frame(minHeight: 48).accessibilityIdentifier("iumrah.ai.voice.retest")
                    }
                } else if dialog.problem == .permission || dialog.problem == .unsupported {
                    primary(copy.voiceToChat) { close() }
                } else {
                    primary(dialog.phase == .idle ? copy.voiceStart : dialog.phase == .offline ? copy.voiceReconnect : copy.voiceResume) {
                        guard visible else { return }
                        dialog.start(local: false, online: online)
                    }
                    .disabled(!online || store.generatingDialogID != nil)
                    .opacity(online ? 1 : 0.5)
                    Button { testConfirmation = true } label: {
                        Label(copy.voiceTesting, systemImage: "waveform").font(.callout.weight(.medium))
                            .frame(minHeight: 48)
                    }.accessibilityIdentifier("iumrah.ai.voice.test")
                }
            }
        }.frame(maxWidth: 510)
    }
    private func primary(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: "waveform")
                .multilineTextAlignment(.center).font(.headline)
                .foregroundStyle(.black).padding(.horizontal, 18).padding(.vertical, 15)
                .frame(maxWidth: .infinity, minHeight: 58).background(.white, in: Capsule())
        }.accessibilityIdentifier("iumrah.ai.voice.start")
    }
    private func round(_ title: String, _ symbol: String, _ id: String, primary: Bool = false,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title3.weight(.semibold))
                .foregroundStyle(primary ? .black : Color.white)
                .frame(width: primary ? 68 : 56, height: primary ? 68 : 56)
                .background(primary ? Color.white : Color.white.opacity(0.14), in: Circle())
        }.accessibilityLabel(title).accessibilityIdentifier("iumrah.ai.voice." + id)
    }
    private func close(_ text: String? = nil) {
        dialog.close()
        returnToChat(text)
        dismiss()
    }
}
#endif
