#if IUMRAH_AI_PILOT
import SwiftUI

struct AIMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    var moving = false
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0/30.0, paused: reduce || !moving)) { time in
            let phase = moving && !reduce ? time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 8) * .pi / 4 : 0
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

struct IumrahAIEntry: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.colorScheme) private var scheme
    let open: () -> Void

    var body: some View {
        let copy = IumrahAICopy(language: settings.language)
        Button(action: open) {
            HStack(spacing: 16) {
                if !size.isAccessibilitySize {
                    AIMark().environment(\.colorScheme, .dark).frame(width: 48, height: 48)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("iumrah AI").font(.title2.bold())
                    Text(copy.entry).font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.forward").font(.body.weight(.semibold))
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.13), in: Circle()).accessibilityHidden(true)
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 20).padding(.vertical, 22)
            .background(Color(white: scheme == .dark ? 0.115 : 0.04),
                        in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("iumrah.ai.open")
    }
}

@MainActor
struct IumrahAIPage: View {
    @EnvironmentObject private var settings: AppSettingsStore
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
    init(storage: IumrahAIStorage) {
        _store = StateObject(wrappedValue: IumrahAIStore.session(storage: storage))
    }

    var body: some View {
        Group {
            if blocked { Color.iumrahPageBackground }
            else if store.restoring { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            else if store.paired {
                IumrahAITranscript(store: store, copy: copy, typing: $typing, visible: visible && !history,
                                   online: online, checking: checking, refresh: checkConnection)
                    .id(store.dialog.id)
            } else { connect }
        }
        .background(Color.iumrahPageBackground)
        .privacySensitive()
        .opacity(phase == .active ? 1 : 0)
        .navigationTitle("iumrah AI")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbarColorScheme(scheme, for: .navigationBar)
        .toolbar {
            if store.paired && !blocked {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        typing = false
                        history = true
                    } label: { Image(systemName: "clock.arrow.circlepath").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel(copy.history)
                        .accessibilityIdentifier("iumrah.ai.history")
                    Button {
                        typing = false
                        store.newDialog()
                    } label: { Image(systemName: "square.and.pencil").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel(copy.newChat)
                        .accessibilityIdentifier("iumrah.ai.new")
                        .disabled(store.dialog.turns.isEmpty && store.draft.isEmpty)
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
        .onChange(of: store.paired) { _, paired in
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
