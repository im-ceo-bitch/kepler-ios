#if IUMRAH_AI_PILOT
import SwiftUI

/// In-memory only, bound to a single verified journey and the life of the sheet.
struct CompanionDraft07 {
    var scope: TripFeed07Scope?
    var text = ""
    var forDay: String?
}

/// Only the exact short text shown here is handed to the existing pilot
/// editor. No previous transcript, wallet or other passengers are attached.
@MainActor
struct CompanionCare07: View {
    let scope: TripFeed07Scope
    let data: TripFeed07Snapshot
    let day: String
    let copy: IumrahAICopy
    let words: CompanionCopy07
    @Binding var buffer: CompanionDraft07
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scene
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    @State private var includeDate = false
    @State private var editing = false
    @State private var focused = false

    private var mayInclude: Bool {
        data.itineraryFresh && !CompanionPolicy07.events(data, day: day).isEmpty
    }
    private var hasBuffer: Bool {
        buffer.scope == scope && (buffer.forDay == nil || (buffer.forDay == day && mayInclude))
    }
    private var edited: Binding<String> {
        Binding(get: { hasBuffer ? buffer.text : "" }, set: { text in
            guard valid, hasBuffer else { return }
            buffer.text = String(text.prefix(2000))
        })
    }
    private var message: String {
        if hasBuffer { return buffer.text }
        let question = scope.source == .reservation ? words.bookingQuestion : words.question
        return includeDate && mayInclude ? question + "\n" + copy.dateLabel(day) : question
    }
    private var valid: Bool {
        guard active, scene == .active, !observer, !suppressed, network.status != .offline,
              scope.source == .reservation || scope.canChat else { return false }
        let feed = TripFeed07(bookings: bookings, account: account, settings: settings)
        guard let current = feed.snapshot(scope, online: true), current.isFresh, current.phase == data.phase,
              current.numberLabel == data.numberLabel else { return false }
        return !includeDate || (current.itineraryFresh && !CompanionPolicy07.events(current, day: day).isEmpty)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(words.localDraft).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if hasBuffer {
                Button(copy.remove, role: .destructive) { buffer = .init(); includeDate = false }
                    .frame(minHeight: 44)
            } else if mayInclude {
                Toggle(words.includeDate, isOn: $includeDate)
                    .accessibilityIdentifier("iumrah.ai.companion.includeDate")
            }
            Text(verbatim: message).font(.body)
                .frame(maxWidth: .infinity, alignment: .leading).padding(20)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
                .accessibilityIdentifier("iumrah.ai.companion.preview")
            if valid {
                Button(words.openDraft) {
                    guard valid else { return }
                    if !hasBuffer {
                        buffer = .init(scope: scope, text: message, forDay: includeDate && mayInclude ? day : nil)
                    }
                    editing = true
                }.buttonStyle(IumrahPrimaryButtonStyle())
                    .accessibilityIdentifier("iumrah.ai.companion.openDraft")
            } else { Text(words.checkFailed).foregroundStyle(.secondary) }
        }
        .onChange(of: mayInclude) { _, allowed in if !allowed { includeDate = false; editing = false } }
        .onChange(of: day) { _, _ in includeDate = false; editing = false; buffer = .init() }
        .onChange(of: valid) { _, ok in if !ok { editing = false } }
        .navigationDestination(isPresented: $editing) {
            if hasBuffer, valid {
                if scope.source == .journey {
                    BookingChatView(bookingID: scope.bookingID, companionDraft07: edited)
                        .privacySensitive().id(scope)
                } else {
                    IumrahAICareDraftEditor(text: edited, focused: $focused)
                        .privacySensitive().navigationTitle(words.draft)
                }
            } else { ContentUnavailableView(words.checkFailed, systemImage: "clock") }
        }
    }
}
#endif
