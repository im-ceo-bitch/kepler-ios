import SwiftUI

/// All entry points, including the first-launch screen, share a single sheet.
/// Merely opening the app never creates a guest credential or starts a sensor.
struct TogetherLifecycle: ViewModifier {
    let mode: FamilyMode?
    let bookingID: String?
    let preview: Bool
    @Binding var day: String
    let onJoin: () -> Void
    let onObserver: (FamilyInvitation?) -> Void
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var access: FamilyAccessStore
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @ObservedObject private var network = IumrahConnectivityMonitor.shared

    private struct Scope: Equatable {
        let token, owner, booking: String?
        let preview: Bool
        let language: AppSettingsStore.Language
    }
    private var scope: Scope {
        Scope(token: account.bearerToken, owner: account.iumrahID, booking: bookingID,
              preview: preview, language: settings.language)
    }
    private struct Monitor: Equatable {
        let scope: Scope
        let active, visible, connected, upgraded, failed, sending, lowPower, configured: Bool
        let sheet: String?
    }
    private var monitor: Monitor {
        Monitor(scope: scope, active: phase == .active,
                visible: mode == .pilgrim && chrome.currentTab == .together,
                connected: network.status != .offline, upgraded: access.verifiedAt != nil,
                failed: access.lastError != nil,
                sending: together.sharing, lowPower: lowPower, configured: together.matches(account), sheet: together.sheet?.id)
    }

    func body(content: Content) -> some View {
        content
            .modifier(TogetherAlertLifecycle(preview: preview))
            .safeAreaInset(edge: .top, spacing: 0) {
                if phase == .active && !preview && together.matches(account) {
                    sharingStatus
                }
            }
            .sheet(item: $together.sheet) { sheet in
                switch sheet {
                case .nearby(let room, let member):
                    NavigationStack { TogetherNearbyView(roomID: room, memberID: member) }
                default:
                    TogetherInvitationView(sheet: sheet)
                        .id(sheet.id)
                }
            }
            .onChange(of: scope, initial: true) { _, state in
                together.configure(account, booking: state.booking, preview: state.preview, language: state.language)
            }
            .onChange(of: together.joined) { _, _ in onJoin() }
            .onChange(of: together.observerInvite) { _, invitation in
                guard let invitation else { return }
                together.observerInvite = nil
                onObserver(invitation)
            }
            .onChange(of: phase, initial: true) { _, scene in
                if scene == .background { together.backgrounded() }
                if scene == .active {
                    lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
                    together.resumed()
                    if network.status == .offline { network.refresh() }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
            .onChange(of: network.status == .offline) { _, offline in
                together.connectionChanged(online: !offline)
            }
            .task(id: phase == .active) {
                guard phase == .active, let zone = TimeZone(secondsFromGMT: 10_800) else { return }
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = zone
                while !Task.isCancelled {
                    let now = Date.now
                    let current = TogetherCalendar.day(now)
                    if day != current { day = current }
                    guard let end = calendar.dateInterval(of: .day, for: now)?.end else { return }
                    do { try await Task.sleep(for: .seconds(max(1, end.timeIntervalSinceNow + 1))) }
                    catch { return }
                }
            }
            .task(id: monitor) { await poll(monitor) }
    }

    @ViewBuilder private var sharingStatus: some View {
        let copy = FamilyLocationCopy(language: settings.language)
        if together.stopping {
            Text(copy.confirmingStop).font(.footnote)
                .padding(.horizontal).padding(.vertical, 8)
                .frame(maxWidth: .infinity).background(.regularMaterial)
        } else if together.sharing && !monitor.visible {
            Button { together.stop() } label: {
                Label(copy.stop, systemImage: "location.slash.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }.background(.regularMaterial)
        }
    }

    @MainActor private func poll(_ state: Monitor) async {
        guard state.active, !state.scope.preview, together.matches(account) else { return }
        if !state.connected {
            if !together.rooms.isEmpty { together.obscure() }
            // A failed HTTP probe need not cause a new NWPath event. Recheck
            // while Family is in use, including after an offline cold launch.
            guard state.visible || state.sending || together.hasMembership ||
                    TogetherAlerts.shared.enabled || TogetherAlerts.shared.receipt != nil else { return }
            var interval = state.lowPower ? 45 : 22
            while network.status == .offline && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(interval)) } catch { return }
                network.refresh()
                interval = min(120, interval * 2)
            }
            return
        }
        if state.scope.token != nil && !state.upgraded && !state.failed { return }
        // While issuing an invite, its short status loop owns the refresh.
        guard state.sheet != "invite" else { return }
        let interval = TogetherCadence.poll(nearby: state.sheet == "nearby", visible: state.visible,
                                            sending: state.sending, lowPower: state.lowPower)
        while !Task.isCancelled {
            await together.refreshIfNeeded(seconds: interval - 1)
            guard state.visible || state.sending || together.hasMembership ||
                    (together.readFailures > 0 && !together.confirmedEmpty) else { return }
            let delay = together.readFailures > 0 ? TogetherCadence.retry(together.readFailures) : interval
            do { try await Task.sleep(for: .seconds(delay)) }
            catch { return }
        }
    }
}
