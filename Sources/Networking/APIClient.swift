import Foundation

actor APIClient {
    static let shared = APIClient()
    // Price searches have no short application deadline. URLSession/platform
    // failures still surface as errors, never as "no availability".
    static let hotelPrices = APIClient(longRunning: true)
    // Separate resource deadline: a bad connection cannot leave the new hotel UI spinning forever.
    static let hotelEngine = APIClient(longRunning: true, boundedHotelSearch: true)

    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    init(longRunning: Bool = false, boundedHotelSearch: Bool = false) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = longRunning ? 120 : 25
        configuration.timeoutIntervalForResource = boundedHotelSearch ? 60 : (longRunning ? 180 : 60)
        configuration.waitsForConnectivity = !boundedHotelSearch
        session = URLSession(configuration: configuration, delegate: IumrahAPIOriginDelegate(), delegateQueue: nil)
        decoder = JSONDecoder()
        encoder = JSONEncoder()
    }

    private static let referralPaths: Set<String> = [
        "/api/package/client/account/register/email/confirm", "/api/package/client/account/register/sms/confirm",
        "/api/package/client/account/activate/email/confirm", "/api/package/client/account/activate/sms/confirm",
        "/api/package/client/account/apple/sign-in", "/api/package/client/account/google/sign-in"
    ]

    func post<T: Decodable, B: Encodable>(
        _ path: String, body: B, headers: [String: String] = [:], timeoutInterval: TimeInterval? = nil
    ) async throws -> T {
        var request = try APITransport.request(path, method: "POST", headers: headers,
            timeout: timeoutInterval, contentType: "application/json")
        if Self.referralPaths.contains(path) {
            for (key, value) in IumrahReferralLink.headers { request.setValue(value, forHTTPHeaderField: key) }
        }
        request.httpBody = try encoder.encode(body)
        return try await execute(request)
    }

    func get<T: Decodable>(
        _ path: String, query: [URLQueryItem] = [], headers: [String: String] = [:], timeoutInterval: TimeInterval? = nil
    ) async throws -> T {
        let request = try APITransport.request(path, method: "GET", query: query, headers: headers, timeout: timeoutInterval)
        return try await execute(request)
    }

    func put<T: Decodable, B: Encodable>(
        _ path: String, body: B, headers: [String: String] = [:], timeoutInterval: TimeInterval? = nil
    ) async throws -> T {
        var request = try APITransport.request(path, method: "PUT", headers: headers,
            timeout: timeoutInterval, contentType: "application/json", userAgent: "iumrah-ios-beta/0.27")
        request.httpBody = try encoder.encode(body)
        return try await execute(request)
    }

    func patch<T: Decodable, B: Encodable>(
        _ path: String, body: B, headers: [String: String] = [:], timeoutInterval: TimeInterval? = nil
    ) async throws -> T {
        var request = try APITransport.request(path, method: "PATCH", headers: headers,
            timeout: timeoutInterval, contentType: "application/json")
        request.httpBody = try encoder.encode(body)
        return try await execute(request)
    }

    func upload<T: Decodable>(
        _ path: String, data: Data, contentType: String, headers: [String: String] = [:], timeoutInterval: TimeInterval? = nil
    ) async throws -> T {
        var request = try APITransport.request(path, method: "POST", headers: headers,
            timeout: timeoutInterval, contentType: contentType, userAgent: "iumrah-ios-beta/0.26")
        request.httpBody = data
        return try await execute(request)
    }

    func fetchData(
        _ path: String, headers: [String: String] = [:], timeoutInterval: TimeInterval? = nil
    ) async throws -> Data {
        let request = try APITransport.request(path, method: "GET", headers: headers,
            timeout: timeoutInterval, accept: "*/*", userAgent: "iumrah-ios-beta/0.26")
        let (data, response) = try await session.data(for: request)
        try APITransport.validate(data: data, response: response, decoder: decoder)
        return data
    }

    // Private wallet originals have a hard transfer budget, not just a check
    // after URLSession has already allocated the full response in memory.
    func fetchWalletData(_ path: String, token: String, maximumBytes: Int) async throws -> Data {
        let request = try APITransport.request(path, method: "GET", headers: ["Authorization": "Bearer " + token], timeout: 25, accept: "*/*")
        let (bytes, response) = try await session.bytes(for: request)
        // Preserve authentication errors even when the server has no JSON body.
        try APITransport.validate(data: Data(), response: response, decoder: decoder)
        guard response.expectedContentLength <= Int64(maximumBytes), maximumBytes > 0 else { throw APIError.invalidResponse }
        var result = Data()
        if response.expectedContentLength > 0 { result.reserveCapacity(Int(response.expectedContentLength)) }
        for try await byte in bytes {
            if result.count >= maximumBytes { throw APIError.invalidResponse }
            result.append(byte)
            if result.count.isMultiple(of: 65536) { try Task.checkCancellation() }
        }
        try Task.checkCancellation()
        return result
    }

    func delete<T: Decodable>(
        _ path: String, headers: [String: String] = [:], timeoutInterval: TimeInterval? = nil
    ) async throws -> T {
        let request = try APITransport.request(path, method: "DELETE", headers: headers, timeout: timeoutInterval)
        return try await execute(request)
    }

    private func execute<T: Decodable>(_ request: URLRequest) async throws -> T {
        guard let path = request.url?.path else { throw APIError.invalidResponse }
        guard IumrahClientReleasePolicy.allowsRequest(path: path) else {
            throw APIError.server(503, "Серверный модуль пока не подключён.")
        }
        let (data, response) = try await session.data(for: request)
        return try APITransport.decode(data: data, response: response, decoder: decoder)
    }
}
