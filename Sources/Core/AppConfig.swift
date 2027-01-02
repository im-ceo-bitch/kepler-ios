import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum AppConfig {
    static let appName = "iumrah"
    // One first-party API origin. /api/package is a compatibility path, NOT a
    // separate Worker. The unified backend must implement these contracts.
    #if IUMRAH_AI_PILOT
    static let apiBaseURL: URL = {
        precondition(Bundle.main.bundleIdentifier == "com.iumrah.app.aipilot", "Use the isolated pilot target")
        return URL(string: "https://kepler-pilot.iumrah.app")!
    }()
    static let publicWebBaseURL = apiBaseURL
    #else
    static let apiBaseURL = URL(string: "https://iumrah-backend.helloiumrah.workers.dev")!
    static let publicWebBaseURL = URL(string: "https://iumrah.app")!
    #endif
    // All first-party API requests use the unified Worker.
    private static let legacyAPIHosts: Set<String> = [
        "iumrah.app", "www.iumrah.app", "iumrah.uz", "www.iumrah.uz",
        "iumrahproject.com", "www.iumrahproject.com", "iumrah.us", "www.iumrah.us",
        "iumrah-package-api.helloiumrah.workers.dev", "iumrah-flight-hub.helloiumrah.workers.dev"
    ]

    static let flightInventoryConfigured = true
    static let hotelPriceProviderTimeoutSeconds: Double = 17
    static let hotelPriceSearchHardTimeoutSeconds: Double = 46
    static let packageHealthPath = "/api/package/health"
    static let packageBookingPath = "/api/bookings"
    static let usesServerPrimaryHotelResolver = true
    static let usesLocalPrimaryHotelFallback = true

    /// Resolve first-party API requests on the single Worker. Preserve the
    /// percent-encoded path and query, including signed attachment parameters.
    /// Never attach client credentials to an arbitrary host supplied by a response.
    static func apiURL(_ rawValue: String, query: [URLQueryItem] = []) -> URL? {
        guard !rawValue.isEmpty, !rawValue.hasPrefix("//"), !rawValue.contains("\\"),
              var parts = URLComponents(string: rawValue), parts.user == nil, parts.password == nil,
              parts.fragment == nil else { return nil }
        if let host = parts.host?.lowercased() {
            guard parts.scheme?.lowercased() == "https", parts.port == nil || parts.port == 443,
                  host == apiBaseURL.host || legacyAPIHosts.contains(host) else { return nil }
        } else if parts.scheme != nil || parts.port != nil {
            return nil
        }
        var path = parts.percentEncodedPath
        if !path.hasPrefix("/") { path = "/" + path }
        // No dot-segment escape from the API namespace.
        let decoded = path.removingPercentEncoding ?? path
        guard decoded.hasPrefix("/api/"), !decoded.contains("\\"),
              !decoded.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else { return nil }
        parts.scheme = "https"
        parts.host = apiBaseURL.host
        parts.port = nil
        parts.percentEncodedPath = path
        if !query.isEmpty {
            // Appending via queryItems re-encodes the existing signed query
            // (for example %2B becomes +). Keep its exact bytes; encode only
            // new items and escape literal plus for form-decoding servers.
            var additional = URLComponents()
            additional.queryItems = query
            if let encoded = additional.percentEncodedQuery, !encoded.isEmpty {
                let newQuery = encoded.replacingOccurrences(of: "+", with: "%2B")
                let existing = parts.percentEncodedQuery ?? ""
                parts.percentEncodedQuery = existing.isEmpty ? newQuery : existing + "&" + newQuery
            }
        }
        return parts.url
    }

    static func isUnifiedAPIOrigin(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.lowercased() == apiBaseURL.host &&
        (url.port == nil || url.port == 443) && url.user == nil && url.password == nil
    }

    static func isAllowedAPIOrigin(_ url: URL) -> Bool {
        return isUnifiedAPIOrigin(url)
    }

    /// Public external image/map links remain public. First-party API media and
    /// relative API resources follow the same Worker as the rest of the app.
    static func absoluteURL(_ rawValue: String?) -> URL? {
        guard let rawValue, !rawValue.isEmpty else { return nil }
        if let api = apiURL(rawValue) { return api }
        #if IUMRAH_AI_PILOT
        guard let direct = URL(string: rawValue, relativeTo: apiBaseURL)?.absoluteURL,
              isUnifiedAPIOrigin(direct) else { return nil }
        return direct
        #else
        if let direct = URL(string: rawValue), direct.scheme != nil { return direct }
        return URL(string: rawValue, relativeTo: apiBaseURL)?.absoluteURL
        #endif
    }
}

#if IUMRAH_AI_PILOT
/// Only the current Keychain lookup scope is retained. Pairing, replacement and
/// sign-out take effect on the next request, including requests for hotel images.
final class IumrahAIPilotRouting: @unchecked Sendable {
    static let shared = IumrahAIPilotRouting()
    static let header = "X-Iumrah-Pilot"
    private let lock = NSLock()
    private var storage: IumrahAIStorage?

    func select(_ current: IumrahAIStorage?) {
        lock.lock()
        storage = current
        lock.unlock()
    }

    fileprivate func authorize(_ request: inout URLRequest) {
        // prepare() has already validated the origin and the decoded API path.
        guard let url = request.url, url.host?.lowercased() == "kepler-pilot.iumrah.app",
              URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath.hasPrefix("/api/") == true
        else { return }
        lock.lock()
        let current = storage
        lock.unlock()
        guard let current, let grant = try? current.load(), grant.valid else { return }
        // Do not block a profile switch on SecItemCopyMatching.
        lock.lock()
        defer { lock.unlock() }
        guard storage?.scope == current.scope else { return }
        request.setValue("Bearer " + grant.token, forHTTPHeaderField: Self.header)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpShouldHandleCookies = false
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
    }
}
#endif

/// X-Iumrah-Client is just a version marker. It conveys no identity or privilege.
enum IumrahClientRouting {
    static let header = "X-Iumrah-Client"
    private static let version = "ios-rust-2.1"
    private static let redirects = IumrahAPIOriginDelegate()

    /// Return a per-task delegate so injected sessions also guard redirects.
    /// Image loaders share a session with public CDN traffic. Leave the default
    /// redirect policy in place for those unrelated requests.
    static func prepare(_ request: inout URLRequest) -> IumrahAPIOriginDelegate? {
        #if IUMRAH_AI_PILOT
        // An arbitrary caller-supplied header must never serve as a credential.
        request.setValue(nil, forHTTPHeaderField: IumrahAIPilotRouting.header)
        #endif
        guard let url = request.url, AppConfig.isUnifiedAPIOrigin(url),
              AppConfig.apiURL(url.absoluteString) != nil else {
            if request.value(forHTTPHeaderField: header) != nil {
                request.setValue(nil, forHTTPHeaderField: header)
            }
            return nil
        }
        #if IUMRAH_AI_PILOT
        request.setValue(nil, forHTTPHeaderField: "Host")
        IumrahAIPilotRouting.shared.authorize(&request)
        #endif
        request.setValue(version, forHTTPHeaderField: header)
        return redirects
    }
}

/// Prevent a redirect from silently switching authenticated traffic back to a
/// legacy Worker or to a third-party host.
final class IumrahAPIOriginDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        #if IUMRAH_AI_PILOT
        completionHandler(nil)
        #else
        guard let url = request.url, let original = response.url,
              AppConfig.isAllowedAPIOrigin(url), AppConfig.isAllowedAPIOrigin(original) else {
            completionHandler(nil)
            return
        }
        var redirected = request
        redirected.setValue(nil, forHTTPHeaderField: IumrahClientRouting.header)
        completionHandler(redirected)
        #endif
    }
}

