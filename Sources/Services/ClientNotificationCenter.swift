import Foundation
import Combine

struct ClientSystemNotification: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let body: String
    let targetScope: String
    let destination: String
    let destinationBookingID: String?
    let createdBy: String
    let status: String
    let matchedDevices: Int
    let pushSentCount: Int
    let pushFailedCount: Int
    let createdAt: String
    let sentAt: String?
    let expiresAt: String
    var isRead: Bool
    var category: String? = nil
    var urgent: Bool? = nil
    var eventCategory: IumrahNotificationCategory { IumrahNotificationPolicy.category(explicit: category, destination: destination, scope: targetScope) }
}

private struct ClientNotificationDeviceRegistration: Encodable {
    let installationID: String
    let deviceToken: String?
    let environment: String
    let appBundleID: String
    let locale: String
    let hasTrip: Bool
    let soundMode: String
}

private struct ClientNotificationDeviceResponse: Decodable {
    let ok: Bool
    let ready: Bool?
    let soundMode: String?
}

private struct ClientNotificationFeedResponse: Decodable {
    let ok: Bool
    let notifications: [ClientSystemNotification]
}

private struct ClientNotificationReadRequest: Encodable {
    let installationID: String
}

private struct ClientNotificationReadResponse: Decodable {
    let ok: Bool
}

@MainActor
final class ClientNotificationCenter: ObservableObject {
    static let shared = ClientNotificationCenter()

    @Published private(set) var notifications: [ClientSystemNotification] = []
    @Published private var bookingReceipts: [ClientSystemNotification] = []
    @Published private var journeyEvents: [ClientSystemNotification] = []
    private var scopeBound = false
    private var scopeToken: String?
    private var scopedIDs = Set<String>()
    private var scopedProofs: [String: String] = [:]
    private(set) var scopeRevision = 0
    private var readReceiptIDs = Set(UserDefaults.standard.stringArray(forKey: "iumrah.booking.receipts.read.v1") ?? [])
    @Published private(set) var latest: ClientSystemNotification?
    @Published private(set) var lastError: String?
    @Published private(set) var dismissedHomeIDs: Set<String> = []
    @Published private(set) var pushProviderReady: Bool?
    @Published private(set) var registeredSoundMode: String?

    private struct RegistrationKey: Equatable {
        let scope: Int
        let device: String?
        let hasTrip: Bool
        let locale: String
        let sound: String
    }
    private var registering: RegistrationKey?
    private var registrationTask: Task<Void, Never>?
    private var registrationRevision = 0
    private let api = APIClient.shared
    private let installationKey = "iumrah.app.client-notification-installation.v1"
    private let cacheKey = "iumrah.app.client-notification-cache.v1"
    private let dismissedHomeKey = "iumrah.app.client-notification-dismissed-home.v1"
    private(set) lazy var installationID: String = resolvedInstallationID()

    private init() {
        // Legacy cache was installation-scoped and could outlive an account.
        // Never restore private notifications before current credentials are bound.
        UserDefaults.standard.removeObject(forKey: cacheKey)
        if let stored = UserDefaults.standard.array(forKey: dismissedHomeKey) as? [String] {
            dismissedHomeIDs = Set(stored)
        }
        latest = homeNotifications.first
    }

    func bindScope(accountToken: String?, sessions: [StoredBookingSession]) {
        let proofs = Dictionary(sessions.map { ($0.id, $0.accessToken) }, uniquingKeysWith: { _, last in last })
        let ids = Set(proofs.keys)
        if !scopeBound || scopeToken != accountToken {
            scopeRevision &+= 1
            notifications = []; journeyEvents = []; bookingReceipts = []; latest = nil
            scopeToken = accountToken; scopeBound = true
            registeredSoundMode = nil; pushProviderReady = nil; lastError = nil
        }
        if scopedProofs != proofs {
            scopeRevision &+= 1
            let changed = Set(scopedProofs.keys.filter { scopedProofs[$0] != proofs[$0] })
            notifications.removeAll { $0.destinationBookingID.map(changed.contains) ?? false }
            journeyEvents.removeAll { $0.destinationBookingID.map(changed.contains) ?? false }
            bookingReceipts.removeAll { $0.destinationBookingID.map(changed.contains) ?? false }
            scopedProofs = proofs; scopedIDs = ids
        }
        let retained = journeyEvents.filter { $0.destinationBookingID.map(ids.contains) ?? $0.id.hasPrefix("local-delivered:") }
        if retained != journeyEvents { journeyEvents = retained }
        if latest != homeNotifications.first { latest = homeNotifications.first }
    }

    var inboxNotifications: [ClientSystemNotification] {
        guard scopeBound else { return [] }
        let all = bookingReceipts + notifications + journeyEvents
        var seen = Set<String>()
        return all.sorted(by: notificationSort).filter { event in
            IumrahNotificationPolicy.visible(expires: event.expiresAt, booking: event.destinationBookingID, allowed: scopedIDs, now: .now, legacyCreatedAt: notifications.contains(where: { $0.id == event.id }) ? event.createdAt : nil) && seen.insert(event.id).inserted
        }
    }

    func mergeJourneyEvents(_ values: [ClientSystemNotification]) {
        let valid = values.filter { $0.destinationBookingID.map(scopedIDs.contains) ?? $0.id.hasPrefix("local-delivered:") }
        var merged = Dictionary(journeyEvents.map { ($0.id,$0) }, uniquingKeysWith: { first,_ in first })
        for var item in valid { item.isRead = readReceiptIDs.contains(item.id) || merged[item.id]?.isRead == true; merged[item.id] = item }
        let next = Array(merged.values.filter { IumrahNotificationPolicy.visible(expires: $0.expiresAt, booking: $0.destinationBookingID, allowed: scopedIDs, now: .now) }.sorted(by: notificationSort).prefix(240))
        if next != journeyEvents { journeyEvents = next }
        if latest != homeNotifications.first { latest = homeNotifications.first }
    }

    func observeFlight(_ flight: IumrahJourneyFlight, result: IumrahFlightDetailResult, bookingID: String) {
        guard scopedIDs.contains(bookingID), IumrahFlightIntelligencePolicy.isFresh(result), let number = flight.leg.verifiedNumber, let parts = IumrahPremiumFlightLeg.localParts(flight.leg.departure, code: flight.leg.origin) else { return }
        let key = [number.replacingOccurrences(of: " ", with: "").uppercased(),parts.day,flight.leg.origin.uppercased(),flight.leg.destination.uppercased(),parts.time].joined(separator: "|")
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        let now = Date()
        let values = result.history.compactMap { change -> ClientSystemNotification? in
            guard let (category,title) = IumrahNotificationPolicy.flightField(change.field), let observed = IumrahNotificationPolicy.date(change.observedAt), (-60...86400).contains(now.timeIntervalSince(observed)), change.previous != change.current else { return nil }
            let previous = change.field == "status" ? IumrahFlightIntelligencePolicy.status(change.previous) : change.previous
            let current = change.field == "status" ? IumrahFlightIntelligencePolicy.status(change.current) : change.current
            let timestamp = f.string(from: observed)
            return ClientSystemNotification(id: "journey-flight:" + bookingID + ":" + key + ":" + timestamp + ":" + change.field, title: title, body: number + " · " + previous + " → " + current, targetScope: "booking", destination: "flights", destinationBookingID: bookingID, createdBy: "iumrah", status: "published", matchedDevices: 0, pushSentCount: 0, pushFailedCount: 0, createdAt: timestamp, sentAt: nil, expiresAt: f.string(from: observed.addingTimeInterval(86400)), isRead: false, category: category.rawValue, urgent: IumrahNotificationPolicy.urgent(field: change.field, current: change.current, untilDeparture: flight.departureDate?.timeIntervalSince(now) ?? .infinity))
        }
        mergeJourneyEvents(values)
    }

    func markJourneyEventOpened(id: String, bookingID: String) {
        guard scopedIDs.contains(bookingID), id.hasPrefix("journey-flight:" + bookingID + ":"), id.count < 240 else { return }
        readReceiptIDs.insert(id)
        UserDefaults.standard.set(Array(readReceiptIDs.sorted().suffix(1000)), forKey: "iumrah.booking.receipts.read.v1")
        if let i = journeyEvents.firstIndex(where: { $0.id == id }) { journeyEvents[i].isRead = true }
        latest = homeNotifications.first
    }

    func observeDeliveredReminder(id: String, title: String, date: Date, category: IumrahNotificationCategory, bookingID: String?) {
        guard scopeBound, (0...86400).contains(Date().timeIntervalSince(date)), bookingID.map(scopedIDs.contains) ?? true else { return }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let event = ClientSystemNotification(id: "local-delivered:" + id, title: title, body: "Напоминание доставлено на это устройство.", targetScope: bookingID == nil ? "device" : "booking", destination: category == .prayer ? "prayer" : (bookingID == nil ? "home" : "route"), destinationBookingID: bookingID, createdBy: "iumrah", status: "published", matchedDevices: 0, pushSentCount: 0, pushFailedCount: 0, createdAt: f.string(from: date), sentAt: nil, expiresAt: f.string(from: date.addingTimeInterval(86400)), isRead: false, category: category.rawValue)
        mergeJourneyEvents([event])
    }

    func observeDocuments(_ response: IumrahCheckoutResponse, bookingID: String, accountToken: String?) {
        guard scopeBound, scopeToken == accountToken, scopedIDs.contains(bookingID), response.ok else { return }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let values = response.documents.compactMap { doc -> ClientSystemNotification? in
            guard !doc.id.isEmpty, IumrahWalletPolicy.isPublished(doc.publicationStatus), AppConfig.apiURL(doc.url) != nil,
                  let date = IumrahNotificationPolicy.date(doc.createdAt), (0...30*86400).contains(Date().timeIntervalSince(date)) else { return nil }
            let kind = IumrahWalletKind(server: doc.documentKind)
            let id = "local-journey-document:" + bookingID + ":" + doc.id + ":" + doc.createdAt
            return ClientSystemNotification(id: id, title: "Опубликован документ", body: kind.title, targetScope: "booking", destination: "documents", destinationBookingID: bookingID, createdBy: "iumrah", status: "published", matchedDevices: 0, pushSentCount: 0, pushFailedCount: 0, createdAt: doc.createdAt, sentAt: nil, expiresAt: f.string(from: date.addingTimeInterval(30*86400)), isRead: false, category: "documents")
        }
        let ids = Set(values.map(\.id))
        journeyEvents.removeAll { $0.destinationBookingID == bookingID && $0.id.hasPrefix("local-journey-document:") && !ids.contains($0.id) }
        mergeJourneyEvents(values)
    }

    func syncBookingReceipts(_ sessions: [StoredBookingSession], language: AppSettingsStore.Language) {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fallback = ISO8601DateFormatter()
        let next = sessions.filter { scopedIDs.contains($0.id) }.compactMap { session -> ClientSystemNotification? in
            guard session.hasServerIdentity, !session.accessToken.isEmpty || session.displayPilgrimID != nil else { return nil }
            let id = "local-booking-created:" + session.id
            let raw = session.booking.createdAt
            guard let created = formatter.date(from: raw) ?? fallback.date(from: raw), Date().timeIntervalSince(created) < 30 * 86400 else { return nil }
            let title = IumrahFlightCopy.text(language, "Бронирование создано", "Booking created", "Bron yaratildi", "Брон яратилди") + " " + session.displayBookingNumber
            let body = IumrahFlightCopy.text(language, "Ваше путешествие сохранено. Откройте бронирование, чтобы узнать актуальный статус.", "Your trip is saved. Open your booking for its current status.", "Safaringiz saqlandi. Bron holatini ko‘rish uchun uni oching.", "Сафарингиз сақланди. Брон ҳолатини кўриш учун уни очинг.")
            return ClientSystemNotification(id: id, title: title, body: body, targetScope: "booking", destination: "booking", destinationBookingID: session.id, createdBy: "iumrah", status: "published", matchedDevices: 0, pushSentCount: 0, pushFailedCount: 0, createdAt: raw, sentAt: raw, expiresAt: fallback.string(from: created.addingTimeInterval(30 * 86400)), isRead: readReceiptIDs.contains(id))
        }.sorted(by: notificationSort)
        let transitions = sessions.filter { scopedIDs.contains($0.id) }.flatMap { session in
            session.orderedStatusHistory.compactMap { entry -> ClientSystemNotification? in
                guard let old = entry.oldStatus, IumrahNotificationPolicy.status(old)?.title != IumrahNotificationPolicy.status(entry.newStatus)?.title, let (category, title) = IumrahNotificationPolicy.status(entry.newStatus), let date = IumrahNotificationPolicy.date(entry.createdAt), (0...30*86400).contains(Date().timeIntervalSince(date)) else { return nil }
                let id = "local-journey-status:" + session.id + ":" + entry.createdAt + ":" + entry.newStatus
                return ClientSystemNotification(id: id, title: title, body: "Бронирование №" + session.displayBookingNumber, targetScope: "booking", destination: category == .documents ? "documents" : "booking", destinationBookingID: session.id, createdBy: "iumrah", status: "published", matchedDevices: 0, pushSentCount: 0, pushFailedCount: 0, createdAt: entry.createdAt, sentAt: nil, expiresAt: fallback.string(from: date.addingTimeInterval(30*86400)), isRead: readReceiptIDs.contains(id), category: category.rawValue)
            }
        }
        mergeJourneyEvents(transitions)
        if bookingReceipts != next { bookingReceipts = next; latest = homeNotifications.first }
    }

    var homeNotifications: [ClientSystemNotification] {
        inboxNotifications.filter { !dismissedHomeIDs.contains($0.id) && IumrahJourneyNotificationPreferences.shared.enabled($0.eventCategory) }
    }

    var unreadCount: Int {
        inboxNotifications.filter { !$0.isRead }.count
    }

    func sync(deviceToken: String?, accountToken: String?, hasTrip: Bool, locale: String) async {
        guard scopeBound, scopeToken == accountToken else { return }
        let key = RegistrationKey(scope: scopeRevision, device: normalizedToken(deviceToken),
                                  hasTrip: hasTrip, locale: locale, sound: IumrahNotificationSound.mode)
        if registering == key, let running = registrationTask {
            await running.value
            return
        }
        registering = key
        registrationRevision &+= 1
        let revision = registrationRevision
        let previous = registrationTask
        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, self.registrationRevision == revision, self.scopeRevision == key.scope else { return }
            await self.performSync(deviceToken: deviceToken, accountToken: accountToken, hasTrip: hasTrip, locale: locale, revision: revision)
        }
        registrationTask = task
        await task.value
        if registrationRevision == revision {
            registrationTask = nil
            registering = nil
        }
    }

    private func performSync(deviceToken: String?, accountToken: String?, hasTrip: Bool, locale: String, revision: Int) async {
        guard scopeBound, scopeToken == accountToken else { return }
        let scope = scopeRevision
        let headers = authorizationHeaders(accountToken)
        let request = ClientNotificationDeviceRegistration(
            installationID: installationID,
            deviceToken: normalizedToken(deviceToken),
            environment: "production",
            appBundleID: AppIdentity.runtimeBundleID,
            locale: locale,
            hasTrip: hasTrip,
            soundMode: IumrahNotificationSound.mode
        )

        registeredSoundMode = nil
        var lastRegistrationError: Error?
        for attempt in 0..<3 {
            guard registrationRevision == revision, scopeRevision == scope else { return }
            do {
                let response: ClientNotificationDeviceResponse = try await api.post(
                    "/api/catalog/hotels/client/notifications/devices",
                    body: request,
                    headers: headers
                )
                guard registrationRevision == revision, scopeRevision == scope else { return }
                guard response.ok else { throw APIError.invalidResponse }
                pushProviderReady = response.ready
                registeredSoundMode = request.deviceToken == nil ? nil : response.soundMode
                await refresh(accountToken: accountToken, expectedRevision: revision)
                guard registrationRevision == revision, scopeRevision == scope else { return }
                return
            } catch {
                lastRegistrationError = error
                if attempt < 2 {
                    try? await Task.sleep(nanoseconds: UInt64(650_000_000 * (attempt + 1)))
                }
            }
        }

        if registrationRevision == revision, scopeRevision == scope { lastError = lastRegistrationError?.localizedDescription }
    }

    func testPush(accountToken: String) async throws -> String {
        struct Body: Encodable { let installationID: String }
        struct Result: Decodable { let ok: Bool; let sent: Int; let errors: [String]? }
        let result: Result = try await api.post("/api/catalog/hotels/client/notifications/test", body: Body(installationID: installationID), headers: authorizationHeaders(accountToken), timeoutInterval: 25)
        return result.sent == 1 ? "APNs accepted · 1" : (result.errors?.joined(separator: ", ") ?? "APNs: 0")
    }

    func refresh(accountToken: String?, expectedRevision: Int? = nil) async {
        guard scopeBound, scopeToken == accountToken else { return }
        let scope = scopeRevision
        do {
            let response: ClientNotificationFeedResponse = try await api.get(
                "/api/catalog/hotels/client/notifications/feed",
                query: [URLQueryItem(name: "installationID", value: installationID)],
                headers: authorizationHeaders(accountToken)
            )
            guard scopeRevision == scope, expectedRevision == nil || expectedRevision == registrationRevision else { return }
            let next = response.notifications.sorted(by: notificationSort)
            if notifications != next {
                notifications = next
                let first = homeNotifications.first
                if latest != first { latest = first }
                persistCache()
            }
            if lastError != nil { lastError = nil }
        } catch {
            guard scopeRevision == scope, expectedRevision == nil || expectedRevision == registrationRevision else { return }
            lastError = error.localizedDescription
        }
    }

    func markOpened(_ notification: ClientSystemNotification, accountToken: String?) async {
        guard scopeBound, scopeToken == accountToken, inboxNotifications.contains(where: { $0.id == notification.id }) else { return }
        if notification.id.hasPrefix("local-booking-created:") || notification.id.hasPrefix("local-journey-status:") || notification.id.hasPrefix("journey-flight:") || notification.id.hasPrefix("local-journey-document:") || notification.id.hasPrefix("local-delivered:") {
            readReceiptIDs.insert(notification.id)
            UserDefaults.standard.set(Array(readReceiptIDs.sorted().suffix(1000)), forKey: "iumrah.booking.receipts.read.v1")
            if let index = bookingReceipts.firstIndex(where: { $0.id == notification.id }) { bookingReceipts[index].isRead = true }
            if let index = journeyEvents.firstIndex(where: { $0.id == notification.id }) { journeyEvents[index].isRead = true }
            latest = homeNotifications.first
            return
        }
        if let index = notifications.firstIndex(where: { $0.id == notification.id }) {
            notifications[index].isRead = true
            notifications.sort(by: notificationSort)
            latest = homeNotifications.first
            persistCache()
        }
        let headers = authorizationHeaders(accountToken)
        let _: ClientNotificationReadResponse? = try? await api.post(
            "/api/catalog/hotels/client/notifications/feed/\(notification.id)/read",
            body: ClientNotificationReadRequest(installationID: installationID),
            headers: headers
        )
    }

    func dismissFromHome(_ notification: ClientSystemNotification) {
        dismissedHomeIDs.insert(notification.id)
        persistDismissedHomeIDs()
        latest = homeNotifications.first
    }

    func restoreToHome(_ notification: ClientSystemNotification) {
        dismissedHomeIDs.remove(notification.id)
        persistDismissedHomeIDs()
        latest = homeNotifications.first
    }

    func isDismissedFromHome(_ notification: ClientSystemNotification) -> Bool {
        dismissedHomeIDs.contains(notification.id)
    }

    func notification(id: String) -> ClientSystemNotification? {
        inboxNotifications.first { $0.id == id }
    }

    private func normalizedToken(_ token: String?) -> String? {
        let value = token?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value.lowercased()
    }

    private func authorizationHeaders(_ token: String?) -> [String: String] {
        let value = token?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? [:] : ["Authorization": "Bearer \(value)"]
    }

    private func resolvedInstallationID() -> String {
        if let existing = UserDefaults.standard.string(forKey: installationKey), existing.count >= 16 {
            return existing
        }
        let value = UUID().uuidString.lowercased()
        UserDefaults.standard.set(value, forKey: installationKey)
        return value
    }

    private func persistCache() {
        // The server journal is authoritative; private feed is memory-only.
        UserDefaults.standard.removeObject(forKey: cacheKey)
    }

    private func persistDismissedHomeIDs() {
        UserDefaults.standard.set(Array(dismissedHomeIDs), forKey: dismissedHomeKey)
    }

    private func notificationSort(_ lhs: ClientSystemNotification, _ rhs: ClientSystemNotification) -> Bool {
        if lhs.isRead != rhs.isRead { return !lhs.isRead }
        if !lhs.isRead, (lhs.urgent == true) != (rhs.urgent == true) { return lhs.urgent == true }
        let leftDate = lhs.sentAt ?? lhs.createdAt
        let rightDate = rhs.sentAt ?? rhs.createdAt
        if leftDate != rightDate { return leftDate > rightDate }
        return lhs.id > rhs.id
    }
}
