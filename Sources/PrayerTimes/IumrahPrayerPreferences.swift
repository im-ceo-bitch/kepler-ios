import CoreLocation
import Combine
import Foundation
import UserNotifications

struct IumrahPrayerNotificationPreference: Codable, Equatable {
    var enabled = false
    var offsetMinutes = 0
    var sound = true
    // Optional for backward-compatible decoding of preferences saved before
    // early reminders were introduced.
    var earlyReminderMinutes: Int? = nil
}

@MainActor
final class IumrahPrayerState: ObservableObject {
    @Published var place: IumrahPrayerPlace { didSet { persist() } }
    @Published var method: IumrahPrayerMethod { didSet { persist() } }
    @Published var hanafi: Bool { didSet { persist() } }
    @Published var wallpaper: IumrahPrayerWallpaper { didSet { persist() } }
    @Published var notifications: [String: IumrahPrayerNotificationPreference] { didSet { persist() } }

    private struct Persisted: Codable {
        var place: IumrahPrayerPlace
        var method: IumrahPrayerMethod
        var hanafi: Bool
        var wallpaper: IumrahPrayerWallpaper
        var notifications: [String: IumrahPrayerNotificationPreference]
    }
    private static let storageKey = "iumrah.prayerTimes.preferences.v2"

    init() {
        let previous = UserDefaults.standard.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode(Persisted.self, from: $0) }
        let restored = previous?.place
        place = (restored?.isValid == true) ? restored! : IumrahPrayerPlace.presets[0]
        method = previous?.method ?? .ummAlQura
        hanafi = previous?.hanafi ?? false
        wallpaper = previous?.wallpaper ?? .seaPrayer
        notifications = previous?.notifications ?? [:]
    }

    func preference(for kind: IumrahPrayerKind) -> IumrahPrayerNotificationPreference {
        notifications[kind.rawValue] ?? .init()
    }

    func setPreference(_ preference: IumrahPrayerNotificationPreference, for kind: IumrahPrayerKind) {
        var next = notifications
        var value = preference
        value.offsetMinutes = min(30, max(-30, value.offsetMinutes))
        next[kind.rawValue] = value
        notifications = next
    }

    private func persist() {
        let value = Persisted(place: place, method: method, hanafi: hanafi, wallpaper: wallpaper, notifications: notifications)
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}

@MainActor
final class IumrahPrayerLocation: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var working = false
    @Published var message: String?
    @Published var resolved: IumrahPrayerPlace?
    private let manager = CLLocationManager()
    private var awaitingAuthorization = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func request() {
        guard !working else { return }
        message = nil
        guard CLLocationManager.locationServicesEnabled() else {
            message = "Location Services are disabled. Choose a city manually."
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            working = true
            awaitingAuthorization = true
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            working = true
            manager.requestLocation()
        case .denied, .restricted:
            message = "Location access is unavailable. Choose a city manually or enable access in Settings."
        @unknown default:
            message = "Location unavailable. Choose a city manually."
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard awaitingAuthorization else { return }
        if manager.authorizationStatus == .notDetermined { return }
        awaitingAuthorization = false
        if manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse {
            manager.requestLocation()
        } else {
            working = false
            message = "Location permission was not granted. You can select a city manually."
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, CLLocationCoordinate2DIsValid(location.coordinate) else {
            working = false
            message = "Could not obtain a valid location."
            return
        }
        Task { @MainActor in
            let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first
            let title = placemark?.locality ?? placemark?.administrativeArea ?? "Current location"
            let zone = placemark?.timeZone?.identifier ?? TimeZone.autoupdatingCurrent.identifier
            resolved = IumrahPrayerPlace(
                id: "current", name: title,
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                timeZoneID: zone
            )
            working = false
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        working = false
        message = "Unable to locate: \(error.localizedDescription)"
    }
}

@MainActor
enum IumrahPrayerNotifications {
    private static let prefix = "iumrah.prayer."
    // Do not modify the user's persisted home city or calculation preferences.
    private static var travelActive = false
    private static var travelCity: IumrahTravelCity?
    private static var revision = 0
    private static var pendingSync: Task<Bool, Never>?
    static func setTravelContext(active: Bool, city: IumrahTravelCity?, refresh: Bool = false) async {
        let next = active ? city : nil
        guard travelActive != active || travelCity != next || refresh else { return }
        travelActive = active; travelCity = next
        _ = await synchronize(state: IumrahPrayerState())
    }
    static func synchronize(state: IumrahPrayerState, allowPermissionPrompt: Bool = false) async -> Bool {
        revision &+= 1; let current = revision
        let previous = pendingSync
        let task = Task { @MainActor in
            _ = await previous?.value
            guard current == revision else { return false }
            return await schedule(state: state, allowPermissionPrompt: allowPermissionPrompt, current: current)
        }
        pendingSync = task
        let result = await task.value
        if current == revision { pendingSync = nil }
        return result
    }
    private static func schedule(state: IumrahPrayerState, allowPermissionPrompt: Bool, current: Int) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        guard current == revision else { return false }
        let existingIDs = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
        if !existingIDs.isEmpty { center.removePendingNotificationRequests(withIdentifiers: existingIDs) }
        guard IumrahJourneyNotificationPreferences.shared.enabled(.prayer), state.notifications.values.contains(where: { $0.enabled }) else { return true }
        let permission = await center.notificationSettings()
        var authorized = permission.authorizationStatus == .authorized || permission.authorizationStatus == .provisional
        if permission.authorizationStatus == .notDetermined && allowPermissionPrompt {
            authorized = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
        guard authorized, current == revision else { return false }
        // During an active trip with unconfirmed city, do not send reminders for a guessed location.
        if travelActive && travelCity == nil { return true }
        let place = travelCity.flatMap { city in IumrahPrayerPlace.presets.first { $0.id == city.rawValue } } ?? state.place
        let method = state.method
        let hanafi = state.hanafi
        let preferences = state.notifications
        let now = Date()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = place.timeZone
        let capacity = max(0, min(56, 64 - (pending.count - existingIDs.count)))
        var requestsAdded = 0
        // Do not schedule a whole week in a city the pilgrim may leave tomorrow.
        let horizon = travelActive ? now.addingTimeInterval(12 * 3600) : Date.distantFuture
        for dayOffset in 0..<8 {
            guard let date = calendar.date(byAdding: .day, value: dayOffset, to: now) else { continue }
            let schedule = IumrahPrayerCalculator.calculate(on: date, place: place, method: method, hanafi: hanafi)
            for entry in schedule.entries {
                guard let preference = preferences[entry.kind.rawValue], preference.enabled else { continue }
                let fireDate = entry.date.addingTimeInterval(TimeInterval(preference.offsetMinutes * 60))
                guard current == revision else { return false }
                guard fireDate > now.addingTimeInterval(10), fireDate <= horizon else { continue }
                guard requestsAdded < capacity else { break }
                var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                components.timeZone = place.timeZone
                let content = UNMutableNotificationContent()
                content.title = travelActive ? entry.kind.travelRussianTitle : entry.kind.title
                content.body = "Наступило время молитвы · \(travelCity?.title ?? place.name)"
                content.sound = preference.sound ? IumrahNotificationSound.sound : nil
                content.userInfo = ["iumrahCategory": "prayerTimes", "kind": entry.kind.rawValue]
                let id = prefix + String(Int(fireDate.timeIntervalSince1970)) + "." + entry.kind.rawValue
                let request = UNNotificationRequest(identifier: id, content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
                if (try? await center.add(request)) != nil { requestsAdded += 1 }
                guard current == revision else { center.removePendingNotificationRequests(withIdentifiers: [id]); return false }
                if let lead = preference.earlyReminderMinutes,
                   [5, 10, 15, 30].contains(lead), requestsAdded < capacity {
                    let earlyFire = entry.date.addingTimeInterval(-Double(lead * 60))
                    if earlyFire > now.addingTimeInterval(10), earlyFire <= horizon {
                        var earlyComponents = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: earlyFire)
                        earlyComponents.timeZone = place.timeZone
                        let earlyContent = UNMutableNotificationContent()
                        earlyContent.title = travelActive ? entry.kind.travelRussianTitle : entry.kind.title
                        earlyContent.body = "До молитвы \(lead) мин · \(travelCity?.title ?? place.name)"
                        earlyContent.sound = preference.sound ? IumrahNotificationSound.sound : nil
                        earlyContent.userInfo = ["iumrahCategory": "prayerTimes", "kind": entry.kind.rawValue, "earlyReminder": true]
                        let earlyRequest = UNNotificationRequest(
                            identifier: prefix + String(Int(earlyFire.timeIntervalSince1970)) + ".early." + entry.kind.rawValue,
                            content: earlyContent,
                            trigger: UNCalendarNotificationTrigger(dateMatching: earlyComponents, repeats: false)
                        )
                        if (try? await center.add(earlyRequest)) != nil { requestsAdded += 1 }
                        guard current == revision else { center.removePendingNotificationRequests(withIdentifiers: [earlyRequest.identifier]); return false }
                    }
                }
            }
        }
        return true
    }

    static func preview(kind: IumrahPrayerKind, sound: Bool) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let permission = await center.notificationSettings()
        var authorized = permission.authorizationStatus == .authorized || permission.authorizationStatus == .provisional
        if permission.authorizationStatus == .notDetermined {
            authorized = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
        guard authorized else { return false }
        let content = UNMutableNotificationContent()
        content.title = kind.title
        content.body = "iumrah Prayer Times · test notification"
        content.sound = sound ? IumrahNotificationSound.sound : nil
        return (try? await center.add(UNNotificationRequest(
            identifier: prefix + "preview", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        ))) != nil
    }
}

// Russian presentation for Travel Mode without changing legacy localization resources.
extension IumrahPrayerKind {
    var travelRussianTitle: String {
        switch self { case .fajr: return "Фаджр"; case .sunrise: return "Восход"; case .dhuhr: return "Зухр"; case .asr: return "Аср"; case .maghrib: return "Магриб"; case .isha: return "Иша"; case .duha: return "Духа"; case .tahajjud: return "Тахаджуд" }
    }
}
