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
    static func request(_ path: String, method: String, query: [URLQueryItem] = [],
                        headers: [String: String] = [:], timeout: TimeInterval? = nil,
                        accept: String = "application/json", contentType: String? = nil,
                        userAgent: String = "iumrah-ios-beta/0.25") throws -> URLRequest {
        guard let url = AppConfig.apiURL(path, query: query) else { throw APIError.invalidResponse }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let timeout { request.timeoutInterval = timeout }
        request.setValue(accept, forHTTPHeaderField: "Accept")
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        guard IumrahClientRouting.prepare(&request) != nil else { throw APIError.invalidResponse }
        return request
    }

    static func validate(data: Data, response: URLResponse, decoder: JSONDecoder) throws {
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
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
