#if IUMRAH_AI_PILOT
import SwiftUI

/// Uses Care's existing keyboard host and in-memory draft binding. There is
/// deliberately no submission, attachment or external sharing action.
struct IumrahAICareDraftEditor: View {
    @Binding var text: String
    @Binding var focused: Bool
    @FocusState private var editing: Bool
    @EnvironmentObject private var settings: AppSettingsStore

    var body: some View {
        let copy = IumrahAITravelCopy(language: settings.language)
        VStack(alignment: .leading, spacing: 10) {
            Label(copy.pilot, systemImage: "pencil.line")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.iumrahMuted)
                .fixedSize(horizontal: false, vertical: true)
            TextField(copy.prepare, text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(2...5)
                .font(.body)
                .accessibilityIdentifier("iumrah.ai.travel.edit")
                .focused($editing)
                .onChange(of: editing) { _, value in focused = value }
        }
        .foregroundStyle(Color.iumrahInk)
        .iumrahLiveInformationCard(padding: 14, surface: .iumrahRaisedBackground)
        .padding(.horizontal, IumrahDesign.pagePadding)
        .onDisappear { focused = false }
    }
}

struct TransferDraftDestination: View {
    let item: IumrahAITravelReview
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.scenePhase) private var scene
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    private enum Stage { case checking, editing, withdrawn }
    @State private var stage = Stage.checking

    private var context: IumrahAITravelContext {
        .init(bookings: bookings, account: account, settings: settings)
    }
    private var isValid: Bool {
        network.status == .online && !observer && !suppressed && context.current(item)
    }
    private var deadline: Date? {
        guard stage == .editing, let verified = bookings.journeyVerifiedAt[item.scope.bookingID],
              let advice = context.advice(item.scope) else { return nil }
        return min(verified.addingTimeInterval(180), advice.validUntil)
    }

    var body: some View {
        let copy = IumrahAITravelCopy(language: settings.language)
        let valid = isValid
        let inForeground = active && scene == .active && !observer && !suppressed
        Group {
            if stage == .withdrawn || !valid {
                ContentUnavailableView(copy.withdrawn, systemImage: "clock.badge.questionmark")
                    .accessibilityIdentifier("iumrah.ai.travel.withdrawn")
            } else if stage == .checking {
                ProgressView(copy.prepare)
            } else {
                BookingChatView(bookingID: item.scope.bookingID, initialDraft: copy.draft(item.reason))
                    .privacySensitive()
                    .opacity(scene == .active ? 1 : 0)
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .onChange(of: valid, initial: true) { _, value in
            if !value { stage = .withdrawn }
        }
        .task(id: inForeground) {
            guard inForeground, stage != .withdrawn else { return }
            // Revalidate before exposing a draft. Keep an editor open only
            // while the same facts and the original authorization still hold.
            while !Task.isCancelled, stage != .withdrawn {
                let checked = await context.refresh(item.scope, force: true)
                guard !Task.isCancelled, stage != .withdrawn else { return }
                guard checked, isValid else { stage = .withdrawn; return }
                stage = .editing
                do { try await Task.sleep(for: .seconds(120)) } catch { return }
            }
        }
        .task(id: deadline) {
            guard let limit = deadline else { return }
            do { try await Task.sleep(for: .seconds(max(0, limit.timeIntervalSinceNow))) }
            catch { return }
            guard !Task.isCancelled, stage == .editing else { return }
            if !isValid || Date() >= (deadline ?? limit) { stage = .withdrawn }
        }
    }
}
#endif
