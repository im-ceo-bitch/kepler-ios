import Foundation
import Observation

/// Only public support channels are shared. No visitor details or credentials
/// belong to the directory. Failed reads retain the previous contact methods.
@MainActor
@Observable
final class IumrahCareContacts {
    struct Channels {
        let phone: String
        let telegram: String
        let whatsApp: String
    }

    let phoneURL: URL?
    private(set) var consultantURL: URL?
    private(set) var telegramURL: URL?
    private(set) var whatsAppURL: URL?
    private(set) var failed = false

    private static let telegramKey = "iumrah.care.cachedTelegram"
    private static let defaultTelegram = URL(string: "https://t.me/saudiclub966")
    private let defaults: UserDefaults
    private let fetch: @MainActor (Bool) async throws -> Channels?
    @ObservationIgnored private var inFlight: Task<Void, Never>?
    @ObservationIgnored private var attempted = false

    init(supportPhone: String, defaults: UserDefaults = .standard,
         fetch: @escaping @MainActor (Bool) async throws -> Channels?) {
        let direct = Self.telephone(supportPhone)
        self.phoneURL = direct
        self.consultantURL = direct
        self.telegramURL = Self.telegramLink(defaults.string(forKey: Self.telegramKey) ?? "") ?? Self.defaultTelegram
        self.defaults = defaults
        self.fetch = fetch
    }

    /// All screens await the same read, even if the initiating view disappears.
    /// After the first attempt only a gesture or an explicit retry starts a read.
    func load(refresh: Bool = false) async {
        guard !Task.isCancelled else { return }
        if let inFlight {
            await inFlight.value
            return
        }
        guard refresh || !attempted else { return }
        attempted = true
        let task = Task { @MainActor in
            defer { self.inFlight = nil }
            do {
                guard let next = try await self.fetch(refresh) else {
                    self.failed = true
                    return
                }
                self.consultantURL = Self.telephone(next.phone) ?? self.phoneURL
                self.whatsAppURL = Self.whatsAppLink(next.whatsApp)
                self.telegramURL = Self.telegramLink(next.telegram) ?? Self.defaultTelegram
                self.defaults.set(self.telegramURL?.absoluteString, forKey: Self.telegramKey)
                self.failed = false
            } catch {
                self.failed = true
            }
        }
        inFlight = task
        await task.value
    }

    static func telephone(_ input: String) -> URL? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = value.hasPrefix("+") ? value.dropFirst() : value[...]
        guard body.allSatisfy({ ($0.isASCII && $0.isNumber) || "-() ".contains($0) }) else { return nil }
        let digits = body.filter { $0.isNumber }
        guard (7...15).contains(digits.count) else { return nil }
        return URL(string: "tel:" + (value.hasPrefix("+") ? "+" : "") + digits)
    }

    static func whatsAppLink(_ input: String) -> URL? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = webLink(value, hosts: ["wa.me", "whatsapp.com", "api.whatsapp.com", "chat.whatsapp.com"]) {
            return url
        }
        guard telephone(value) != nil else { return nil }
        let digits = value.filter { $0.isASCII && $0.isNumber }
        return URL(string: "https://wa.me/" + digits)
    }

    static func telegramLink(_ input: String) -> URL? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = webLink(value, hosts: ["t.me", "telegram.me"]) { return url }
        let name = value.trimmingCharacters(in: CharacterSet(charactersIn: "@/"))
        guard !name.isEmpty, name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }) else {
            return nil
        }
        return URL(string: "https://t.me/" + name)
    }

    private static func webLink(_ value: String, hosts: [String]) -> URL? {
        let address = value.contains("://") ? value : "https://" + value
        guard var link = URLComponents(string: address), let host = link.host?.lowercased(),
              ["http", "https"].contains(link.scheme?.lowercased() ?? ""),
              hosts.contains(where: { host == $0 || host == "www." + $0 }),
              link.user == nil, link.password == nil, link.port == nil, link.path.count > 1 else { return nil }
        link.scheme = "https"
        return link.url
    }
}
