import SwiftUI
import UserNotifications

struct TogetherAlertLifecycle: ViewModifier {
    let preview: Bool
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var bookings: BookingStore
    @ObservedObject private var alerts = TogetherAlerts.shared
    @ObservedObject private var push = PushNotificationManager.shared
    @ObservedObject private var network = IumrahConnectivityMonitor.shared

    private struct Context: Equatable {
        let active, preview, connected, configured: Bool
        let token, owner: String?
    }
    private var context: Context {
        .init(active: phase == .active, preview: preview, connected: network.status != .offline,
              configured: together.matches(account), token: account.bearerToken, owner: account.iumrahID)
    }
    private struct Registration: Equatable {
        let context: Context
        let preference: Int
        let device: String?
        let permission: Int
        let checked, failed, ready, empty: Bool
        let locale: String
    }
    private var registration: Registration {
        .init(context: context, preference: alerts.preference, device: push.deviceToken,
              permission: push.authorizationStatus.rawValue, checked: push.authorizationChecked,
              failed: push.lastError != nil, ready: !together.rooms.isEmpty, empty: together.confirmedEmpty,
              locale: settings.language.rawValue)
    }
    private struct Destination: Equatable {
        let context: Context
        let receipt: TogetherAlertReceipt?
    }

    func body(content: Content) -> some View {
        content
            .task(id: registration) {
                let input = registration
                guard input.context.active, !input.context.preview, input.context.configured else { return }
                await alerts.synchronize(together, connected: input.context.connected, locale: input.locale)
            }
            .task(id: Destination(context: context, receipt: alerts.receipt)) {
                guard let item = alerts.receipt, context.active else { return }
                if preview { bookings.returnToActualJourney(); return }
                guard context.configured, context.connected else { return }
                await open(item)
            }
            .onChange(of: alerts.refresh) { _, _ in
                guard context.active, !preview, context.connected else { return }
                Task { await together.refresh() }
            }
            .alert(TogetherAlertCopy(language: settings.language).expired, isPresented: $alerts.expired) {
                Button("OK", role: .cancel) {}
            }
    }

    @MainActor private func open(_ item: TogetherAlertReceipt) async {
        var failures = 0
        while !Task.isCancelled && alerts.receipt == item {
            guard item.valid(at: .now), alerts.enabled else { alerts.finish(item, invalid: true); return }
            do {
                try await together.open(item)
                alerts.finish(item)
                return
            } catch {
                guard !Task.isCancelled else { return }
                let code = FamilyAccessError.sanitized(error).code
                if !["FAMILY_UNAVAILABLE", "OFFLINE", "RATE_LIMITED"].contains(code) {
                    alerts.finish(item, invalid: true)
                    await together.refresh()
                    return
                }
                failures += 1
                do { try await Task.sleep(for: .seconds(TogetherCadence.retry(failures))) }
                catch { return }
            }
        }
    }
}
