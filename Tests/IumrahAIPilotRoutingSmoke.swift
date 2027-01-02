import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Test seam for SecItemCopyMatching only. The pilot bundle guard, URL checks,
// grant validation, API transport and redirect delegate are production code.
final class IumrahAIStorage {
    let scope = UUID().uuidString
    var value: AIGrant?
    var locked = false
    var onRead: (() -> Void)?
    func load() throws -> AIGrant? {
        if locked { throw AIFailure("storage") }
        onRead?()
        return value
    }
}

@main
struct PilotRoutingSmoke {
    static func main() throws {
        let origin = "https://kepler-pilot.iumrah.app"
        let path = "/api/catalog/hotels"
        let header = "X-Iumrah-Pilot"
        let router = IumrahAIPilotRouting.shared
        let first = IumrahAIStorage()
        let second = IumrahAIStorage()
        let now = Int(Date().timeIntervalSince1970)
        func makeRequest() throws -> URLRequest {
            try APITransport.request(path, method: "GET", query: [.init(name: "city", value: "Makkah")],
                headers: ["x-iumrah-pilot": "invalid", "Authorization": "account", "x-booking-token": "booking"])
        }
        func expect(_ credential: String?) throws {
            let request = try makeRequest()
            precondition(request.url?.absoluteString == origin + path + "?city=Makkah")
            precondition(request.value(forHTTPHeaderField: "X-Iumrah-Client") == "ios-rust-2.1")
            precondition(request.value(forHTTPHeaderField: "Authorization") == "account")
            precondition(request.value(forHTTPHeaderField: "x-booking-token") == "booking")
            precondition(request.value(forHTTPHeaderField: header) == credential)
            if credential != nil {
                precondition(request.value(forHTTPHeaderField: "Cache-Control") == "no-store")
                precondition(!request.httpShouldHandleCookies)
            }
        }

        try expect(nil)
        router.select(first)
        try expect(nil)
        let a = String(repeating: "a", count: 43)
        let b = String(repeating: "b", count: 43)
        first.value = AIGrant(token: a, expiresAt: now + 300)
        try expect("Bearer " + a)
        first.value = AIGrant(token: b, expiresAt: now + 300)
        try expect("Bearer " + b)
        first.locked = true
        try expect(nil)
        first.locked = false
        first.value = AIGrant(token: a, expiresAt: now - 1)
        try expect(nil)
        first.value = AIGrant(token: a + "\n", expiresAt: now + 300)
        try expect(nil)
        first.value = nil
        try expect(nil)
        first.value = AIGrant(token: a, expiresAt: now + 300)
        first.onRead = { router.select(second) }
        try expect(nil)
        first.onRead = nil
        try expect(nil)
        router.select(nil)
        try expect(nil)
        router.select(first)
        try expect("Bearer " + a)

        for item in ["/api/bookings/guest", "/api/catalog/hotels/client/trips/guest",
                     "/api/catalog/hotels/sample", "/api/catalog/hotels/sample/images/cover"] {
            var request = URLRequest(url: URL(string: origin + item)!)
            request.setValue("example.invalid", forHTTPHeaderField: "Host")
            precondition(IumrahClientRouting.prepare(&request) != nil)
            precondition(request.value(forHTTPHeaderField: "Host") == nil)
            precondition(request.value(forHTTPHeaderField: header) == "Bearer " + a)
        }
        for target in ["https://kepler-pilot.iumrah.app.example.invalid/api/doc",
                       "https://ai-pilot.iumrah.app/v1/turn", "https://iumrah.app/api/doc",
                       "http://kepler-pilot.iumrah.app/api/doc", "https://x@kepler-pilot.iumrah.app/api/doc",
                       origin + ":8443/api/doc", origin + "/admin", origin + "/%61pi/doc",
                       origin + "/api/%2e%2e/doc", origin + "/api/doc#fragment"] {
            var request = try makeRequest()
            request.url = URL(string: target)!
            _ = IumrahClientRouting.prepare(&request)
            precondition(request.value(forHTTPHeaderField: header) == nil)
        }

        var original = try makeRequest()
        let delegate = IumrahClientRouting.prepare(&original)!
        let task = URLSession.shared.dataTask(with: original) // Never resumed.
        defer { task.cancel() }
        for target in [origin + "/api/doc", "https://example.invalid/api/doc"] {
            let response = HTTPURLResponse(url: original.url!, statusCode: 307, httpVersion: nil,
                                           headerFields: ["Location": target])!
            var redirected = original
            redirected.url = URL(string: target)!
            var rejected = false
            delegate.urlSession(.shared, task: task, willPerformHTTPRedirection: response,
                                newRequest: redirected) { rejected = $0 == nil }
            precondition(rejected)
        }
        print("PASS pilot routing • local transport and redirect policy only")
    }
}
