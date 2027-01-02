import Foundation
import Combine
import CryptoKit
import UserNotifications

/// Process-wide, including cold launch before the first scene exists.
/// The server is the only authority that can resolve a receipt to a room.
@MainActor
final class TogetherAlerts: ObservableObject {
    static let shared = TogetherAlerts()
    @Published private(set) var enabled = false
    @Published private(set) var status: Status = .idle
    @Published private(set) var receipt: TogetherAlertReceipt?
    @Published private(set) var refresh = 0
    @Published private(set) var preference = 0
    @Published var expired = false
    enum Status { case idle, pending, active, failure }
    private var inbox = TogetherAlertInbox()
    private var ledger: TogetherAlertLedger?
    private var last: Subscription?
    private var url: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?.appendingPathComponent(".family-alerts-v8")
    }

    private struct Subscription: Equatable {
        let device, locale, scope, session: String
        let validUntil: Date
        func current(device: String, locale: String, scope: String, session: String) -> Bool {
            validUntil > .now && self.device == device && self.locale == locale &&
            self.scope == scope && self.session == session
        }
    }

    private init() {
        if let url { ledger = try? TogetherAlertLedger.load(url) }
        enabled = ledger?.subscriber != nil
    }

    static func fingerprint(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func receive(_ payload: [AnyHashable: Any], opened: Bool) -> Bool {
        guard let input = TogetherAlertReceipt(payload) else { return false }
        if opened {
            guard inbox.open(input) else { return false }
            expired = false
            receipt = input
        } else {
            guard enabled else { return false }
            refresh &+= 1
        }
        return true
    }

    func finish(_ item: TogetherAlertReceipt, invalid: Bool = false) {
        guard receipt == item else { return }
        inbox.clear(item)
        receipt = nil
        expired = invalid
    }

    private func save(_ value: TogetherAlertLedger) throws {
        guard let url else { throw FamilyAccessError.unavailable }
        try value.persist(url)
        ledger = value
    }

    private func restore() throws {
        guard ledger == nil, let url else { return }
        ledger = try TogetherAlertLedger.load(url)
        enabled = ledger?.subscriber != nil
    }

    func change(_ allow: Bool, for store: TogetherStore) {
        do {
            try restore()
            if allow {
                guard store.room != nil, let scope = store.alertContext?.scope else { return }
                var value = try ledger ?? TogetherAlertLedger(installation: FamilyAccessRandom.secret())
                value.optIn(scope)
                try save(value)
                enabled = true
                status = .pending
                Task { await PushNotificationManager.shared.ensureAuthorizationForClientNotifications() }
            } else {
                try revoke()
            }
            last = nil
            preference &+= 1
        } catch { status = .failure }
    }

    private func revoke() throws {
        if var value = ledger, value.subscriber != nil {
            value.optOut()
            try save(value)
        }
        if let receipt { finish(receipt) }
        enabled = false
        status = ledger?.revoking == true ? .pending : .idle
        last = nil
        Task {
            let center = UNUserNotificationCenter.current()
            let items = await center.deliveredNotifications()
            let ids = items.compactMap {
                TogetherAlertReceipt.matches($0.request.content.userInfo) ? $0.request.identifier : nil
            }
            if !ids.isEmpty { center.removeDeliveredNotifications(withIdentifiers: ids) }
        }
    }

    /// Called by the scene task, including offline logout. Store a revocation
    /// before attempting network I/O. A higher revision beats any delayed POST.
    func synchronize(_ store: TogetherStore, connected: Bool, locale: String) async {
        let push = PushNotificationManager.shared
        var failures = 0
        while !Task.isCancelled {
            do {
                try restore()
                if enabled {
                    // A keychain read error must not be interpreted as logout.
                    guard let context = store.alertContext else { return }
                    if ledger?.subscriber != context.scope || store.confirmedEmpty ||
                        (push.authorizationChecked && push.authorizationStatus == .denied) {
                        try revoke()
                    }
                }
                guard var value = ledger, enabled || value.revoking else { return }
                guard connected else { status = .pending; return }
                let serial = try value.issue()
                let command: TogetherCommand
                let credentials: TogetherService.Credentials
                var subscription: Subscription?
                if value.revoking {
                    command = .init(op: "push", enabled: false, installation: value.installation, revision: serial)
                    credentials = .init(token: nil, guest: nil)
                } else {
                    guard let context = store.alertContext, context.scope == value.subscriber,
                          !store.rooms.isEmpty else { return }
                    guard push.isAuthorized, let device = push.deviceToken else {
                        status = push.lastError == nil ? .pending : .failure
                        return
                    }
                    let session = Self.fingerprint(context.auth.token ?? context.auth.guest ?? "")
                    if last?.current(device: device, locale: locale, scope: context.scope, session: session) == true {
                        status = .active
                        return
                    }
                    credentials = context.auth
                    subscription = Subscription(device: device, locale: locale, scope: context.scope, session: session,
                                                validUntil: Date.now.addingTimeInterval(6 * 3600))
                    command = .init(op: "push", enabled: true, installation: value.installation, revision: serial,
                                    token: device, environment: Self.environment, locale: locale)
                }
                try save(value)
                status = .pending
                _ = try await TogetherService.send(command, credentials: credentials)
                guard !Task.isCancelled, ledger == value else { return }
                if value.revoking {
                    value.acknowledge(serial)
                    try save(value)
                    status = .idle
                } else if store.alertContext?.auth == credentials {
                    last = subscription
                    status = .active
                }
                return
            } catch is CancellationError { return }
            catch {
                if Task.isCancelled { return }
                status = .failure
                let code = FamilyAccessError.sanitized(error).code
                if ["SESSION_INVALID", "ACCESS_DENIED", "INVALID_REQUEST"].contains(code) { return }
                failures += 1
                do { try await Task.sleep(for: .seconds(TogetherCadence.retry(failures))) }
                catch { return }
            }
        }
    }

    private static var environment: String {
        #if DEBUG
        return "development"
        #else
        return "production"
        #endif
    }
}
