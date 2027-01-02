#if IUMRAH_AI_PILOT
import SwiftUI

struct AIMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phaseState
    var moving = false
    var body: some View {
        let animate = moving && !reduce && phaseState == .active
        TimelineView(.animation(paused: !animate)) { time in
            let phase = animate ? time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 8) * .pi / 4 : 0
            Canvas { context, size in
                let scale = min(size.width, size.height)
                for orbit in 0..<5 {
                    let count = 10 + orbit * 6
                    for i in 0..<count {
                        let a = Double(i) * 2 * Double.pi / Double(count) + phase + Double(orbit) * 0.29
                        let radius = 0.105 + 0.082 * Double(orbit) + 0.034 * sin(3*a - phase + Double(orbit)*0.55)
                        let x = size.width/2 + scale * CGFloat(cos(a)*radius)
                        let y = size.height/2 + scale * CGFloat(sin(a)*radius)
                        let d = scale * CGFloat(0.053 + 0.012 * cos(a + Double(orbit)*0.45))
                        let dot = CGRect(x: x-d/2, y: y-d/2, width:d, height:d)
                        context.fill(Path(ellipseIn:dot), with:.color(.primary))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

@MainActor
struct IumrahAIPage: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.colorScheme) private var scheme
    @StateObject private var store: IumrahAIStore
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    @FocusState private var enteringCode: Bool
    @Environment(\.dynamicTypeSize) private var size
    @State private var oversized = false
    @State private var code = ""
    @State private var retain = false
    @State private var requestedSave: Bool?
    @State private var history = false
    @State private var checking = false
    @State private var typing = false
    private var copy: IumrahAICopy { .init(language: settings.language) }
    private var blocked: Bool { observer || suppressed }
    private var visible: Bool { !blocked && active && phase == .active }
    private var online: Bool { network.status != .offline }
    private var candidate: AIPairCode09 { AIPairCode09(code) }
    private var canPair: Bool {
        visible && online && !store.paired && !store.connecting && !store.restoring && candidate.value != nil
    }
    private let scope: String
    private let openTeam: () -> Void
    private let openStaffChat: (() -> Void)?
    @State private var companionRequest = 0

    init(storage: IumrahAIStorage, openTeam: @escaping () -> Void, openStaffChat: (() -> Void)? = nil) {
        self.scope = storage.scope
        self.openStaffChat = openStaffChat
        self.openTeam = openTeam
        _store = StateObject(wrappedValue: IumrahAIStore.session(storage: storage))
    }

    var body: some View {
        Group {
            if blocked { Color.iumrahPageBackground }
            else if store.restoring { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            else if store.paired {
                IumrahAITranscript(store: store, copy: copy, typing: $typing, visible: visible && !history,
                                   online: online, checking: checking, refresh: checkConnection,
                                   companionRequest: companionRequest, directCompanion: openStaffChat == nil)
                    .id(store.dialog.id)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        if let pending = pendingDraft, store.notice == "history_full" {
                            draftBar(id: pending.id, needsHistory: true)
                                .padding(.horizontal, 16)
                        }
                    }
            } else { connect }
        }
        .background(Color.iumrahPageBackground)
        .privacySensitive()
        .opacity(phase == .active ? 1 : 0)
        .navigationTitle("iumrah AI")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarColorScheme(scheme, for: .navigationBar)
        .toolbar {
            if !blocked {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        discardTransientState()
                        store.persist()
                        openTeam()
                    } label: {
                        Text(copy.team).font(.body.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityIdentifier("iumrah.ai.team")
                }
            }
            if let openStaffChat, !blocked {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        discardTransientState()
                        store.persist()
                        openStaffChat()
                    } label: {
                        Image(systemName: "bubble.left.and.bubble.right").frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(copy.staffChat)
                    .accessibilityIdentifier("iumrah.ai.staff")
                }
            }
            if store.paired && !blocked {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if openStaffChat != nil {
                            Button(CompanionCopy07(language: copy.language).myTrip, systemImage: "calendar.badge.clock") {
                                companionRequest &+= 1
                            }
                            .disabled(store.generatingDialogID != nil || store.choosing != nil)
                            .accessibilityIdentifier("iumrah.ai.companion")
                        }
                        Button(copy.history, systemImage: "clock.arrow.circlepath") {
                            typing = false
                            history = true
                        }
                        .accessibilityIdentifier("iumrah.ai.history")
                        Button(copy.newChat, systemImage: "square.and.pencil") {
                            typing = false
                            store.newDialog()
                        }
                        .accessibilityIdentifier("iumrah.ai.new")
                        .disabled(store.dialog.turns.isEmpty && store.draft.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis")
                            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel(copy.moreActions)
                    .accessibilityIdentifier("iumrah.ai.options")
                }
            }
        }
        .sheet(isPresented: $history) {
            if !blocked && store.paired {
                IumrahAIArchive(store: store, copy: copy)
                    .presentationDragIndicator(.visible)
            }
        }
        .task(id: visible) {
            if visible { store.restore() }
        }
        .task(id: visible && store.paired && online) {
            guard visible && store.paired && online else { return }
            await store.refreshAccess(automatic: true)
        }
        .onChange(of: blocked) { _, hide in
            if hide { discardTransientState(); store.suspend() }
        }
        .onChange(of: active) { _, isActive in
            if !isActive { discardTransientState(); store.persist() }
        }
        .onChange(of: phase) { _, value in
            if value == .inactive { store.persist() }
            if value == .background { discardTransientState() }
        }
        .onChange(of: readyDraftID, initial: true) { _, id in
            guard let id else { return }
            acceptReviewedDraft(id)
        }
        .onChange(of: store.notice) { _, notice in
            if notice == "unpaired" { cancelPendingDraft() }
        }
        .onChange(of: store.paired) { _, paired in
            if !paired { cancelPendingDraft() }
            if paired, let choice = requestedSave {
                store.setHistoryEnabled(choice)
                if visible { IumrahHaptics.success() }
            }
            if !paired { retain = false; history = false; typing = false }
            resetCode()
            requestedSave = nil
        }
        // A sheet can cover the presenter in compact height. Keep the archive
        // open until its owner explicitly leaves the tab or backgrounds the app.
        .onDisappear { discardTransientState(keepArchive: true); store.persist() }
    }

    private var pendingDraft: IumrahAIConfiguratorDraft? {
        guard visible, !history, let draft = chrome.pendingAIConfiguratorDraft,
              draft.isCurrent(scope: scope) else { return nil }
        return draft
    }

    private var readyDraftID: UUID? {
        guard store.paired, !store.restoring, !store.connecting else { return nil }
        return pendingDraft?.id
    }

    private func cancelPendingDraft() {
        guard chrome.pendingAIConfiguratorDraft?.scope == scope else { return }
        chrome.pendingAIConfiguratorDraft = nil
    }

    private func acceptReviewedDraft(_ id: UUID) {
        guard let draft = pendingDraft, draft.id == id, readyDraftID == id else { return }
        // No network check or model call is needed to prepare the editor.
        switch store.importReviewedDraft(draft.text, scope: draft.scope) {
        case .full:
            // Leave it pending while the user frees space in the archive.
            return
        case .inserted, .refused:
            if chrome.pendingAIConfiguratorDraft?.id == id { cancelPendingDraft() }
        }
    }

    private func draftBar(id: UUID, needsHistory: Bool) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(copy.smartDraftTitle).font(.subheadline.weight(.medium))
                if needsHistory {
                    Button(copy.history) { typing = false; history = true }
                        .frame(minHeight: 44)
                } else {
                    Text(copy.smartDraftPair).font(.footnote).foregroundStyle(.secondary)
                }
            }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                guard chrome.pendingAIConfiguratorDraft?.id == id else { return }
                cancelPendingDraft()
            } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(copy.smartDraftUndo)
            .accessibilityIdentifier("iumrah.ai.smart.cancel")
        }.frame(maxWidth: 640)
    }

    private func discardTransientState(keepArchive: Bool = false) {
        typing = false
        resetCode()
        if !keepArchive { history = false }
        requestedSave = nil
        store.cancelPairing()
    }

    private func checkConnection() {
        guard !checking, visible, online, store.paired else { return }
        checking = true
        Task { @MainActor in
            await store.refreshAccess()
            checking = false
        }
    }

    private func resetCode() {
        enteringCode = false
        code = ""
        oversized = false
    }

    private func updateCode(_ value: String) {
        guard !store.connecting, !store.paired else { return }
        oversized = value.utf8.count > 96
        code = oversized ? "" : value
        store.editPairingCode09()
    }

    private func pair() {
        guard canPair, let value = candidate.value else { return }
        enteringCode = false
        requestedSave = retain
        store.pair(value)
    }

    private var codeField: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                SecureField(copy.code, text: Binding(get: { code }, set: updateCode))
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .textContentType(.oneTimeCode)
                    .keyboardType(.asciiCapable).font(.title3.monospaced())
                    .focused($enteringCode)
                    .submitLabel(.go).onSubmit { pair() }
                    .frame(minHeight: 48)
                    .accessibilityIdentifier("iumrah.ai.code")
                if !code.isEmpty {
                    Button {
                        updateCode("")
                        enteringCode = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary).frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(copy.pairClear09)
                    .accessibilityIdentifier("iumrah.ai.code.clear")
                }
            }
            .disabled(store.connecting)
            .padding(.leading, 20).padding(.trailing, 10).padding(.vertical, 6)
            .background(Color.iumrahRaisedBackground, in: Capsule())
            .overlay(Capsule().stroke(Color.primary.opacity(enteringCode ? 0.48 : 0.1), lineWidth: 1))
            if !online {
                Text(copy.noNetwork)
            } else if oversized || candidate.malformed {
                Text(copy.pairFormat09)
                    .accessibilityIdentifier("iumrah.ai.code.format")
            } else if let issue = store.notice {
                Text(copy.error(issue))
            } else if enteringCode || !code.isEmpty {
                Text(verbatim: "\(candidate.count) / 12").monospacedDigit()
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("iumrah.ai.code.count")
            }
        }
        .font(.callout).multilineTextAlignment(.center)
    }

    private var connect: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 12) {
                    AIStartMark09(compact: enteringCode || size.isAccessibilitySize)
                    Text(copy.pairing).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text(copy.pairHelp09).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("iumrah.ai.pair.help")
                }.multilineTextAlignment(.center).padding(.top, enteringCode ? 0 : 16)
                if let pending = pendingDraft { draftBar(id: pending.id, needsHistory: false) }
                codeField
                AIHistoryToggle(copy: copy, saved: $retain).disabled(store.connecting)
                Button(action: pair) {
                    if store.connecting {
                        HStack {
                            ProgressView().tint(Color.iumrahPrimaryButtonText).accessibilityHidden(true)
                            Text(copy.pairCheck09)
                        }
                    } else { Text(copy.pair) }
                }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .disabled(!canPair)
                .accessibilityIdentifier("iumrah.ai.pair")
                NavigationLink {
                    Knowledge07View(language: settings.language)
                } label: {
                    Label(copy.pairGuide09, systemImage: "book")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                }
                .disabled(store.connecting)
                .accessibilityIdentifier("iumrah.ai.companion.guide")
                Text(copy.startSafe09).font(.footnote).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 450).padding(24).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}
#endif
