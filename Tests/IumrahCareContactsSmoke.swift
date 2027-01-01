import Foundation

@main
struct IumrahCareContactsSmoke {
    @MainActor
    static func main() async {
        let domain = "care.contacts.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }

        var reads = 0
        var pending: CheckedContinuation<Void, Never>?
        var result: IumrahCareContacts.Channels? = .init(
            phone: "+1 (202) 555-0123", telegram: "@example_support", whatsApp: "1 202 555 0124"
        )
        var failure = false
        let contacts = IumrahCareContacts(supportPhone: "+12025550120", defaults: defaults) { refresh in
            reads += 1
            precondition(refresh == (reads > 1))
            if reads == 1 { await withCheckedContinuation { pending = $0 } }
            if failure { throw URLError(.notConnectedToInternet) }
            return result
        }
        precondition(contacts.consultantURL?.absoluteString == "tel:+12025550120")
        let first = Task { @MainActor in await contacts.load() }
        while pending == nil { await Task.yield() }
        first.cancel()
        Task { @MainActor in pending?.resume() }
        await contacts.load(refresh: true)
        await first.value
        for _ in 0..<20 { await contacts.load() }
        precondition(reads == 1 && !contacts.failed)
        precondition(contacts.consultantURL?.absoluteString == "tel:+12025550123")
        precondition(contacts.phoneURL?.absoluteString == "tel:+12025550120")
        precondition(contacts.telegramURL?.absoluteString == "https://t.me/example_support")
        precondition(contacts.whatsAppURL?.absoluteString == "https://wa.me/12025550124")

        failure = true
        await contacts.load(refresh: true)
        for _ in 0..<20 { await contacts.load() }
        precondition(reads == 2 && contacts.failed)
        precondition(contacts.telegramURL?.absoluteString == "https://t.me/example_support")
        precondition(contacts.consultantURL?.absoluteString == "tel:+12025550123")

        let offline = IumrahCareContacts(supportPhone: "+12025550120", defaults: defaults) { _ in nil }
        await offline.load()
        precondition(offline.failed && offline.telegramURL == contacts.telegramURL)
        precondition(offline.phoneURL == offline.consultantURL)
        failure = false
        result = .init(phone: "", telegram: "t.me/new_support", whatsApp: "https://example.org/contact")
        await contacts.load(refresh: true)
        precondition(reads == 3 && !contacts.failed && contacts.whatsAppURL == nil)
        precondition(contacts.telegramURL?.absoluteString == "https://t.me/new_support")
        precondition(contacts.consultantURL == contacts.phoneURL)
        print("PASS: Care contacts coalescing, tab returns, cancellation, offline fallback, retry and URL handling")
    }
}
