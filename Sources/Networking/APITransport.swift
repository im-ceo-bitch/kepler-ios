import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum APIError: LocalizedError {
    case invalidResponse
    case status(Int)
    case server(Int, String)
    case decoding(Error)
    case missingBookingToken

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Сервер вернул некорректный ответ."
        case .status(let code):
            return "Сервер временно недоступен (\(code))."
        case .server(_, let message):
            return message
        case .decoding(let error):
            let path: [CodingKey]
            switch error {
            case DecodingError.keyNotFound(let key, let context): path = context.codingPath + [key]
            case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context), DecodingError.dataCorrupted(let context): path = context.codingPath
            default: path = []
            }
            let field = path.map(\.stringValue).joined(separator: ".")
            return field.isEmpty ? "Не удалось прочитать данные сервера (API_DECODE_ERROR)." : "Не удалось прочитать данные сервера (API_DECODE_ERROR: \(field))."
        case .missingBookingToken:
            return "Booking access token is missing."
        }
    }
}

private struct APIErrorEnvelope: Decodable {
    let error: String?
    let message: String?
}

/// Shared HTTP construction and response validation. No session or retry policy
/// lives here; callers retain their existing timeout and authorization behavior.
enum APITransport {
    private static let rateLimitMarker = Data("NUITEE_RATE_LIMIT".utf8)
    static func request(_ path: String, method: String, query: [URLQueryItem] = [],
                        headers: [String: String] = [:], timeout: TimeInterval? = nil,
                        accept: String = "application/json", contentType: String? = nil,
                        userAgent: String = "iumrah-ios-beta/0.25") throws -> URLRequest {
        guard let url = AppConfig.apiURL(path, query: query) else { throw APIError.invalidResponse }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if url.path.hasPrefix("/api/catalog/hotels/client/chats/"), url.path.contains("/media/") {
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        }
        if let timeout { request.timeoutInterval = timeout }
        request.setValue(accept, forHTTPHeaderField: "Accept")
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        guard IumrahClientRouting.prepare(&request) != nil else { throw APIError.invalidResponse }
        return request
    }

    private static func retryDelay(_ raw: String) -> Int? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let seconds = Int(value) { return seconds }
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.timeZone = TimeZone(secondsFromGMT: 0)
        date.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        guard let deadline = date.date(from: value) else { return nil }
        return Int(ceil(deadline.timeIntervalSinceNow))
    }

    static func validate(data: Data, response: URLResponse, decoder: JSONDecoder) throws {
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        // Some hotel responses carry a limit inside HTTP 200, even without
        // the fields needed to decode the ordinary response. Check it first.
        // Leave large, successful catalogue bodies to the regular decoder.
        if http.url?.path.hasPrefix("/api/package/nuitee/") == true,
           !(200..<300).contains(http.statusCode) || data.range(of: rateLimitMarker) != nil {
            let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let limited = http.statusCode == 429 || fields?["error"] as? String == "NUITEE_RATE_LIMIT"
                || fields?["rateError"] as? String == "NUITEE_RATE_LIMIT"
            if limited {
                let bodyHint = (fields?["retryAfter"] as? String) ?? (fields?["retryAfter"] as? Int).map { String($0) }
                let hints = [http.value(forHTTPHeaderField: "Retry-After"), bodyHint]
                if let seconds = hints.compactMap({ $0.flatMap(retryDelay) }).first(where: { $0 > 0 }) {
                    throw APIError.server(429, "NUITEE_RATE_LIMIT:" + String(seconds))
                }
                throw APIError.server(429, "NUITEE_RATE_LIMIT")
            }
        }
        guard !(200..<300).contains(http.statusCode) else { return }
        if let envelope = try? decoder.decode(APIErrorEnvelope.self, from: data),
           let message = [envelope.error, envelope.message].compactMap({ $0 }).first(where: {
               !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
           }) {
            throw APIError.server(http.statusCode, message)
        }
        throw APIError.status(http.statusCode)
    }

    static func decode<T: Decodable>(data: Data, response: URLResponse, decoder: JSONDecoder) throws -> T {
        try validate(data: data, response: response, decoder: decoder)
        do { return try decoder.decode(T.self, from: data) }
        catch { throw APIError.decoding(error) }
    }
}
