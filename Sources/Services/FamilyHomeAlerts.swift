import Foundation
import Combine
import CryptoKit
import UserNotifications

/// Local, opt-in notifications. Neither notification text nor its userInfo
/// contains a person's name, a trip link, a location, a time or the event kind.
@MainActor final class FamilyHomeAlerts: ObservableObject {
    static let shared = FamilyHomeAlerts()
    private let prefix = "iumrah.family04."
    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    @Published private(set) var pending: String?
    @Published private(set) var denied = false
    @Published private(set) var requesting = false
    @Published private(set) var subscriptions = Set<String>()
    @Published private var read = Set<String>()
    private var seen = Set<String>()
    private var previous: FamilyAlertPlan?
    private var languageKey: String?
    private var work: Task<Void, Never>?
    private var generation = 0

    private init() {
        subscriptions = Set(defaults.stringArray(forKey: prefix + "preferences") ?? [])
        read = Set(defaults.stringArray(forKey: prefix + "read") ?? [])
        seen = Set(defaults.stringArray(forKey: prefix + "seen") ?? [])
    }

    private func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private func key(_ id: String, _ category: FamilyAlertCategory) -> String {
        digest(category.rawValue + "/" + id)
    }
    private func identifier(_ event: FamilyHomeEvent) -> String { prefix + digest(event.id) }
    func enabled(_ id: String, _ category: FamilyAlertCategory) -> Bool {
        subscriptions.contains(key(id, category))
    }

    func checkAuthorization() async {
        let status = await center.notificationSettings().authorizationStatus
        denied = status == .denied
    }

    func set(_ value: Bool, for id: String, category: FamilyAlertCategory, in snapshot: FamilyHomeSnapshot) async {
        guard !requesting, let person = snapshot.person(id: id), category.permits(person.item) else { return }
        let token = key(id, category)
        if value {
            requesting = true
            defer { requesting = false }
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    denied = true
                    return
                }
            } catch { denied = true; return }
            guard !Task.isCancelled else { return }
            denied = false
            // Enabling a category must not replay old updates as new alerts.
            remember((snapshot.help + snapshot.recent).map(identifier))
            subscriptions.insert(token)
        } else {
            subscriptions.remove(token)
        }
        defaults.set(Array(subscriptions), forKey: prefix + "preferences")
        previous = nil
    }

    private func plan(_ snapshot: FamilyHomeSnapshot) -> FamilyAlertPlan {
        FamilyAlertPlan.make(snapshot, subscribed: enabled)
    }

    func open(_ identifier: String) {
        guard identifier.hasPrefix(prefix), identifier.count == prefix.count + 64 else { return }
        pending = identifier
    }
    func consume(_ identifier: String) {
        guard pending == identifier else { return }
        markRead([identifier])
        pending = nil
    }
    func resolve(_ id: String, in snapshot: FamilyHomeSnapshot) -> FamilyHomeEvent? {
        plan(snapshot).all.first { identifier($0) == id }
    }

    func unread(in snapshot: FamilyHomeSnapshot) -> Int {
        (snapshot.help + snapshot.recent).filter { $0.notificationAllowed && !read.contains(identifier($0)) }.count
    }
    func readInbox(_ snapshot: FamilyHomeSnapshot) {
        markRead((snapshot.help + snapshot.recent).filter(\.notificationAllowed).map(identifier))
    }
    private func markRead(_ ids: [String]) {
        let fresh = Set(ids)
        guard !fresh.isSubset(of: read) else { return }
        read = read.count > 512 ? fresh : read.union(fresh)
        defaults.set(Array(read), forKey: prefix + "read")
    }
    private func remember(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        seen = seen.count > 512 ? Set(ids) : seen.union(ids)
        defaults.set(Array(seen), forKey: prefix + "seen")
    }

    func retryDelivery() {
        // The user may have changed notification authorization in Settings.
        previous = nil
    }

    func cancel() {
        previous = nil
        apply(.init(reminders: [], updates: []), text: "")
    }

    func reconcile(_ snapshot: FamilyHomeSnapshot, language: AppSettingsStore.Language) {
        let current = plan(snapshot)
        guard previous != current || languageKey != language.localeIdentifier else { return }
        previous = current
        languageKey = language.localeIdentifier
        apply(current, text: FamilyObserverCopy(language: language).alertBody)
    }

    private func apply(_ plan: FamilyAlertPlan, text: String) {
        generation &+= 1
        let version = generation
        // Serialize OS writes so that a revoke always runs after any older add.
        let tail = work
        work = Task { [weak self] in
            await tail?.value
            guard let self, version == self.generation else { return }
            await self.replace(plan, text: text, version: version)
            if version == self.generation { self.work = nil }
        }
    }

    private func replace(_ plan: FamilyAlertPlan, text: String, version: Int) async {
        let queued = await center.pendingNotificationRequests()
        let displayed = await center.deliveredNotifications()
        guard version == generation else { return }
        let scheduled = plan.scheduled(at: .now)
        let desired = Set(scheduled.map { identifier($0.event) })
        let visible = Set(plan.all.map(identifier))
        let outstanding = queued.filter { $0.identifier.hasPrefix(prefix) }
        let outdated = outstanding.filter { !desired.contains($0.identifier) || $0.content.body != text }
        let retired = displayed.map(\.request.identifier).filter { $0.hasPrefix(prefix) && !visible.contains($0) }
        if !outdated.isEmpty { center.removePendingNotificationRequests(withIdentifiers: outdated.map(\.identifier)) }
        if !retired.isEmpty { center.removeDeliveredNotifications(withIdentifiers: retired) }
        guard !text.isEmpty else { return }
        let kept = Set(outstanding.map(\.identifier)).subtracting(outdated.map(\.identifier))
        let content = UNMutableNotificationContent()
        content.title = "iumrah"
        content.body = text
        content.sound = .default
        for (event, fire) in scheduled {
            guard version == generation else { return }
            let id = identifier(event)
            guard !kept.contains(id), fire.timeIntervalSinceNow >= 1 else { continue }
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, fire.timeIntervalSinceNow), repeats: false)
            do { try await center.add(.init(identifier: id, content: content, trigger: trigger)) }
            catch { previous = nil }
        }
        for event in plan.updates {
            guard version == generation else { return }
            let id = identifier(event)
            guard !seen.contains(id), event.at.timeIntervalSinceNow >= -86400 else { continue }
            do {
                try await center.add(.init(identifier: id, content: content, trigger: nil))
                remember([id])
            } catch { previous = nil }
        }
    }
}
