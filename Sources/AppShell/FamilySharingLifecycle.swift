import SwiftUI

/// A sender may leave the invitation sheet or change workspaces. The app still
/// owns one publisher, and the stop action stays within reach in both modes.
struct FamilySharingLifecycle: ViewModifier {
    let mode: FamilyMode?
    let preview: Bool
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @StateObject private var publisher = FamilyLocationPublisher()
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    @State private var panel: Target?
    @State private var confirm = false
    private struct Target: Identifiable { let id: String }

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var matched: Bool {
        account.isAuthenticated && family.matchesAccount(token: account.bearerToken, owner: account.iumrahID)
    }
    private var monitor: Bool {
        matched && !preview && mode == .pilgrim && phase == .active && network.status != .offline &&
        family.sent.contains { item in
            item.state == "active" && !item.paused && (item.access.allows(.refreshLocation) ||
              item.access.allows(.checkIn) || item.locationUntil != nil)
        }
    }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if matched, mode != nil, !preview, phase == .active {
                    status
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, IumrahDesign.pagePadding)
                        .background(.regularMaterial)
                        .privacySensitive()
                }
            }
            .sheet(item: $panel) { target in
                if matched, let owner = account.iumrahID {
                    FamilySenderSheet(owner: owner, invitationID: target.id, secrets: .constant([:]))
                }
            }
            .environmentObject(publisher)
            .onChange(of: phase, initial: true) { _, next in
                reconcile()
                if next == .active { family.resumeLocationStops() }
            }
            .onChange(of: matched) { _, _ in reconcile() }
            .onChange(of: preview) { _, _ in reconcile() }
            .onChange(of: family.sent) { _, _ in reconcile() }
            .onChange(of: family.verifiedAt) { _, _ in reconcile() }
            .onChange(of: family.pendingRevocations) { _, _ in reconcile() }
            .onChange(of: family.pendingLocationStops) { _, _ in reconcile() }
            .onChange(of: family.lastError) { _, _ in reconcile() }
            .onChange(of: network.status) { _, state in
                reconcile()
                if state != .offline { family.resumeLocationStops() }
            }
            .task(id: monitor) {
                guard monitor else { return }
                // Shared with the sender editor. No background polling and
                // no observer GPS. Observer mode owns its own single list loop.
                while !Task.isCancelled {
                    await family.refreshIfStale(after: 14)
                    do { try await Task.sleep(for: .seconds(family.lastError == nil ? 15 : 45)) }
                    catch { return }
                }
            }
    }

    private func statusTitle(for item: FamilyAccessItem) -> String {
        let text = FamilyLocationCopy(language: settings.language)
        guard case let .active(_, _, last, delayed, _) = publisher.states[item.id] else { return text.connecting }
        if delayed || network.status == .offline { return text.delayed }
        return last == nil ? text.locating : text.live
    }

    @ViewBuilder private var status: some View {
        let sending = family.sent.filter { item in
            if case .active = publisher.states[item.id] { return true }
            return false
        }
        let request = family.lastError == nil && network.status != .offline
            ? family.sent.first { $0.requests?.isEmpty == false } : nil
        if let active = sending.first {
            HStack(spacing: 8) {
                Button {
                    panel = .init(id: request?.id ?? active.id)
                } label: {
                    Label(request == nil ? statusTitle(for: active) : copy.pendingAsk, systemImage: "location.fill")
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                Button(role: .destructive) { confirm = true } label: {
                    Image(systemName: "stop.circle.fill").font(.title2).frame(width: 44, height: 44)
                }
                .accessibilityLabel(copy.stopAllHint)
                .accessibilityIdentifier("family.location.stopAll")
                .confirmationDialog(copy.stopAllHint, isPresented: $confirm, titleVisibility: .visible) {
                    Button(copy.stopAllHint, role: .destructive) { publisher.stopAll() }
                    Button(L10n.text("cancel", settings.language), role: .cancel) {}
                }
            }
        } else if let id = family.pendingLocationStops.sorted().first {
            Button {
                family.resumeLocationStops()
                if family.sent.contains(where: { $0.id == id }) { panel = .init(id: id) }
            } label: {
                Label(copy.stopPendingHint, systemImage: "clock.arrow.circlepath")
                    .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        } else if let request, mode == .pilgrim, family.lastError == nil {
            Button { panel = .init(id: request.id) } label: {
                Label(copy.pendingAsk, systemImage: "bubble.left.and.bubble.right")
                    .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
    }

    private func reconcile() {
        if !matched || preview {
            publisher.stopAll()
            panel = nil
            confirm = false
        }
        publisher.reconcile(family: family, token: account.bearerToken,
                            owner: account.iumrahID, active: phase == .active && !preview)
    }
}
