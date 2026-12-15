import Foundation
import CryptoKit
import UserNotifications
import Combine

@MainActor
final class IumrahJourneyNotificationPreferences: ObservableObject {
    static let shared = IumrahJourneyNotificationPreferences()
    private let key = "iumrah.journey.notification.categories.v1"
    @Published private(set) var disabled: Set<String>
    @Published var quietHours: Bool { didSet { UserDefaults.standard.set(quietHours, forKey: "iumrah.journey.notification.quiet") } }
    private init() {
        disabled = Set(UserDefaults.standard.stringArray(forKey: key) ?? ["offers"])
        quietHours = UserDefaults.standard.bool(forKey: "iumrah.journey.notification.quiet")
    }
    func enabled(_ category: IumrahNotificationCategory) -> Bool { !disabled.contains(category.rawValue) }
    func set(_ category: IumrahNotificationCategory, enabled: Bool) {
        if enabled { disabled.remove(category.rawValue) } else { disabled.insert(category.rawValue) }
        UserDefaults.standard.set(disabled.sorted(), forKey: key)
    }
}

/// Registration uses the same scoped booking proof as the existing Live Activities.
/// The opaque control can only stop a subscription, not read a booking or its feed.
@MainActor
final class IumrahJourneyNotificationSync {
    static let shared = IumrahJourneyNotificationSync()
    private struct Request: Encodable { let control: String; let bookingID: String; let deviceToken: String?; let categories: [String]; let quietHours: Bool; let timeZone: String }
    private struct Stop: Encodable { let control: String }
    private struct Event: Decodable { let id: String; let booking_id: String; let category: String; let title: String; let body: String; let observed: Double; let expires: Double; let urgent: Int }
    private struct Response: Decodable { let ok: Bool; let events: [Event]? }
    private let controlsKey = "iumrah.journey.notification.controls.v1"
    private var controls: [String:String] = UserDefaults.standard.dictionary(forKey: "iumrah.journey.notification.controls.v1") as? [String:String] ?? [:]
    private var revision = 0
    private var pending: Task<Void, Never>?
    private var lastSync: Date = .distantPast
    private var lastFingerprint = ""
    private func identity(_ s: StoredBookingSession) -> String {
        SHA256.hash(data: Data((s.id + "|" + s.accessToken).utf8)).map { String(format: "%02x", $0) }.joined()
    }
    func synchronize(sessions: [StoredBookingSession], token: String?, force: Bool = false) async {
        guard IumrahClientReleasePolicy.remoteJourneyNotificationsEnabled else { return }
        let scope = ClientNotificationCenter.shared.scopeRevision
        let scoped = sessions.filter { $0.hasServerIdentity && !$0.accessToken.isEmpty && $0.journeyCandidate.status.isActive }
        let preferences = IumrahJourneyNotificationPreferences.shared
        let categories = [IumrahNotificationCategory.flights, .airport].filter { preferences.enabled($0) }.map(\.rawValue)
        let quiet = preferences.quietHours, zone = TimeZone.autoupdatingCurrent.identifier
        let fingerprint = String(scope) + "|" + scoped.map(identity).sorted().joined(separator: ",") + "|" + (token ?? "") + "|" + categories.joined(separator: ",") + "|\(quiet)|\(zone)"
        if !force, fingerprint == lastFingerprint, Date().timeIntervalSince(lastSync) < 300 { return }
        lastFingerprint = fingerprint; lastSync = .now
        revision &+= 1; let current = revision
        let previous = pending
        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, self.revision == current, ClientNotificationCenter.shared.scopeRevision == scope else { return }
            let allowed = Set(scoped.map(self.identity))
            for key in Array(self.controls.keys) where !allowed.contains(key) {
                guard self.revision == current, ClientNotificationCenter.shared.scopeRevision == scope, let control = self.controls[key] else { return }
                let result: Response? = try? await APIClient.shared.post("/api/package/journey/notifications/stop", body: Stop(control: control), timeoutInterval: 8)
                if result?.ok == true { self.controls[key] = nil; self.persist() }
            }
            for s in scoped.prefix(12) {
                guard self.revision == current, ClientNotificationCenter.shared.scopeRevision == scope else { return }
                let key = self.identity(s)
                let control = self.controls[key] ?? (UUID().uuidString + UUID().uuidString)
                self.controls[key] = control; self.persist()
                let request = Request(control: control, bookingID: s.id, deviceToken: token, categories: categories, quietHours: quiet, timeZone: zone)
                do {
                    let result: Response = try await APIClient.shared.post("/api/package/journey/notifications", body: request, headers: ["X-Booking-Token": s.accessToken], timeoutInterval: 8)
                    guard self.revision == current, ClientNotificationCenter.shared.scopeRevision == scope, result.ok else { return }
                    let values = (result.events ?? []).filter { $0.booking_id == s.id && $0.observed.isFinite && $0.expires.isFinite && $0.observed > 0 && $0.expires > Date().timeIntervalSince1970 * 1000 && $0.observed <= Date().timeIntervalSince1970 * 1000 + 60_000 }.map { e in
                        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                        return ClientSystemNotification(id: e.id, title: e.title, body: e.body, targetScope: "booking", destination: "flights", destinationBookingID: s.id, createdBy: "iumrah", status: "published", matchedDevices: 0, pushSentCount: 0, pushFailedCount: 0, createdAt: f.string(from: Date(timeIntervalSince1970: e.observed / 1000)), sentAt: nil, expiresAt: f.string(from: Date(timeIntervalSince1970: e.expires / 1000)), isRead: false, category: e.category, urgent: e.urgent == 1)
                    }
                    ClientNotificationCenter.shared.mergeJourneyEvents(values)
                } catch {
                    // No fabricated feed; local booking history remains available.
                    if self.revision == current {
                        switch error {
                        case APIError.status(409), APIError.server(409, _): self.controls[key] = nil; self.persist()
                        default: break
                        }
                    }
                }
            }
        }
        pending = task; await task.value
        if revision == current { pending = nil }
    }
    private func persist() { UserDefaults.standard.set(controls, forKey: controlsKey) }
}

@MainActor
enum IumrahJourneyReminderScheduler {
    private static let prefix = "iumrah.journey-reminder."
    private static var revision = 0
    private static var pending: Task<Void,Never>?
    static func synchronize(_ sessions: [StoredBookingSession], itineraries: [String:[BookingItineraryItem]] = [:], operationalResults: [String:[String:IumrahFlightDetailResult]] = [:]) async {
        revision &+= 1; let current = revision, scope = ClientNotificationCenter.shared.scopeRevision
        let previous = pending
        let task = Task { @MainActor in
            await previous?.value
            guard current == revision, scope == ClientNotificationCenter.shared.scopeRevision else { return }
            await schedule(sessions, itineraries: itineraries, operationalResults: operationalResults, current: current, scope: scope)
        }
        pending = task; await task.value
        if revision == current { pending = nil }
    }
    static func syncDelivered() async {
        let scope = ClientNotificationCenter.shared.scopeRevision
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
        guard scope == ClientNotificationCenter.shared.scopeRevision else { return }
        for item in delivered {
            let request = item.request, id = request.identifier
            if id.hasPrefix("iumrah.prayer."), id != "iumrah.prayer.preview" {
                ClientNotificationCenter.shared.observeDeliveredReminder(id: id, title: "Напоминание о молитве", date: item.date, category: .prayer, bookingID: nil)
            } else if id.hasPrefix(prefix), let booking = request.content.userInfo["destinationBookingID"] as? String {
                ClientNotificationCenter.shared.observeDeliveredReminder(id: id, title: request.content.title, date: item.date, category: .journey, bookingID: booking)
            }
        }
    }
    private static func schedule(_ sessions: [StoredBookingSession], itineraries: [String:[BookingItineraryItem]], operationalResults: [String:[String:IumrahFlightDetailResult]], current: Int, scope: Int) async {
        let center = UNUserNotificationCenter.current()
        let requests = await center.pendingNotificationRequests()
        let existing = requests.filter { $0.identifier.hasPrefix(prefix) }
        let permission = await center.notificationSettings()
        guard current == revision, scope == ClientNotificationCenter.shared.scopeRevision else { return }
        let prefs = IumrahJourneyNotificationPreferences.shared
        guard prefs.enabled(.journey), [.authorized, .provisional, .ephemeral].contains(permission.authorizationStatus) else {
            center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier)); return
        }
        let now = Date()
        func candidate(_ booking: String, _ key: String, _ date: Date, _ title: String) -> (String,Date,String,String)? {
            guard date > now.addingTimeInterval(60), date < now.addingTimeInterval(7*86400) else { return nil }
            if prefs.quietHours && IumrahNotificationPolicy.quiet(hour: Calendar.autoupdatingCurrent.component(.hour, from: date), start: 22, end: 7) { return nil }
            let hash = SHA256.hash(data: Data((booking + "|" + key + "|" + String(date.timeIntervalSince1970)).utf8)).map { String(format: "%02x", $0) }.joined()
            return (prefix + hash,date,title,booking)
        }
        var candidates: [(String,Date,String,String)] = []
        for s in sessions where [.ready,.travel].contains(s.journeyCandidate.status.phase ?? .discovery) {
            for flight in IumrahJourneyFlight.all(s) {
                guard let departure = flight.departureDate, flight.leg.stops == 0, flight.leg.verifiedNumber != nil else { continue }
                let result = operationalResults[s.id]?[flight.id]
                let detail = result.flatMap { IumrahFlightIntelligencePolicy.isFresh($0, now: now) ? $0.detail : nil }
                if let status = detail?.status, ["Canceled", "Cancelled", "CanceledUncertain", "Diverted", "Arrived", "Departed", "EnRoute", "Approaching"].contains(status) { continue }
                let effective = IumrahFlightIntelligencePolicy.date(detail?.departureEstimatedUTC ?? detail?.departureRevised) ?? departure
                if let c = candidate(s.id,flight.id,effective.addingTimeInterval(-24*3600),"Предстоящий перелёт") { candidates.append(c) }
            }
            // Only explicitly confirmed itinerary events, in the known Saudi local zone.
            for item in itineraries[s.id] ?? [] where item.bookingID == s.id && item.executionState == "confirmed" {
                guard let kind = item.kind, let title = IumrahNotificationPolicy.itineraryTitle(kind), let time = item.timeLocal,
                      let date = IumrahNotificationPolicy.saudiDate(day: item.dateLocal, time: time) else { continue }
                if let c = candidate(s.id,item.id,date.addingTimeInterval(-3600),title) { candidates.append(c) }
            }
        }
        let slots = max(0,min(8,64 - (requests.count - existing.count)))
        var seen = Set<String>()
        let desired = Array(candidates.sorted { $0.1 < $1.1 }.filter { seen.insert($0.0).inserted }.prefix(slots)), ids = Set(desired.map { $0.0 })
        center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier).filter { !ids.contains($0) })
        for (id,fire,title,booking) in desired where !existing.contains(where: { $0.identifier == id }) {
            guard current == revision, scope == ClientNotificationCenter.shared.scopeRevision else { return }
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            var components = calendar.dateComponents([.year,.month,.day,.hour,.minute,.second], from: fire); components.timeZone = calendar.timeZone
            let content = UNMutableNotificationContent(); content.title = title; content.body = "Проверьте актуальное расписание и документы в iumrah."; content.sound = IumrahNotificationSound.sound
            content.userInfo = ["type":"system_notification", "destination":"route", "category":"journey", "destinationBookingID":booking]
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
            if current != revision || scope != ClientNotificationCenter.shared.scopeRevision { center.removePendingNotificationRequests(withIdentifiers: [id]); return }
        }
    }
}
