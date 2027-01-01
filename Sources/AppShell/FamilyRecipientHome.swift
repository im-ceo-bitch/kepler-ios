import SwiftUI

/// Only the server's recipient projection can supply a trip card. Never resolve
/// a shared trip through the device's own bookings, even after an account switch.
struct FamilyRecipientHome: View {
    let openInvitation: () -> Void
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.scenePhase) private var scene
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    @EnvironmentObject private var home: FamilyHomeRoutes
    @Environment(\.familyHomeSnapshot) private var snapshot
    private var verified: Bool { family.verifiedAt != nil }
    @State private var manualRefresh = false
    @State private var notice: FamilyAccessError?
    @State private var removal: Removal?
    @State private var leaving: String?
    @State private var leaveError: FamilyAccessError?
    @State private var voluntarilyRemoved: String?

    private struct Removal: Identifiable {
        let id: String
        let pending: Bool
    }

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var visible: Bool { active && scene == .active }
    private var online: Bool { network.status != .offline }
    // The account can change one render before Root starts its async restore.
    private var matchesAccount: Bool {
        family.matchesAccount(token: account.bearerToken, owner: account.iumrahID)
    }
    private var canRefresh: Bool { visible && online && matchesAccount }
    private var problem: FamilyAccessError? {
        if !online { return .offline }
        return family.lastError
    }

    var body: some View {
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
            if scene != .active {
                Color.clear.frame(height: 1)
            } else if let problem {
                FamilyRecipientProblem(failure: problem) {
                    network.refresh()
                    Task { await refresh() }
                }
                .disabled(family.isLoading)
                connect
            } else if !matchesAccount || !verified {
                ProgressView().frame(maxWidth: .infinity, minHeight: 100)
                    .accessibilityLabel(copy.refresh)
            } else {
                if let failure = leaveError ?? notice {
                    Label(failure.message(settings.language), systemImage: "exclamationmark.circle")
                        .font(IumrahType.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if snapshot.people.isEmpty && snapshot.pending.isEmpty && snapshot.completed.isEmpty {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.lg) {
                        Image(systemName: "person.2")
                            .font(.largeTitle)
                            .accessibilityHidden(true)
                        IumrahFoundationSectionTitle(title: copy.emptyTrips, subtitle: copy.tripInstructions)
                        connect
                    }
                    .iumrahCard()
                } else {
                    if !snapshot.people.isEmpty || !snapshot.completed.isEmpty {
                        FamilyHomeDashboard(snapshot: snapshot)
                    }
                    ForEach(snapshot.pending) { item in card(item) }
                    connect
                }
            }
        }
        .onChange(of: canRefresh) { _, ready in
            if !ready { removal = nil }
        }
        .onChange(of: family.received) { previous, current in
            if let removal, !current.contains(where: { $0.id == removal.id && ($0.state == "pending") == removal.pending }) {
                self.removal = nil
            }
            guard family.lastError == nil, canRefresh, verified else { return }
            let ids = Set(current.map(\.id))
            if let lost = previous.first(where: { $0.id != voluntarilyRemoved && !ids.contains($0.id) }) {
                let expired = lost.deadline.map { $0 <= Date() } ?? false
                let missing = lost.state == "pending" ? "INVITE_UNAVAILABLE" : "TRIP_UNAVAILABLE"
                if expired && lost.state == "active" {
                    // The server may now offer a consented, limited recap.
                    Task { await family.refresh() }
                }
                notice = FamilyAccessError(code: expired ? "INVITE_EXPIRED" : missing)
            } else if current.count > previous.count {
                notice = nil
                leaveError = nil
            }
            if let voluntarilyRemoved, !ids.contains(voluntarilyRemoved) { self.voluntarilyRemoved = nil }
        }
        .confirmationDialog(removal?.pending == true ? copy.cancelRequest : copy.leave,
                            isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
                            titleVisibility: .visible, presenting: removal) { choice in
            Button(choice.pending ? copy.cancelRequest : copy.leave, role: .destructive) {
                Task { await leave(choice) }
            }
            Button(L10n.text("cancel", settings.language), role: .cancel) {}
        } message: { _ in
            Text(copy.reconnect)
        }
    }

    private var connect: some View {
        Button(copy.open, action: openInvitation)
            .buttonStyle(IumrahActionButtonStyle(appearance: !matchesAccount || family.received.isEmpty ? .primary : .secondary))
            .accessibilityIdentifier("family.home.invite")
    }

    @ViewBuilder
    private func card(_ item: FamilyAccessItem) -> some View {
        if item.state == "pending", let deadline = item.deadline {
            TimelineView(.explicit([deadline])) { _ in
                if deadline > Date(), let digits = item.verificationCode, FamilyAccessItem.validVerificationCode(digits) {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                        header(item, title: copy.waiting, icon: "clock")
                        Text(copy.compare).fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: String(digits.prefix(3)) + " " + String(digits.suffix(3)))
                            .font(IumrahType.display.monospacedDigit())
                            .lineLimit(1).minimumScaleFactor(0.45)
                            .environment(\.layoutDirection, .leftToRight)
                            .frame(maxWidth: .infinity, minHeight: 70)
                            .background(Color.iumrahRaisedBackground, in: RoundedRectangle(
                                cornerRadius: IumrahFoundation.Radius.smallCard, style: .continuous))
                            .accessibilityLabel(copy.matchCode)
                            .accessibilityValue(digits.map(String.init).joined(separator: " "))
                            .accessibilityIdentifier("family.home.match")
                        FamilyRecipientDeadline(date: deadline)
                        Button { Task { await requestRefresh() } } label: {
                            HStack {
                                if manualRefresh { ProgressView() }
                                Text(copy.refresh)
                            }
                        }
                        .buttonStyle(IumrahSecondaryButtonStyle())
                        .disabled(manualRefresh || leaving != nil)
                        .accessibilityIdentifier("family.home.refresh")
                    }
                    .iumrahCard()
                    .privacySensitive()
                    .accessibilityIdentifier("family.home.pending")
                } else {
                    FamilyRecipientProblem(failure: .init(code: "INVITE_EXPIRED")) { Task { await refresh() } }
                }
            }
        } else {
            FamilyRecipientProblem(failure: .init(code: "TRIP_UNAVAILABLE")) { Task { await refresh() } }
        }
    }

    private func header(_ item: FamilyAccessItem, title: String, icon: String) -> some View {
        HStack(alignment: .center, spacing: IumrahFoundation.Space.sm) {
            Image(systemName: icon).font(.title2).accessibilityHidden(true)
            Text(verbatim: title)
                .font(IumrahType.sectionTitle)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if leaving == item.id || (manualRefresh && item.state == "active") {
                ProgressView().frame(width: 44, height: 44)
            } else {
                Menu {
                    Button { Task { await requestRefresh() } } label: {
                        Label(copy.refresh, systemImage: "arrow.clockwise")
                    }
                    Button(role: .destructive) {
                        removal = Removal(id: item.id, pending: item.state == "pending")
                    } label: {
                        Label(item.state == "pending" ? copy.cancelRequest : copy.leave, systemImage: "minus.circle")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .background(Color.iumrahRaisedBackground, in: Circle())
                }
                .disabled(leaving != nil)
                .accessibilityLabel(copy.menu)
                .accessibilityIdentifier("family.home.menu")
            }
        }
    }

    @MainActor private func requestRefresh() async {
        guard !manualRefresh else { return }
        manualRefresh = true
        leaveError = nil
        notice = nil
        defer { manualRefresh = false }
        await refresh()
    }

    @MainActor private func refresh() async {
        guard visible else { return }
        await family.refresh()
    }

    @MainActor private func leave(_ choice: Removal) async {
        guard leaving == nil, canRefresh,
              family.received.contains(where: { $0.id == choice.id && ($0.state == "pending") == choice.pending })
        else { return }
        leaving = choice.id
        voluntarilyRemoved = choice.id
        leaveError = nil
        notice = nil
        defer { leaving = nil }
        do {
            try await family.leave(id: choice.id)
            IumrahHaptics.success()
        } catch {
            voluntarilyRemoved = nil
            leaveError = .sanitized(error)
            IumrahHaptics.error()
            await refresh()
        }
    }
}

extension FamilyRecipientHome {
    /// Clear once at the workspace boundary, even when both tabs are mounted.
    @MainActor static func discardPrivateData(in family: FamilyAccessStore) {
        family.clearPrivateProjection()
    }
}
