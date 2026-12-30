import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@main
struct UnifiedBackendRoutingSmoke {
    static let host = "iumrah-backend.helloiumrah.workers.dev"
    static let origin = "https://" + host

    // Local snapshot of the iOS API contract. A route can require credentials
    // or an unavailable provider. These checks only construct requests.
    static let routes = """
    GET /api/airports
    POST /api/bookings
    GET /api/bookings/{id}
    GET /api/catalog/hotels
    POST /api/catalog/hotels/client/account/link-booking
    POST /api/catalog/hotels/client/account/logout
    DELETE /api/catalog/hotels/client/account/profile
    PUT /api/catalog/hotels/client/account/profile
    GET /api/catalog/hotels/client/account/session
    DELETE /api/catalog/hotels/client/bookings/{id}
    POST /api/catalog/hotels/client/bookings/{id}/cancel-request
    GET /api/catalog/hotels/client/bookings/{id}/refund-preview
    POST /api/catalog/hotels/client/chats/{id}/attachments
    GET /api/catalog/hotels/client/chats/{id}/messages
    POST /api/catalog/hotels/client/chats/{id}/messages
    POST /api/catalog/hotels/client/chats/{id}/read
    POST /api/catalog/hotels/client/notifications/devices
    GET /api/catalog/hotels/client/notifications/feed
    POST /api/catalog/hotels/client/notifications/feed/{id}/read
    POST /api/catalog/hotels/client/notifications/test
    POST /api/catalog/hotels/client/push/devices
    GET /api/catalog/hotels/client/trips
    GET /api/catalog/hotels/client/trips/{id}
    GET /api/catalog/hotels/client/trips/{id}/checkout
    POST /api/catalog/hotels/client/trips/{id}/feedback
    GET /api/catalog/hotels/client/trips/{id}/itinerary
    POST /api/catalog/hotels/client/trips/{id}/receipt
    GET /api/catalog/hotels/client/trips/{id}/security
    PUT /api/catalog/hotels/client/trips/{id}/security
    POST /api/catalog/hotels/client/trips/{id}/security/passport
    POST /api/catalog/hotels/client/trips/{id}/sync
    PUT /api/catalog/hotels/client/trips/{id}/travelers/{position}
    POST /api/catalog/hotels/client/trips/{id}/travelers/{position}/passport
    POST /api/catalog/hotels/intelligence/events
    GET /api/catalog/hotels/team
    GET /api/catalog/hotels/{id}
    GET /api/catalog/ziyarats
    POST /api/offers/saved
    GET /api/offers/saved/{id}
    PATCH /api/offers/saved/{id}
    POST /api/offers/saved/{id}/booking
    GET /api/offers/saved/{id}/thread
    POST /api/offers/saved/{id}/thread
    POST /api/package/booking-contact/email/confirm
    POST /api/package/booking-contact/email/start
    POST /api/package/booking-contact/recover
    POST /api/package/booking-contact/sms/confirm
    POST /api/package/booking-contact/sms/start
    PATCH /api/package/booking/{id}
    PATCH /api/package/booking/{id}/contact
    PATCH /api/package/booking/{id}/customization
    GET /api/package/booking/{id}/itinerary
    DELETE /api/package/booking/{id}/share
    POST /api/package/booking/{id}/share
    POST /api/package/booking/{id}/verified-email
    POST /api/package/booking/{id}/verified-phone
    POST /api/package/care-requests
    POST /api/package/client/account/activate
    POST /api/package/client/account/activate/email/confirm
    POST /api/package/client/account/activate/email/start
    POST /api/package/client/account/activate/sms/confirm
    POST /api/package/client/account/activate/sms/start
    POST /api/package/client/account/apple/link
    POST /api/package/client/account/apple/sign-in
    POST /api/package/client/account/apple/unlink
    POST /api/package/client/account/booking-session
    POST /api/package/client/account/email/confirm
    POST /api/package/client/account/email/start
    POST /api/package/client/account/google/link
    POST /api/package/client/account/google/sign-in
    POST /api/package/client/account/google/unlink
    POST /api/package/client/account/login
    POST /api/package/client/account/login/email/confirm
    POST /api/package/client/account/login/email/start
    POST /api/package/client/account/login/sms/confirm
    POST /api/package/client/account/login/sms/start
    POST /api/package/client/account/password/recovery/confirm
    POST /api/package/client/account/password/recovery/start
    POST /api/package/client/account/phone/confirm
    POST /api/package/client/account/phone/start
    GET /api/package/client/account/phone/status
    GET /api/package/client/account/public-card
    POST /api/package/client/account/register/email/confirm
    POST /api/package/client/account/register/email/start
    POST /api/package/client/account/register/sms/confirm
    POST /api/package/client/account/register/sms/start
    GET /api/package/client/account/security
    POST /api/package/client/account/security/authorize/apple
    POST /api/package/client/account/security/authorize/google
    POST /api/package/client/account/security/authorize/password
    POST /api/package/client/account/security/claim-primary
    POST /api/package/client/account/security/password/change
    POST /api/package/client/account/security/phone/confirm
    POST /api/package/client/account/security/phone/start
    POST /api/package/client/account/security/recovery/confirm
    POST /api/package/client/account/security/recovery/start
    POST /api/package/client/account/security/register
    DELETE /api/package/client/account/security/sessions/{id}
    GET /api/package/client/account/wallet-pass
    POST /api/package/estimate
    GET /api/package/flights/data
    GET /api/package/flights/detail
    GET /api/package/flights/recommendations
    POST /api/package/flights/recommendations/resolve
    POST /api/package/flights/search
    GET /api/package/health
    GET /api/package/hotel/{id}/pricing-sources
    GET /api/package/hotel/{id}/room-categories
    GET /api/package/nuitee/hotel
    GET /api/package/nuitee/hotels
    POST /api/package/nuitee/rates
    GET /api/package/nuitee/reviews
    GET /api/package/primary-hotel
    POST /api/package/quote
    POST /api/package/quote/commit/{id}
    POST /api/package/smart/plan
    GET /api/package/storefront/flights
    GET /api/services/advisor/audio
    GET /api/services/advisor/translations
    GET /api/storefront/packages
    POST /api/storefront/packages
    POST /api/storefront/packages/snapshot
    GET /api/storefront/packages/{id}
    GET /api/telegram/link
    POST /api/telegram/link
    GET /api/services/prayer
    GET /api/services/weather
    GET /api/services/fx
    GET /api/services/advisor/audio/en/tawaf_1
    GET /api/catalog/hotels/client/trips/{id}/media/document-sample
    GET /api/catalog/hotels/client/trips/{id}/media/receipt-sample
    GET /api/catalog/hotels/client/trips/{id}/media/payment-qr
    """

    static func main() throws {
        let headers = ["Authorization": "Bearer local-test", "X-Booking-Token": "local-proof"]
        let entries = routes.split(separator: "\n")
        for entry in entries {
            let pair = entry.split(separator: " ")
            precondition(pair.count == 2)
            let method = String(pair[0])
            let path = String(pair[1])
                .replacingOccurrences(of: "{id}", with: "IUM-2026-A23B45C")
                .replacingOccurrences(of: "{position}", with: "2")
            precondition(!path.contains("{") && !path.contains("}"))
            let request = try APITransport.request(path, method: method, headers: headers)
            precondition(request.httpMethod == method && request.url?.absoluteString == origin + path, path)
            precondition(AppConfig.isAllowedAPIOrigin(request.url!))
            precondition(request.value(forHTTPHeaderField: "X-Iumrah-Client") == "ios-rust-2.1", path)
            for (key, value) in headers {
                precondition(request.value(forHTTPHeaderField: key) == value)
            }
        }

        // Imported trips may contain absolute, already signed attachment URLs.
        let signed = "/api/catalog/hotels/client/media/A%2Fb?key=x%2By%3D%3D&tag=a%20b&tag=%2f&empty="
        let legacy = [
            "iumrah.app", "www.iumrah.app", "iumrah.uz", "www.iumrah.uz",
            "iumrahproject.com", "www.iumrahproject.com", "iumrah.us", "www.iumrah.us",
            "iumrah-package-api.helloiumrah.workers.dev", "iumrah-flight-hub.helloiumrah.workers.dev"
        ]
        for old in legacy {
            let imported = "https://" + old + signed
            precondition(!AppConfig.isAllowedAPIOrigin(URL(string: imported)!))
            precondition(AppConfig.absoluteURL(imported)?.absoluteString == origin + signed)
            let request = try APITransport.request(imported, method: "GET", headers: headers)
            precondition(request.url?.absoluteString == origin + signed)
            precondition(request.value(forHTTPHeaderField: "X-Iumrah-Client") == "ios-rust-2.1")
            let query = AppConfig.apiURL(imported, query: [.init(name: "extra", value: "x+y")])
            precondition(query?.absoluteString == origin + signed + "&extra=x%2By")
        }
        precondition(AppConfig.apiURL("api/package/flights/search")?.host == host)
        precondition(AppConfig.publicWebBaseURL.host == "iumrah.app")
        precondition(AppConfig.absoluteURL("https://www.booking.com/photo.jpg")?.host == "www.booking.com")
        let invalid = [
            "https://external.invalid/api/secret", "//external.invalid/api/secret",
            "http://iumrah.app/api/secret", "https://iumrah.app:8443/api/secret",
            "https://u@iumrah.app/api/secret", "/api/../id/1", "/api/%2e%2e/id/1",
            "/id/1", "https://iumrah.app.external.invalid/api/secret", "/api/secret#fragment",
            "https://" + host + "@external.invalid/api/secret", "https://" + host + ":444/api/secret"
        ]
        for raw in invalid {
            precondition(AppConfig.apiURL(raw) == nil, raw)
            let request = try? APITransport.request(raw, method: "GET", headers: headers)
            precondition(request == nil, raw)
        }
        try checkInitialRequests()
        try checkRedirects(headers)
        print("PASS • \(entries.count) API routes, client marker, signed links and redirect isolation")
    }

    private static func checkInitialRequests() throws {
        let header = "X-Iumrah-Client"
        let spoof = try APITransport.request("/api/bookings", method: "POST",
                                             headers: ["x-iumrah-client": "wrong"])
        precondition(spoof.value(forHTTPHeaderField: header) == "ios-rust-2.1")
        for path in ["/api/package/flights/search", "/api/catalog/hotels/intelligence/events",
                     "/api/services/advisor/audio", "/api/services/advisor/translations",
                     "/api/catalog/hotels/images/1?signature=test%2Bcase"] {
            var direct = URLRequest(url: URL(string: origin + path)!)
            direct.httpBody = Data([0, 1, 255])
            direct.httpMethod = "POST"
            precondition(IumrahClientRouting.prepare(&direct) != nil)
            precondition(direct.value(forHTTPHeaderField: header) == "ios-rust-2.1")
            precondition(direct.httpBody == Data([0, 1, 255]) && direct.httpMethod == "POST")
            precondition(direct.url?.absoluteString == origin + path)
        }
        for raw in ["https://api.aladhan.com/v1/timings", "https://api.met.no/weatherapi",
                    "https://cdn.example.org/api/img", "https://iumrah.app/api/bookings",
                    "https://" + host + ".example.org/api/path", "https://user@" + host + "/api/path",
                    "http://" + host + "/api/path", origin + ":8443/api/path", origin + "/",
                    origin + "/api/%2e%2e/public", origin + "/api/path#fragment"] {
            var direct = URLRequest(url: URL(string: raw)!)
            direct.setValue("image/jpeg", forHTTPHeaderField: "Accept")
            let original = direct
            precondition(IumrahClientRouting.prepare(&direct) == nil, raw)
            precondition(direct.allHTTPHeaderFields == original.allHTTPHeaderFields, raw)
            precondition(direct.url == original.url, raw)
            direct.setValue("ios-rust-2.1", forHTTPHeaderField: header)
            precondition(IumrahClientRouting.prepare(&direct) == nil, raw)
            precondition(direct.value(forHTTPHeaderField: header) == nil, raw)
        }
    }

    private static func checkRedirects(_ headers: [String: String]) throws {
        // Call the production delegate directly. No task is ever resumed.
        let delegate = IumrahAPIOriginDelegate()
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let request = try APITransport.request("/api/bookings", method: "GET", headers: headers)
        let task = session.dataTask(with: request)
        let response = HTTPURLResponse(url: request.url!, statusCode: 307, httpVersion: nil, headerFields: nil)!
        let targets = [origin, "https://iumrah.app", "https://external.invalid", "http://" + host, origin + ":8443"]
        for target in targets {
            var next = request
            next.url = URL(string: target + "/api/bookings")
            var called = false
            delegate.urlSession(session, task: task, willPerformHTTPRedirection: response, newRequest: next) { result in
                precondition((result != nil) == (target == origin))
                precondition(result?.value(forHTTPHeaderField: "X-Iumrah-Client") == nil)
                if let result {
                    precondition(result.value(forHTTPHeaderField: "Authorization") == headers["Authorization"])
                }
                called = true
            }
            precondition(called)
        }
    }
}
