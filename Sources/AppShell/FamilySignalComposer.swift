import SwiftUI

/// One deliberate update for this recipient. Opening a menu, navigating back
/// or resuming the app never submits or retries a message.
struct FamilySignalComposer: View {
    let item: FamilyAccessItem

    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scene
    @State private var draft: Message?
    @State private var sending = false
    @State private var saved = false
    @State private var failure: FamilyAccessError?

    private enum Message: String {
        case arrived, ok, help, clear

        func title(_ copy: FamilyObserverCopy) -> String {
            switch self {
            case .arrived: return copy.arrivedMessage
            case .ok: return copy.okMessage
            case .help: return copy.helpMessage
            case .clear: return copy.clearSignal
            }
        }
    }

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var recipient: String {
        item.label ?? FamilySenderCopy(language: settings.language).recipient(item)
    }
    private var available: Bool {
        scene == .active && item.state == "active" && !item.paused &&
        item.access.allows(.signals) && (item.deadline ?? .distantFuture) > .now &&
        family.matchesAccount(token: account.bearerToken, owner: account.iumrahID) &&
        !family.pendingRevocations.contains(item.id) &&
        family.sent.contains { $0.id == item.id && $0.version == item.version && $0.canSendSignal == true }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            Menu {
                choice(.arrived, symbol: "flag")
                choice(.ok, symbol: "checkmark.circle")
                choice(.help, symbol: "hand.raised")
                Divider()
                choice(.clear, symbol: "minus.circle")
            } label: {
                HStack {
                    if sending { ProgressView() }
                    Label(copy.sendMessage, systemImage: "bubble.left")
                }
            }
            .buttonStyle(IumrahSecondaryButtonStyle())
            .disabled(!available || sending)
            .accessibilityIdentifier("family.signal.menu")

            if let failure {
                Label(failure.message(settings.language), systemImage: "exclamationmark.circle")
                    .font(IumrahType.secondary).fixedSize(horizontal: false, vertical: true)
            } else if saved {
                Label(copy.signalSaved, systemImage: "checkmark.circle").font(IumrahType.secondary)
            }
        }
        .alert(draft?.title(copy) ?? copy.sendMessage, isPresented: Binding(
            get: { draft != nil },
            set: { if !$0 { draft = nil } }
        ), presenting: draft) { message in
            Button(message == .clear ? copy.clearSignal : copy.sendMessage,
                   role: message == .clear ? .destructive : nil) {
                submit(message)
            }
            .accessibilityIdentifier("family.signal.confirm")
            Button(L10n.text("cancel", settings.language), role: .cancel) {}
        } message: { message in
            Text(verbatim: message == .clear ? recipient : recipient + "\n\n" + copy.signalHint)
        }
        .onChange(of: available) { _, enabled in
            if !enabled { draft = nil; saved = false; failure = nil }
        }
    }

    private func choice(_ message: Message, symbol: String) -> some View {
        Button(role: message == .clear ? .destructive : nil) {
            guard available, !sending else { return }
            IumrahHaptics.selection()
            draft = message
        } label: {
            Label(message.title(copy), systemImage: symbol)
        }
        .accessibilityIdentifier("family.signal." + message.rawValue)
    }

    private func submit(_ message: Message) {
        guard available, !sending else { return }
        sending = true
        saved = false
        failure = nil
        Task { @MainActor in
            defer { sending = false }
            guard available else { return }
            do {
                try await family.sendSignal(message.rawValue, for: item)
                guard available else { return }
                saved = true
                IumrahHaptics.success()
            } catch {
                guard available else { return }
                failure = .sanitized(error)
                IumrahHaptics.error()
            }
        }
    }
}
