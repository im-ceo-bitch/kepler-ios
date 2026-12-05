import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@main struct APITransportSmoke {
    private struct Payload: Codable, Equatable { let value: Int }
    static func main() throws {
        let decoder = JSONDecoder()
        var count = 0
        func check(_ value: Bool, _ label: String) {
            precondition(value, label); count += 1; print("PASS: \(label)")
        }
        let url = AppConfig.apiBaseURL
        func response(_ status: Int) -> HTTPURLResponse {
            HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        }
        func data(_ value: String) -> Data { Data(value.utf8) }
        let request = try APITransport.request("/api/bookings?token=a%2Bb", method: "GET",
            query: [URLQueryItem(name: "city", value: "Makkah")], headers: ["Authorization":"Bearer fixture"], timeout: 12)
        check(request.url?.host == url.host && request.url?.scheme == "https", "unified HTTPS origin")
        check(request.url?.absoluteString.contains("token=a%2Bb") == true && request.url?.absoluteString.contains("city=Makkah") == true, "signed query preserved")
        let extra = try APITransport.request("/api/bookings?sig=%2f%2B", method: "GET", query: [URLQueryItem(name: "phone", value: "+998123456789"), URLQueryItem(name: "flag", value: nil)])
        check(extra.url?.absoluteString.contains("sig=%2f%2B&phone=%2B998123456789&flag") == true, "signed escape case and new literal plus preserved")
        check(request.httpMethod == "GET" && request.timeoutInterval == 12, "method and timeout preserved")
        check(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture", "authorization forwarded to validated origin")
        check(request.value(forHTTPHeaderField: "Accept") == "application/json" && request.value(forHTTPHeaderField: "Content-Type") == nil, "GET accepts JSON without content type")
        let post = try APITransport.request("/api/bookings", method: "POST", contentType: "application/json")
        check(post.value(forHTTPHeaderField: "Content-Type") == "application/json", "JSON POST content type")
        let upload = try APITransport.request("/api/bookings/photo", method: "POST", accept: "*/*", contentType: "image/jpeg", userAgent: "fixture-agent")
        check(upload.value(forHTTPHeaderField: "Content-Type") == "image/jpeg" && upload.value(forHTTPHeaderField: "Accept") == "*/*" && upload.value(forHTTPHeaderField: "User-Agent") == "fixture-agent", "binary header compatibility")
        for invalid in ["https://evil.example/api/bookings", "http://iumrah.app/api/bookings", "//evil.example/api/bookings", "/api/%2e%2e/account", "/not-api", "https://name:pass@iumrah.app/api/bookings"] {
            do { _ = try APITransport.request(invalid, method: "GET"); fatalError("Accepted invalid path: \(invalid)") }
            catch APIError.invalidResponse { check(true, "reject invalid API path") }
        }
        let legacy = try APITransport.request("https://iumrah.app/api/bookings", method: "DELETE")
        check(legacy.url?.host == url.host && legacy.httpMethod == "DELETE", "legacy first-party paths resolve to unified origin")
        let payload: Payload = try APITransport.decode(data: data("{\"value\":42}"), response: response(200), decoder: decoder)
        check(payload == Payload(value: 42), "successful JSON response")
        try APITransport.validate(data: Data(), response: response(204), decoder: decoder)
        check(true, "empty successful raw response")
        do { try APITransport.validate(data: data("{\"error\":\"NUITEE_BUSY\",\"message\":\"Try later\"}"), response: response(503), decoder: decoder); fatalError("accepted server error") }
        catch APIError.server(503, let code) { check(code == "NUITEE_BUSY", "machine-readable error preserved") }
        do { try APITransport.validate(data: data("{\"error\":\"  \",\"message\":\"Retry later\"}"), response: response(409), decoder: decoder); fatalError("accepted blank error") }
        catch APIError.server(409, let code) { check(code == "Retry later", "blank error falls back to non-empty message") }
        do { try APITransport.validate(data: data("<html>"), response: response(502), decoder: decoder); fatalError("accepted invalid body") }
        catch APIError.status(502) { check(true, "non-JSON failure retains HTTP status") }
        do { let _: Payload = try APITransport.decode(data: data("{\"value\":\"bad\"}"), response: response(200), decoder: decoder); fatalError("accepted invalid payload") }
        catch APIError.decoding(let error) { check(error is DecodingError, "typed decoding error retained") }
        do { try APITransport.validate(data: Data(), response: URLResponse(url: url, mimeType: nil, expectedContentLength: 0, textEncodingName: nil), decoder: decoder); fatalError("accepted non-HTTP response") }
        catch APIError.invalidResponse { check(true, "non-HTTP response rejected") }
        print("\(count) executable transport checks passed")
    }
}
