import GoogleSignIn
import UIKit
import UserNotifications

final class IumrahAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private let quickActions = IumrahQuickActionCenter.shared

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        IumrahTravelWalletVault.cleanExportFiles()
        UNUserNotificationCenter.current().delegate = self

        Task { @MainActor in
            // The root owns booking selection after the current account scope
            // is bound. Never put an arbitrary cached booking in a shortcut.
            if application.shortcutItems?.isEmpty != false {
                quickActions.refreshShortcutItems(language: AppSettingsStore.Language(rawValue: UserDefaults.standard.string(forKey: "iumrah.language") ?? AppSettingsStore.Language.uzbek.rawValue) ?? .uzbek, activeBooking: nil)
            }
            await PushNotificationManager.shared.refreshAndRegisterIfAllowed()
            // Restore local prayer reminders after normal launches, without
            // requesting permissions or touching flight/booking notifications.
            _ = await IumrahPrayerNotifications.synchronize(state: IumrahPrayerState())
        }

        if let shortcutItem = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem {
            Task { @MainActor in
                _ = quickActions.queue(shortcutItem: shortcutItem)
            }
        }

        return true
    }


    func application(
        _ application: UIApplication,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        Task { @MainActor in
            let handled = quickActions.queue(shortcutItem: shortcutItem)
            completionHandler(handled)
        }
    }

    func application(
        _ application: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        if GIDSignIn.sharedInstance.handle(url) {
            return true
        }
        // Keep every existing custom URL flow available to the SwiftUI app.
        return false
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Task { @MainActor in
            PushNotificationManager.shared.didRegister(deviceToken: deviceToken)
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        Task { @MainActor in
            PushNotificationManager.shared.didFailToRegister(error: error)
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        if TogetherAlertReceipt.matches(notification.request.content.userInfo) {
            let show = await MainActor.run {
                TogetherAlerts.shared.receive(notification.request.content.userInfo, opened: false)
            }
            return show ? [.banner, .list, .sound] : []
        }
        if notification.request.identifier.hasPrefix("iumrah.family04.") { return [.banner, .list, .sound] }
        if notification.request.identifier == "iumrah.sound.preview" { return [.banner, .list, .sound] }
        if !notification.request.identifier.hasPrefix("iumrah.prayer.") {
            let inCurrentChat = await MainActor.run {
                let manager = PushNotificationManager.shared
                manager.receiveRemotePayload(notification.request.content.userInfo, opened: false)
                guard let active = manager.activeChatBookingID, let event = manager.lastEvent else { return false }
                return event.type.hasPrefix("chat_") && event.bookingID == active
            }
            if inCurrentChat { return [.list, .badge] }
        }
        return [.banner, .list, .sound, .badge]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let identifier = response.notification.request.identifier
        if TogetherAlertReceipt.matches(response.notification.request.content.userInfo) {
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
                await MainActor.run {
                    _ = TogetherAlerts.shared.receive(response.notification.request.content.userInfo, opened: true)
                }
            }
            return
        }
        if identifier.hasPrefix("iumrah.family04.") {
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
                await MainActor.run { FamilyHomeAlerts.shared.open(identifier) }
            }
            return
        }
        guard identifier != "iumrah.sound.preview", identifier != "iumrah.prayer.preview" else { return }
        if identifier.hasPrefix("iumrah.prayer.") {
            await MainActor.run {
                PushNotificationManager.shared.receiveRemotePayload(["type":"system_notification", "destination":"prayer"], opened: true)
            }
            return
        }
        await MainActor.run {
            PushNotificationManager.shared.receiveRemotePayload(response.notification.request.content.userInfo, opened: true)
        }
    }
}
