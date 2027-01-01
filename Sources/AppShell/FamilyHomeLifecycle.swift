import SwiftUI

enum FamilyHomeRoute: Hashable, Identifiable {
    case person(String), event(String), care(String), inbox, events, unavailable
    var id: Self { self }
}

@MainActor final class FamilyHomeRoutes: ObservableObject {
    @Published var sheet: FamilyHomeRoute?
    @Published var focus: String?
    var mapDestination: String?
    var openOtherAlerts = false
    var packageDestination: FamilyPackageDestination?
    @Published var repeatSession: FamilyRepeatSession?

    func openPackage(_ destination: FamilyPackageDestination) {
        guard sheet != nil else { return }
        packageDestination = destination
        sheet = nil
    }

    func present(_ route: FamilyHomeRoute) {
        IumrahHaptics.selection()
        sheet = route
    }

    func reset() {
        openOtherAlerts = false
        mapDestination = nil
        packageDestination = nil
        repeatSession = nil
        sheet = nil
        focus = nil
    }
}

private struct FamilyHomeSnapshotKey: EnvironmentKey {
    static let defaultValue = FamilyHomePolicy.snapshot([])
}

extension EnvironmentValues {
    var familyHomeSnapshot: FamilyHomeSnapshot {
        get { self[FamilyHomeSnapshotKey.self] }
        set { self[FamilyHomeSnapshotKey.self] = newValue }
    }
}

/// One subscription per mounted workspace. Neither the selected tab, the
/// navigation stack nor a newly pushed sheet starts an additional polling loop.
struct FamilyHomeLifecycle: ViewModifier {
    @ObservedObject var home: FamilyHomeRoutes
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @Environment(\.scenePhase) private var scene
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    @ObservedObject private var alerts = FamilyHomeAlerts.shared
    @State private var cached = FamilyHomePolicy.snapshot([])
    @State private var sampled: [FamilyAccessItem] = []

    private var matches: Bool {
        family.matchesAccount(token: account.bearerToken, owner: account.iumrahID)
    }
    private var live: Bool { !suppressed && scene == .active && network.status != .offline && matches }
    private var available: Bool { live && family.lastError == nil && family.verifiedAt != nil }
    private var snapshot: FamilyHomeSnapshot {
        guard available else { return FamilyHomeSnapshotKey.defaultValue }
        // A dropped permission must disappear in the same render as the new list.
        return sampled == family.received ? cached : FamilyHomePolicy.snapshot(family.received)
    }

    func body(content: Content) -> some View {
        content
            .sheet(item: $home.sheet, onDismiss: {
                if let person = home.mapDestination {
                    home.mapDestination = nil
                    if snapshot.person(id: person)?.item.state == "active" {
                        home.focus = person
                        chrome.currentTab = .booking
                    } else {
                        home.present(.unavailable)
                    }
                } else if let destination = home.packageDestination {
                    home.packageDestination = nil
                    switch destination {
                    case .saved:
                        chrome.openPackages()
                        chrome.showsFamilyPackages = true
                    case .catalog:
                        chrome.openPackages()
                    case .plan(let template):
                        home.repeatSession = FamilyRepeatSession(template: template)
                    }
                } else if home.openOtherAlerts {
                    home.openOtherAlerts = false
                    chrome.openNotifications()
                }
            }) { route in
                FamilyHomeSheet(root: route)
                    .environment(\.familyHomeSnapshot, snapshot)
            }
            .environment(\.familyHomeSnapshot, snapshot)
            .fullScreenCover(item: $home.repeatSession) { session in
                FamilyRepeatFlow(template: session.template).id(session.id)
            }
            .task(id: live) {
                guard live else { return }
                await family.refreshIfStale(after: 8)
                while !Task.isCancelled {
                    let mapOpen = chrome.currentTab == .booking
                    let fast = family.received.contains {
                        $0.state == "pending" || ($0.state == "active" && !$0.paused && $0.access.allows(.location)
                            && (mapOpen || $0.locationUntil != nil))
                    }
                    let delay = family.lastError != nil ? 30 : (fast ? 8 : 20)
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                    guard !Task.isCancelled, live else { return }
                    if !family.received.isEmpty || family.lastError != nil || family.verifiedAt == nil {
                        await family.refreshIfStale(after: delay)
                    }
                }
            }
            .onChange(of: family.received) { _, _ in resample() }
            .task(id: snapshot.next?.at) {
                guard let next = snapshot.next?.at else { return }
                // Re-evaluate the past/future boundary even between list reads.
                let delay = next.timeIntervalSinceNow
                guard delay >= 0, delay <= 86_400 else { return }
                do { try await Task.sleep(for: .seconds(delay + 0.05)) } catch { return }
                if !Task.isCancelled { resample() }
            }
            .onChange(of: family.verifiedAt) { _, _ in resample() }
            .onChange(of: available, initial: true) { _, _ in resample() }
            .onChange(of: family.lastError) { _, error in
                if error != nil { alerts.cancel() }
            }
            .onChange(of: settings.language) { _, _ in resample() }
            .onChange(of: alerts.subscriptions) { _, _ in resample() }
            .onChange(of: network.status == .offline) { _, offline in
                if offline { FamilyRecipientHome.discardPrivateData(in: family); alerts.cancel() }
            }
            .onChange(of: scene) { _, phase in
                if phase == .background { FamilyRecipientHome.discardPrivateData(in: family) }
                if phase == .active { alerts.retryDelivery(); resample() }
            }
            .onChange(of: suppressed) { _, hidden in
                if hidden { home.reset() }
            }
            .onChange(of: account.iumrahID) { _, _ in home.reset() }
            .onChange(of: matches) { _, same in
                if !same { home.reset(); alerts.cancel() }
            }
            .task(id: live ? alerts.pending : nil) {
                guard live, let identifier = alerts.pending else { return }
                await family.refresh()
                guard !Task.isCancelled, live, alerts.pending == identifier else { return }
                let current = available ? FamilyHomePolicy.snapshot(family.received) : FamilyHomeSnapshotKey.defaultValue
                let event = alerts.resolve(identifier, in: current)
                alerts.consume(identifier)
                home.sheet = event.map { .event($0.id) } ?? .unavailable
            }
    }

    private func resample() {
        let rows = available ? family.received : []
        let next = FamilyHomePolicy.snapshot(rows)
        if sampled != rows { sampled = rows }
        if cached != next { cached = next }
        if available {
            alerts.reconcile(next, language: settings.language)
        }
    }
}
