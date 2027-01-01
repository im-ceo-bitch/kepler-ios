import SwiftUI

/// Previewing is read-only. A retry always starts with a fresh preview, never
/// replays an acceptance or a decline on behalf of the person holding the phone.
struct FamilyRecipientPreview: View {
    let invitation: FamilyInvitation
    @Binding var processing: Bool
    let onContinue: () -> Void
    let onDismiss: () -> Void
    let onAccount: (() -> Void)?

    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var family: FamilyAccessStore
    @Environment(\.scenePhase) private var scene
    @State private var item: FamilyAccessItem?
    @State private var failure: FamilyAccessError?
    @State private var adult = false
    @State private var signingIn = false
    @State private var confirmingDecline = false
    @State private var request = Request(action: .preview)

    private enum Action { case preview, accept, decline }
    private struct Request {
        let id = UUID()
        let action: Action
    }

    private var copy: FamilyObserverCopy { .init(language: settings.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            if let failure {
                FamilyRecipientProblem(failure: failure) { start(.preview) }
            } else if let item {
                details(item)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                    .accessibilityLabel(copy.invitation)
            }
        }
        .disabled(processing)
        .privacySensitive()
        .opacity(scene == .background ? 0 : 1)
        .task(id: request.id) { await perform(request) }
        .onChange(of: account.bearerToken) { _, _ in
            signingIn = false
            confirmingDecline = false
            start(.preview)
        }
        .onChange(of: scene) { previous, next in
            if previous == .background && next != .background && !processing && !signingIn {
                start(.preview)
            }
        }
        .sheet(isPresented: $signingIn) {
            FamilyEntrySignInView()
                .environment(\.iumrahObserverNavigation, true)
        }
        .confirmationDialog(copy.declineQuestion, isPresented: $confirmingDecline, titleVisibility: .visible) {
            Button(copy.decline, role: .destructive) { start(.decline) }
            Button(L10n.text("cancel", settings.language), role: .cancel) {}
        }
    }

    @ViewBuilder
    private func details(_ item: FamilyAccessItem) -> some View {
        if item.state == "issued", let deadline = item.deadline {
            // Expire an open invitation at its deadline without a ticking timer.
            TimelineView(.explicit([deadline])) { _ in
                if deadline > Date() || processing {
                    offer(item, deadline: deadline)
                } else {
                    FamilyRecipientProblem(failure: .init(code: "INVITE_EXPIRED")) { start(.preview) }
                }
            }
        } else if item.state == "pending" || item.state == "active" {
            if let problem = family.lastError {
                FamilyRecipientProblem(failure: problem) { start(.preview) }
            } else if family.received.contains(where: { $0.id == item.id && ($0.state == "pending" || $0.state == "active") }) {
                Button(copy.viewTrips, action: onContinue)
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .accessibilityIdentifier("family.invitation.viewTrips")
            } else {
                FamilyRecipientProblem(failure: .init(code: "INVITE_UNAVAILABLE")) { start(.preview) }
            }
        } else {
            FamilyRecipientProblem(failure: .init(code: item.state == "expired" ? "INVITE_EXPIRED" : "INVITE_UNAVAILABLE")) {
                start(.preview)
            }
        }
    }

    private func offer(_ item: FamilyAccessItem, deadline: Date) -> some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                if !item.sender.isEmpty {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.xxs) {
                        Text(copy.sender).font(IumrahType.secondary).foregroundStyle(Color.iumrahMuted)
                        Text(verbatim: item.sender)
                            .font(IumrahType.sectionTitle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
                if !item.addressed { Label(copy.afterCheck, systemImage: "person.badge.shield.checkmark") }
                FamilyRecipientDeadline(date: deadline)
            }
            .fixedSize(horizontal: false, vertical: true)
            .iumrahCard()
            .accessibilityIdentifier("family.invitation.preview")

            FamilySharingReview(access: item.access, recipient: true, paused: item.paused)
            if item.paused {
                Button(copy.refresh) { start(.preview) }.buttonStyle(IumrahSecondaryButtonStyle())
            } else if item.addressed && (item.match != "verified" || !account.isAuthenticated) {
                accountChoice
            } else {
                Toggle(isOn: $adult) {
                    Text(copy.adult).fixedSize(horizontal: false, vertical: true)
                }
                .tint(.iumrahJourneyGreen)
                .padding(.horizontal, IumrahFoundation.Space.xs)
                .frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
                .accessibilityIdentifier("family.invitation.adult")
                Button { start(.accept) } label: {
                    HStack {
                        if processing && request.action == .accept { ProgressView().tint(Color.iumrahPageBackground) }
                        Text(copy.accept)
                    }
                }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .disabled(!adult)
                .accessibilityIdentifier("family.invitation.accept")
                Button { confirmingDecline = true } label: {
                    HStack {
                        if processing && request.action == .decline { ProgressView() }
                        Text(copy.decline)
                    }
                }
                .buttonStyle(IumrahSecondaryButtonStyle())
                .accessibilityIdentifier("family.invitation.decline")
            }
        }
    }

    @ViewBuilder
    private var accountChoice: some View {
        if account.isAuthenticated {
            Text(copy.otherAccount).fixedSize(horizontal: false, vertical: true)
            if let onAccount {
                Button(AppTab.account.title(for: settings.language), action: onAccount)
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .accessibilityIdentifier("family.invitation.account")
            }
        } else {
            Text(copy.addressed).fixedSize(horizontal: false, vertical: true)
            Button(FamilyModeCopy.signIn(settings.language)) { signingIn = true }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .accessibilityIdentifier("family.invitation.signIn")
        }
    }

    private func start(_ action: Action) {
        if action == .preview {
            item = nil
            adult = false
        } else {
            guard !processing, let item, item.state == "issued",
                  !item.addressed || (item.match == "verified" && account.isAuthenticated),
                  action != .accept || adult else { return }
            guard let deadline = item.deadline, deadline > Date() else {
                failure = .init(code: "INVITE_EXPIRED")
                return
            }
        }
        processing = action != .preview
        failure = nil
        request = Request(action: action)
    }

    @MainActor
    private func perform(_ operation: Request) async {
        let token = account.bearerToken
        func current() -> Bool {
            !Task.isCancelled && operation.id == request.id && token == account.bearerToken
        }
        guard current(), operation.action == .preview || processing else { return }
        defer { if current() { processing = false } }
        do {
            switch operation.action {
            case .preview:
                await family.setAccount(token: token, owner: account.iumrahID)
                guard current() else { return }
                let result = try await family.preview(invitation)
                guard current() else { return }
                item = result
            case .accept:
                guard adult else { return }
                let result = try await family.accept(invitation)
                guard current() else { return }
                guard result.state == "pending" || result.state == "active" else {
                    throw FamilyAccessError(code: "INVITE_UNAVAILABLE")
                }
                IumrahHaptics.success()
                onContinue()
            case .decline:
                try await family.decline(invitation)
                guard current() else { return }
                onDismiss()
            }
        } catch {
            guard current() else { return }
            item = nil
            failure = .sanitized(error)
            IumrahHaptics.error()
        }
    }
}

struct FamilyRecipientDeadline: View {
    let date: Date
    @EnvironmentObject private var settings: AppSettingsStore

    var body: some View {
        let copy = FamilyObserverCopy(language: settings.language)
        let value = date.formatted(.dateTime.day().month(.abbreviated).hour().minute()
            .locale(Locale(identifier: settings.language.localeIdentifier)))
        Label(copy.expires + " " + value, systemImage: "clock")
            .font(IumrahType.secondary)
            .foregroundStyle(Color.iumrahMuted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct FamilyRecipientProblem: View {
    let failure: FamilyAccessError
    let retry: () -> Void
    @EnvironmentObject private var settings: AppSettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            Label(failure.message(settings.language),
                  systemImage: failure.code == "OFFLINE" ? "wifi.slash" : "exclamationmark.circle")
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("family.invitation.error")
            if !["INVITE_EXPIRED", "INVITE_USED", "INVITE_UNAVAILABLE", "TRIP_UNAVAILABLE"].contains(failure.code) {
                Button(L10n.text("retry", settings.language), action: retry)
                    .buttonStyle(IumrahSecondaryButtonStyle())
                    .accessibilityIdentifier("family.invitation.retry")
            }
        }
        .iumrahCard()
    }
}
