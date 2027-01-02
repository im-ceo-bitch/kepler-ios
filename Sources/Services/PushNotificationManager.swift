import Combine
import Foundation
import UIKit
import UserNotifications

struct IumrahPushEvent: Equatable {
    let type: String
    let bookingID: String?
    let status: String?
    let pilgrimID: String?
    let notificationID: String?
    let destination: String?
    let destinationBookingID: String?
}

@MainActor
final class PushNotificationManager: ObservableObject {
    static let shared = PushNotificationManager()

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var deviceToken: String?
    @Published private(set) var lastError: String?
    @Published private(set) var lastEvent: IumrahPushEvent?
    @Published private(set) var lastOpenedEvent: IumrahPushEvent?
    @Published private(set) var eventRevision: Int = 0
    @Published private(set) var openRevision: Int = 0

    @Published private(set) var authorizationChecked = false
    var activeChatBookingID: String?

    private let tokenDefaultsKey = "iumrah.app.apns.device-token"

    private init() {
        // APNs tokens may change after reinstall/restore. Wait for the current callback.
        deviceToken = nil
        UserDefaults.standard.removeObject(forKey: tokenDefaultsKey)
    }

    var isAuthorized: Bool {
        switch authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        default:
            return false
        }
    }

    func statusText(language: AppSettingsStore.Language) -> String {
        switch authorizationStatus {
        case .notDetermined:
            return L10n.text("notifications_not_determined", language)
        case .denied:
            return L10n.text("notifications_denied", language)
        case .authorized:
            return deviceToken == nil
                ? L10n.text("notifications_registering", language)
                : L10n.text("notifications_enabled", language)
        case .provisional:
            return L10n.text("notifications_provisional", language)
        case .ephemeral:
            return L10n.text("notifications_ephemeral", language)
        @unknown default:
            return L10n.text("notifications_unknown", language)
        }
    }

    func refreshAndRegisterIfAllowed() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
        authorizationChecked = true

        if isAuthorized {
            UIApplication.shared.registerForRemoteNotifications()
        } else if authorizationStatus == .denied {
            deviceToken = nil
            UserDefaults.standard.removeObject(forKey: tokenDefaultsKey)
        }
    }

    func ensureAuthorizationForBookedTrips(hasBookings: Bool) async {
        await refreshAndRegisterIfAllowed()
        guard hasBookings, authorizationStatus == .notDetermined else { return }
        await requestAuthorization()
    }

    func ensureAuthorizationForClientNotifications() async {
        await refreshAndRegisterIfAllowed()
        guard authorizationStatus == .notDetermined else { return }
        await requestAuthorization()
    }

    func requestAuthorization() async {
        lastError = nil

        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .badge, .sound]
            )
            await refreshAndRegisterIfAllowed()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func prepareBookingCreationToken() async -> String? {
        await ensureAuthorizationForBookedTrips(hasBookings: true)
        guard isAuthorized else { return nil }
        for _ in 0..<8 {
            if let token = deviceToken, !token.isEmpty { return token }
            if Task.isCancelled { return nil }
            try? await Task.sleep(for: .milliseconds(150))
        }
        return deviceToken
    }

    func didRegister(deviceToken data: Data) {
        let token = data.map { String(format: "%02x", $0) }.joined()
        deviceToken = token
        lastError = nil

        #if DEBUG
        print("[iumrah] APNs device token registered")
        #endif
    }

    func didFailToRegister(error: Error) {
        deviceToken = nil
        UserDefaults.standard.removeObject(forKey: tokenDefaultsKey)
        lastError = error.localizedDescription
        #if DEBUG
        print("[iumrah] APNs registration failed: \(error.localizedDescription)")
        #endif
    }

    func receiveRemotePayload(_ userInfo: [AnyHashable: Any], opened: Bool = false) {
        let type = (userInfo["type"] as? String) ?? "notification"
        let bookingID = (userInfo["bookingID"] as? String) ?? (userInfo["bookingId"] as? String) ?? (userInfo["destinationBookingID"] as? String)
        let status = userInfo["status"] as? String
        let notificationID = userInfo["notificationID"] as? String
        let destination = userInfo["destination"] as? String
        let destinationBookingID = userInfo["destinationBookingID"] as? String
        let event = IumrahPushEvent(
            type: type,
            bookingID: bookingID,
            status: status,
            pilgrimID: userInfo["pilgrimID"] as? String,
            notificationID: notificationID,
            destination: destination,
            destinationBookingID: destinationBookingID
        )
        lastEvent = event
        eventRevision &+= 1
        if opened {
            lastOpenedEvent = event
            openRevision &+= 1
        }
    }
}
