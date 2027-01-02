#if IUMRAH_AI_PILOT
import SwiftUI
import UIKit

/// Geometry can change at display frequency. Only crossing the follow threshold
/// publishes new SwiftUI state. The saved reading location is a stable turn ID.
@MainActor
private final class AIReadingDriver: ObservableObject {
    private var policy: AIReadingPolicy
    private var passiveScroll: Task<Void,Never>?
    private var settling = false
    private var previousBounds: AIReadingPolicy.Bounds?
    @Published private(set) var detached: Bool
    init(_ id: String?) {
        policy = AIReadingPolicy(readingID: id)
        detached = id != nil
    }
    deinit { passiveScroll?.cancel() }
    func start() -> AIReadingPolicy.Command { policy.open() }
    func begin() {
        passiveScroll?.cancel()
        settling = false
        policy.began()
    }
    func updated(_ b: AIReadingPolicy.Bounds, move: @escaping (AIReadingPolicy.Command) -> Void,
                 save: @escaping (String?) -> Void) {
        let before = policy.bookmark
        let action = policy.update(b)
        if detached == policy.following { detached = !policy.following }
        if before != policy.bookmark { save(policy.bookmark) }
        // On iOS 17, do not extend deceleration because of streaming content growth.
        if settling, let prior = previousBounds, prior.offset != b.offset,
           prior.viewport == b.viewport && prior.height == b.height { finishLegacy(move) }
        previousBounds = b
        move(action)
    }
    func seen(_ id: String, save: (String?) -> Void) {
        let previous = policy.bookmark
        policy.visible(id)
        if previous != policy.bookmark { save(policy.bookmark) }
    }
    func finish() -> AIReadingPolicy.Command { policy.ended() }
    func finishLegacy(_ move: @escaping (AIReadingPolicy.Command) -> Void) {
        passiveScroll?.cancel()
        settling = true
        passiveScroll = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
            guard let self else { return }
            settling = false
            move(finish())
        }
    }
    func jump() -> AIReadingPolicy.Command {
        passiveScroll?.cancel()
        settling = false
        detached = false
        return policy.latest()
    }
    func disappear() {
        passiveScroll?.cancel()
        settling = false
        _ = policy.ended()
    }
}

private struct AIGestureObserver: ViewModifier {
    let driver: AIReadingDriver
    let move: (AIReadingPolicy.Command) -> Void
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 18.0, macCatalyst 18.0, *) {
            content.onScrollPhaseChange { _, next in
                switch next {
                case .tracking, .interacting, .decelerating: driver.begin()
                case .idle: move(driver.finish())
                default: break
                }
            }
        } else {
            content.simultaneousGesture(DragGesture(minimumDistance: 5)
                .onChanged { _ in driver.begin() }
                .onEnded { _ in driver.finishLegacy(move) })
        }
    }
}

@MainActor
struct IumrahAITranscript: View {
    @ObservedObject var store: IumrahAIStore
    let copy: IumrahAICopy
    let typing: Binding<Bool>
    let visible: Bool
    let online: Bool
    let checking: Bool
    let refresh: () -> Void
    let companionRequest: Int
    let directCompanion: Bool
    private let chatID: String
    @StateObject private var driver: AIReadingDriver
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeScale
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var detail: String?
    private var constrained: Bool { typeScale.isAccessibilitySize || verticalSize == .compact }
    @State private var paused: AIAnswer?
    @State private var jump = 0
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var chrome: AppChromeStore
    @State private var planningContext: String?
    @State private var planning: AIJourneyEditor?
    @State private var trip: AITripPanel?
    @StateObject private var companionMemory: CompanionMemory07
    @State private var companion: CompanionIntent07?
    @State private var voiceQuestion: CompanionIntent07?
    @State private var pendingRoute: (TripFeed07Scope?, IumrahTripPanel, Bool)?
    @EnvironmentObject private var account07: IumrahAccountStore
    @EnvironmentObject private var settings07: AppSettingsStore
    @Environment(\.iumrahObserverNavigation) private var observing07
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed07
    @State private var showingVoice = false
    @State private var lastTurnBeforeVoice: String?
    @State private var voiceTrip: AITripPanel?
    @State private var voiceEdit = false
    @State private var voiceDraft: String?
    @State private var presented = false

    init(store: IumrahAIStore, copy: IumrahAICopy, typing: Binding<Bool>, visible: Bool,
         online: Bool, checking: Bool, refresh: @escaping () -> Void,
         companionRequest: Int, directCompanion: Bool) {
        self.companionRequest = companionRequest
        self.directCompanion = directCompanion
        self.store = store
        self.copy = copy
        self.typing = typing
        self.visible = visible
        self.online = online
        self.checking = checking
        self.refresh = refresh
        let dialog = store.dialog
        chatID = dialog.id
        _companionMemory = StateObject(wrappedValue: CompanionMemory07(store: store, chat: dialog.id))
        _driver = StateObject(wrappedValue: AIReadingDriver(dialog.readingID))
    }

    private var canStart: Bool { visible && presented && online && store.generatingDialogID == nil && store.choosing == nil && paused == nil }
    private var locale: String { copy.language.rawValue }
    private var empty: Bool { store.dialog.turns.isEmpty }
    private var runningHere: Bool { store.running != nil }
    private var canTalk: Bool { canStart && store.modelReady != false }
    private static let tail = "iumrah.transcript.end"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if empty {
                        IumrahAITravelAdvice()
                        if store.hasImportedDraft(in: chatID) { importedDraft }
                        else { greeting }
                    }
                    else { messages }
                    Color.clear.frame(height: 16).id(Self.tail)
                }
                .frame(maxWidth: 680)
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: AIReadingPolicy.Bounds.self) { proxy in
                    let frame = proxy.bounds(of: .scrollView) ?? .zero
                    return .init(offset: Int(frame.minY.rounded()), viewport: Int(frame.height.rounded()),
                                 height: Int(proxy.size.height.rounded()))
                } action: { bounds in
                    guard !empty && presented && visible else { return }
                    driver.updated(bounds, move: { scroll($0, proxy) }, save: bookmark)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .modifier(AIGestureObserver(driver: driver) { scroll($0, proxy) })
            .accessibilityIdentifier("iumrah.ai.transcript")
            .overlay(alignment: .bottom) {
                if driver.detached && !empty {
                    Button {
                        withAnimation(reduce ? nil : .easeOut(duration: 0.22)) {
                            bookmark(nil)
                            scroll(driver.jump(), proxy)
                        }
                    } label: {
                        Image(systemName: "arrow.down")
                            .font(.body.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .background(Color.iumrahRaisedBackground, in: Circle())
                            .overlay(Circle().stroke(Color.primary.opacity(0.12), lineWidth: 0.75))
                    }
                    .buttonStyle(.plain).accessibilityLabel(copy.latest)
                    .accessibilityIdentifier("iumrah.ai.latest").padding(.bottom, 8)
                }
            }
            .onAppear {
                presented = true
                if !empty && visible { scroll(driver.start(), proxy) }
            }
            .onChange(of: visible) { _, on in
                if on && presented && !empty { scroll(driver.start(), proxy) }
            }
            .onDisappear { presented = false; driver.disappear() }
            .onChange(of: jump) { _, _ in
                bookmark(nil)
                scroll(driver.jump(), proxy)
            }
            .onChange(of: store.running) { old, current in
                if old != nil, current == nil, !showingVoice, visible, presented, voiceOver, paused == nil, !driver.detached,
                   let last = store.dialog.turns.last, last.id == old {
                    UIAccessibility.post(notification: .announcement, argument: last.error.map(copy.error) ?? copy.finished)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { inputBar }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !empty && !constrained && !typing.wrappedValue && !runningHere && companionMemory.choice.enabled {
                nudge(compact: true).padding(.horizontal, 16)
            }
        }
        .onAppear { companionMemory.restore() }
        .onChange(of: companionRequest) { _, _ in showCompanion(.overview) }
        .toolbar {
            if directCompanion {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showCompanion(.overview) } label: {
                        Image(systemName: "calendar.badge.clock").frame(minWidth: 44, minHeight: 44)
                    }.accessibilityLabel(CompanionCopy07(language: copy.language).myTrip)
                        .accessibilityIdentifier("iumrah.ai.companion")
                        .disabled(!mayOpenVoice)
                }
            }
        }
        .sheet(item: $companion, onDismiss: returnedFromCompanion) { item in
            CompanionHub07(intent: item, memory: companionMemory) { scope, panel, care in
                pendingRoute = (scope, panel, care)
            }
        }
        .fullScreenCover(isPresented: $showingVoice, onDismiss: returnedFromVoice) {
            VoiceScreen06(store: store, chat: chatID, copy: copy, online: online,
                          showTrip: { voiceTrip = $0 },
                          editTrip: { voiceEdit = true },
                          returnToChat: { voiceDraft = $0 },
                          routePrivate: { voiceQuestion = $0 })
        }
        .sheet(item: $trip) { panel in
            AITripReview(panel: panel, store: store, copy: copy, online: online) { query in
                guard store.dialog.id == chatID, online, store.paired, visible,
                      store.generatingDialogID == nil, store.choosing == nil, paused == nil else { return false }
                store.plan(query, label: copy.requestTitle(query), locale: locale, in: chatID)
                followRequest()
                return runningHere
            }
        }
        .sheet(item: $planning) { editor in
            AIJourneySheet(editor: editor, copy: copy, available: online, notice: store.notice) { query in
                guard planningContext == store.dialog.activeJourney?.context else { return false }
                // A full-screen sheet may hide the transcript on compact devices.
                guard store.dialog.id == chatID, online, store.paired, visible,
                      store.generatingDialogID == nil, paused == nil else { return false }
                store.plan(query, label: copy.requestTitle(query), locale: locale, in: chatID)
                followRequest()
                return runningHere
            }
            .presentationDragIndicator(.visible)
        }
        .onChange(of: visible) { _, showing in
            if !showing && phase == .active { planning = nil; trip = nil; showingVoice = false; companion = nil; pendingRoute = nil }
        }
        .onChange(of: phase) { _, current in
            if current == .active && !visible { planning = nil; trip = nil; showingVoice = false; companion = nil; pendingRoute = nil }
        }
        .alert("iumrah AI", isPresented: Binding(get: { detail != nil }, set: { if !$0 { detail = nil } })) {
            Button(copy.doneLabel, role: .cancel) { detail = nil }
        } message: { Text(detail ?? "") }
        #if DEBUG && canImport(UIKit)
        .onChange(of: visible && presented, initial: true) { _, showing in
            if showing { IumrahAIFrameProbe.shared?.show(chatID) }
            else { IumrahAIFrameProbe.shared?.hide(chatID) }
        }
        .onDisappear { IumrahAIFrameProbe.shared?.hide(chatID) }
        #endif
    }

    private func bookmark(_ id: String?) { store.setReadingID(id, in: chatID) }
    private func scroll(_ command: AIReadingPolicy.Command, _ proxy: ScrollViewProxy) {
        guard store.dialog.id == chatID && visible && !empty else { return }
        switch command {
        case .none: break
        case .tail: proxy.scrollTo(Self.tail, anchor: .bottom)
        case .turn(let id): proxy.scrollTo(id, anchor: .top)
        }
    }

    private var messages: some View {
        let turns = store.dialog.turns
        let latestPlan = turns.last(where: { $0.complete && $0.journey != nil })?.id
        return LazyVStack(alignment: .leading, spacing: 26) {
            ForEach(turns) { turn in
                let shown = paused?.id == turn.id ? (paused ?? turn) : turn
                let last = turns.last?.id == turn.id
                let running = store.running == turn.id
                let busy = running || paused?.id == turn.id
                IumrahAIMessage(turn: shown, copy: copy, last: last, live: busy,
                                searching: running && store.searching, animate: running && visible && presented,
                                mayRequest: last && (turn.city == nil && turn.manualQuery == nil ? canTalk : canStart),
                                mayPlan: canStart, earlierPlan: turn.journey != nil && turn.id != latestPlan,
                                maySelectVariant: store.choosing == nil && !runningHere && paused == nil) { action in
                    perform(action, id: turn.id)
                }
                .equatable()
                .onGeometryChange(for: Bool.self) { geo in
                    guard let viewport = geo.bounds(of: .scrollView) else { return false }
                    let readingLine = viewport.minY + min(52, viewport.height * 0.22)
                    return readingLine >= 0 && readingLine < geo.size.height + 26
                } action: { coversTop in
                    if coversTop && visible { driver.seen(turn.id, save: bookmark) }
                }
                .id(turn.id)
            }
        }
    }

    private func perform(_ action: AIMessageAction, id: String) {
        guard store.dialog.id == chatID, let value = store.dialog.turns.first(where: { $0.id == id }) else { return }
        switch action {
        case let .hotelOrder(order, positions, variant):
            store.setHotelOrder(order, positions: positions, turnID: id, variant: variant, chat: chatID)
        case .trip(let offer):
            guard value.complete, let plan = value.journey, plan.rich != nil, paused == nil else { return }
            typing.wrappedValue = false
            trip = AITripPanel(chat: chatID, turn: id, variant: value.variantIndex, offer: offer)
        case .suggestion(let kind):
            guard canStart, store.dialog.turns.last?.id == id, value.complete,
                  value.suggestion?.kind == kind else { return }
            typing.wrappedValue = false
            switch kind {
            case .review:
                if let latest = store.dialog.turns.last(where: { $0.complete && $0.journey != nil }),
                   latest.journey?.rich != nil {
                    trip = AITripPanel(chat: chatID, turn: latest.id, variant: latest.variantIndex,
                                       offer: latest.choice?.offerID)
                } else { edit(store.dialog.activeJourney) }
            case .edit: edit(store.dialog.activeJourney)
            case .trips: _ = bookings.openAITrip(id: nil, chrome: chrome)
            case .care: _ = bookings.openAICare(id: nil, chrome: chrome)
            }
        case .editJourney:
            guard store.dialog.turns.last(where: { $0.complete && $0.journey != nil })?.id == id else { return }
            edit(value.journey)
        case .reuse:
            let next = store.draft.isEmpty ? value.question : store.draft + "\n" + value.question
            guard next.utf8.count <= AIHistory.maxDraft else { detail = copy.error("invalid"); return }
            store.draft = next
            typing.wrappedValue = true
        case .feedback(let rating): store.setFeedback(rating, for: id)
        case .variant(let index): store.selectVariant(index, for: id)
        case .retry:
            guard canStart, store.dialog.turns.last?.id == id else { return }
            store.retry(locale: locale)
            followRequest()
        case .regenerate:
            guard canStart, canTalk || value.manualQuery != nil, store.dialog.turns.last?.id == id else { return }
            store.regenerate(locale: locale)
            followRequest()
        }
    }

    private var localQuestion: CompanionIntent07? {
        guard store.canSend else { return nil }
        return CompanionIntent07.detect(store.draft(in: chatID))
    }
    private func showCompanion(_ item: CompanionIntent07) {
        guard mayOpenVoice, companionMemory.current, !observing07, !suppressed07 else { return }
        typing.wrappedValue = false
        companion = item
    }
    private func returnedFromCompanion() {
        defer { pendingRoute = nil }
        guard visible, companionMemory.current, !observing07, !suppressed07,
              let (expected, panel, care) = pendingRoute else { return }
        if care { _ = bookings.openAICare(id: nil, chrome: chrome); return }
        guard let expected else { _ = bookings.openAITrip(id: nil, chrome: chrome); return }
        let feed = TripFeed07(bookings: bookings, account: account07, settings: settings07)
        guard feed.scope(observer: observing07) == expected else { return }
        if expected.source == .reservation {
            _ = bookings.openAITrip(id: expected.bookingID, chrome: chrome)
        } else { chrome.openBooking(id: expected.bookingID, panel: panel) }
    }
    private func nudge(compact: Bool) -> some View {
        CompanionNudge07(memory: companionMemory, visible: visible && presented && companion == nil &&
                          !showingVoice && trip == nil && planning == nil && !observing07 && !suppressed07,
                         online: online, compact: compact, open: showCompanion)
    }

    private var mayOpenVoice: Bool {
        visible && presented && !showingVoice && store.paired && store.dialog.id == chatID &&
        store.generatingDialogID == nil && store.choosing == nil && paused == nil
    }
    private func startVoice() {
        guard mayOpenVoice else { return }
        typing.wrappedValue = false
        voiceQuestion = nil
        voiceTrip = nil
        voiceEdit = false
        voiceDraft = nil
        lastTurnBeforeVoice = store.dialog.turns.last?.id
        showingVoice = true
    }
    private func returnedFromVoice() {
        defer { voiceTrip = nil; voiceEdit = false; voiceDraft = nil; voiceQuestion = nil; lastTurnBeforeVoice = nil }
        guard visible, store.paired, store.dialog.id == chatID else { return }
        // Opening a voice check, denying permission, or returning a draft must
        // not discard an earlier reading position. Follow only a new turn.
        if let latest = store.dialog.turns.last, latest.id != lastTurnBeforeVoice { jump &+= 1 }
        if let voiceQuestion, companionMemory.current, !observing07, !suppressed07 {
            companion = voiceQuestion
        } else if let panel = voiceTrip, let latest = store.dialog.turns.last,
           latest.id == panel.turn, latest.variantIndex == panel.variant, latest.complete, latest.journey?.rich != nil {
            trip = panel
        } else if voiceEdit, online {
            let journey = store.dialog.activeJourney
            planningContext = journey?.context
            planning = companionMemory.choice.editor(journey?.fields)
        } else if let voiceDraft, !voiceDraft.isEmpty {
            let old = store.draft(in: chatID)
            let joined = old.isEmpty ? voiceDraft : old + "\n" + voiceDraft
            guard joined.utf8.count <= AIHistory.maxDraft else { detail = voiceDraft; return }
            store.setDraft(joined, in: chatID)
            typing.wrappedValue = true
        }
    }

    private func followRequest(keepKeyboard: Bool = false) {
        guard runningHere else { return }
        if !keepKeyboard { typing.wrappedValue = false }
        jump &+= 1
    }
    private func edit(_ journey: AIJourneyResult?) {
        guard store.dialog.id == chatID, canStart else { return }
        typing.wrappedValue = false
        planningContext = journey?.context
        planning = companionMemory.choice.editor(journey?.fields)
    }
    private func search(_ city: String) {
        guard store.dialog.id == chatID, canStart, city == "Makkah" || city == "Madinah" else { return }
        store.send(locale: locale, city: city, label: city == "Makkah" ? copy.makkah : copy.madinah)
        followRequest()
    }

    private var welcome: AIStartPolicy09 {
        let available = mayOpenVoice && companionMemory.current && !observing07 && !suppressed07 &&
                        companion == nil && trip == nil && planning == nil && empty
        let draft = !store.draft(in: chatID).isEmpty
        let prior = available && !draft && !typing.wrappedValue
            ? store.dialogs.first(where: { $0.id != chatID && !$0.turns.isEmpty })?.id : nil
        return AIStartPolicy09(current: available, online: online, model: store.modelReady,
                               typing: typing.wrappedValue, hasDraft: draft, priorID: prior)
    }
    private func resumeWelcome(_ action: AIStartPolicy09.Shortcut) {
        guard welcome.shortcut == action else { return }
        switch action {
        case .prior(let previous):
            store.selectDialog(previous)
        case .draft:
            typing.wrappedValue = true
        case .prompt:
            // This is editable input. Only a separate, explicit Send gesture can transmit it.
            store.setDraft(copy.startPrompt09, in: chatID)
            typing.wrappedValue = true
        }
    }
    // Keep the heading stable as the user edits. An edit removes only the
    // one-tap undo, which otherwise could silently discard new input.
    private var importedDraft: some View {
        VStack(spacing: 12) {
            Text(copy.smartDraftTitle).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text(copy.smartDraftReview).font(.body).foregroundStyle(.secondary)
            Button(copy.startDraft09) {
                guard store.hasImportedDraft(in: chatID) else { return }
                typing.wrappedValue = true
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .accessibilityIdentifier("iumrah.ai.smart.edit")
            if store.canUndoDraftImport(in: chatID) {
                Button(copy.smartDraftUndo) {
                    guard store.canUndoDraftImport(in: chatID) else { return }
                    typing.wrappedValue = false
                    store.undoDraftImport(in: chatID)
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier("iumrah.ai.smart.undo")
            }
            Text(copy.privacy).font(.footnote).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.center)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
        .padding(.top, constrained ? 0 : 16)
    }

    private var greeting: some View {
        AIWelcome09(copy: copy, state: welcome, online: online,
                    compact: constrained || typing.wrappedValue, nudge: nudge(compact: false),
                    plan: { edit(store.dialog.activeJourney) }, search: search, act: resumeWelcome,
                    guide: { showCompanion(.knowledge) })
    }
    private var placeholder: String {
        if !online { return copy.startOffline09 }
        if store.modelReady == false { return copy.startLocal09 }
        return copy.ask
    }

    private var inputBar: some View {
        VStack(spacing: 0) {
            status.font(.footnote).foregroundStyle(.secondary)
                .padding(.horizontal, 18).frame(maxWidth: 640)
            IumrahAIComposer(text: Binding(get: { store.draft(in: chatID) },
                                           set: { store.setDraft($0, in: chatID) }),
                             focused: typing, copy: copy, placeholder: placeholder, running: runningHere,
                             canSend: store.canSend && (canTalk || (mayOpenVoice && localQuestion != nil)), canSearch: canStart,
                             send: {
                                 guard store.dialog.id == chatID else { return }
                                 if let intent = localQuestion {
                                     guard mayOpenVoice, companionMemory.current else { return }
                                     showCompanion(intent)
                                     if companion != nil && intent != .privateInput { store.setDraft("", in: chatID) }
                                     return
                                 }
                                 guard canTalk else { return }
                                 store.send(locale: locale)
                                 // Keep the active UITextView and input language stable.
                                 // Interactive scroll dismissal remains under user control.
                                 followRequest(keepKeyboard: true)
                             }, stop: {
                                 guard store.dialog.id == chatID else { return }
                                 paused = nil
                                 store.stop()
                             }, search: search, plan: { edit(store.dialog.activeJourney) },
                             canOpenVoice: mayOpenVoice, openVoice: startVoice)
        }.frame(maxWidth: .infinity).background(Color.iumrahPageBackground)
    }

    @ViewBuilder private func infoText(_ text: String, icon: String) -> some View {
        if constrained {
            Button { detail = text } label: {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                    Text(text).lineLimit(1)
                    Image(systemName: "chevron.forward")
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.accessibilityLabel(text)
        } else {
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
    @ViewBuilder private func statusAction(_ text: String, icon: String) -> some View {
        if constrained {
            Image(systemName: icon).font(.body).frame(minWidth: 44, minHeight: 44).accessibilityLabel(text)
        } else {
            Label(text, systemImage: icon).frame(minHeight: 44)
        }
    }
    @ViewBuilder private var status: some View {
        if paused != nil {
            Button {
                paused = nil
                if !runningHere && voiceOver, let last = store.dialog.turns.last {
                    UIAccessibility.post(notification: .announcement, argument: last.error.map(copy.error) ?? copy.finished)
                }
            } label: {
                VStack(spacing: 4) {
                    if runningHere && !constrained { Text(copy.pauseInfo) }
                    statusAction(copy.resumeDisplay, icon: "play.fill")
                }.frame(minHeight: 44)
            }
            .accessibilityHint(runningHere ? copy.pauseInfo : copy.finished)
            .accessibilityIdentifier("iumrah.ai.resume")
        } else if runningHere, let response = store.dialog.turns.last, !response.text.isEmpty {
            Button { paused = response } label: {
                statusAction(copy.pauseDisplay, icon: "pause")
            }.accessibilityIdentifier("iumrah.ai.pause")
        } else if let info = store.draftIssue ?? store.notice {
            infoText(info == "private_input" ? CompanionCopy07(language: copy.language).sensitive : copy.error(info), icon: "exclamationmark.circle")
                .accessibilityIdentifier("iumrah.ai.notice")
        } else if let other = store.generatingDialogID, other != chatID {
            Button {
                typing.wrappedValue = false
                store.selectDialog(other)
            } label: { statusAction(copy.otherRunning, icon: "bubble.left.and.bubble.right") }
        } else if !online {
            infoText(copy.offline, icon: "wifi.slash")
        } else if !runningHere && store.modelReady == false {
            HStack(spacing: 12) {
                infoText(copy.error("provider_off"), icon: "info.circle")
                Button(action: refresh) {
                    if checking { ProgressView().frame(width: 44, height: 44) }
                    else { Image(systemName: "arrow.clockwise").font(.body).frame(width: 44, height: 44) }
                }.accessibilityLabel(copy.refresh).disabled(checking)
            }.accessibilityIdentifier("iumrah.ai.provider.off")
        }
    }
}
#endif
