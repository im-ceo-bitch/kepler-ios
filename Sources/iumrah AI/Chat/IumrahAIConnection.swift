#if IUMRAH_AI_PILOT
import Foundation

private final class AINoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor IumrahAIConnection {
    static let shared = IumrahAIConnection()
    private let session: URLSession
    private let base = URL(string: "https://ai-pilot.iumrah.app/v1/")!

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 70
        config.timeoutIntervalForRequest = 60
        session = URLSession(configuration: config, delegate: AINoRedirect(), delegateQueue: nil)
    }
    private struct Problem: Decodable { let error: String }
    private func request<T: Encodable>(_ path: String, _ value: T, _ grant: AIGrant?) throws -> URLRequest {
        guard Bundle.main.bundleIdentifier == "com.iumrah.app.aipilot" else { throw AIFailure("unavailable") }
        var req = URLRequest(url: base.appendingPathComponent(path))
        req.httpMethod = "POST"
        req.httpBody = try JSONEncoder().encode(value)
        guard (req.httpBody?.count ?? 0) <= 32768 else { throw AIFailure("invalid") }
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let grant {
            guard grant.valid else { throw AIFailure("unpaired") }
            req.setValue("Bearer " + grant.token, forHTTPHeaderField: "Authorization")
        }
        return req
    }
    private func sessionReply(_ request: URLRequest, maxBytes: Int, unauthorized: String = "unpaired") async throws -> Data {
        let (bytes, response) = try await session.bytes(for: request)
        let task = bytes.task
        defer { task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw AIFailure("unavailable") }
        if http.statusCode == 401 { throw AIFailure(unauthorized) }
        guard http.statusCode == 200, http.mimeType == "application/json",
              http.expectedContentLength <= Int64(maxBytes) else { throw AIFailure("unavailable") }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            var data = Data()
            // Content-Length may be missing or describe the compressed response.
            for try await byte in bytes {
                try Task.checkCancellation()
                guard data.count < maxBytes else { throw AIFailure("unavailable") }
                data.append(byte)
            }
            try Task.checkCancellation()
            return data
        } onCancel: {
            task.cancel()
        }
    }
    func pair(code: String) async throws -> AIGrant {
        var req = try request("pair", ["code":code], nil)
        req.timeoutInterval = 15
        let data = try await sessionReply(req, maxBytes: 1023, unauthorized: "invalid_code")
        guard let grant = try? JSONDecoder().decode(AIGrant.self, from: data), grant.valid
        else { throw AIFailure("unavailable") }
        return grant
    }
    private struct Capabilities: Decodable { let modelReady: Bool }
    func status(_ grant: AIGrant) async throws -> Bool {
        var req = try request("session", [String:String](), grant)
        req.timeoutInterval = 8
        let data = try await sessionReply(req, maxBytes: 255)
        return try JSONDecoder().decode(Capabilities.self, from: data).modelReady
    }
    func end(_ grant: AIGrant, run: String? = nil) async {
        let body: [String:String] = run.map { ["runId":$0] } ?? [:]
        guard var req = try? request(run == nil ? "leave" : "cancel", body, grant) else { return }
        req.timeoutInterval = run == nil ? 12 : 5
        _ = try? await sessionReply(req, maxBytes: 255)
    }

    func selectTrip(_ input: AIChoiceRequest, grant: AIGrant) async throws -> AIChoiceReceipt {
        var req = try request("travel/select", input, grant)
        req.timeoutInterval = 20
        let (bytes, response) = try await session.bytes(for: req)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw AIFailure("unavailable") }
        if http.statusCode == 401 { throw AIFailure("unpaired") }
        if http.statusCode == 429 { throw AIFailure("limit") }
        guard http.mimeType == "application/json" else { throw AIFailure("unavailable") }
        var data = Data()
        for try await byte in bytes {
            try Task.checkCancellation()
            guard data.count < 2048 else { throw AIFailure("incomplete") }
            data.append(byte)
        }
        if http.statusCode != 200 {
            let code = (try? JSONDecoder().decode(Problem.self, from: data))?.error ?? "unavailable"
            throw AIFailure(["changed","expired","conflict"].contains(code) ? code : "unavailable")
        }
        return try JSONDecoder().decode(AIChoiceReceipt.self, from: data)
    }


    private enum BookingPath: String { case prepare, commit, cancel, status, list }
    private struct Lookup: Encodable {
        let v = 1
        var requestId: String? = nil
        var quoteId: String? = nil
        var bookingID: String? = nil
    }
    private struct BookingList: Decodable {
        let v: Int
        let sandbox: Bool
        let records: [AITripRecord05]
    }
    private func bookingCall<Input: Encodable, Output: Decodable>(
        _ path: BookingPath, _ body: Input, _ grant: AIGrant
    ) async throws -> Output {
        let req = try request("booking/" + path.rawValue, body, grant)
        let (bytes, response) = try await session.bytes(for: req)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw AIFailure("unavailable") }
        if http.statusCode == 401 { throw AIFailure("unpaired") }
        if http.statusCode == 429 { throw AIFailure("limit") }
        let maxBytes = http.statusCode == 200 ? (path == .list ? 1_048_800 : 131_072) : 2_048
        guard response.mimeType == "application/json", response.expectedContentLength <= Int64(maxBytes)
        else { throw AIFailure("unavailable") }
        var bodyData = Data()
        for try await byte in bytes {
            if bodyData.count % 1024 == 0 { try Task.checkCancellation() }
            guard bodyData.count < maxBytes else { throw AIFailure("invalid") }
            bodyData.append(byte)
        }
        try Task.checkCancellation()
        guard grant.valid else { throw AIFailure("unpaired") }
        if http.statusCode != 200 {
            let code = (try? JSONDecoder().decode(Problem.self, from: bodyData))?.error ?? "unavailable"
            let allowed = ["disabled","changed","expired","conflict","limit","pending","invalid"]
            if http.statusCode == 404 && code == "missing" { throw AIFailure("missing") }
            throw AIFailure(allowed.contains(code) ? code : "unavailable")
        }
        return try JSONDecoder().decode(Output.self, from: bodyData)
    }

    func bookingStatus(id: String, grant: AIGrant) async throws -> AITripRecord05 {
        let row: AITripRecord05 = try await bookingCall(.status, Lookup(bookingID: id), grant)
        guard row.bookingID == id, row.isValid() else { throw AIFailure("changed") }
        return row
    }
    func bookingList(grant: AIGrant) async throws -> [AITripRecord05] {
        let page: BookingList = try await bookingCall(.list, Lookup(), grant)
        guard page.v == 1, page.sandbox, page.records.count <= 8,
              page.records.allSatisfy({ $0.isValid() }),
              Set(page.records.map { $0.id }).count == page.records.count,
              Set(page.records.map { $0.requestId }).count == page.records.count else { throw AIFailure("invalid") }
        return page.records
    }
    func checkoutStatus(_ intent: AIBookingIntent05, grant: AIGrant) async throws -> AIBookingEnvelope05 {
        try await bookingCall(.status, Lookup(requestId: intent.id), grant)
    }
    func prepareBooking(_ intent: AIBookingIntent05, grant: AIGrant) async throws -> AIBookingEnvelope05 {
        try await bookingCall(.prepare, intent.preparation, grant)
    }
    func commitBooking(_ intent: AIBookingIntent05, preview: AIBookingEnvelope05, grant: AIGrant) async throws -> AIBookingEnvelope05 {
        try await bookingCall(.commit, intent.confirmed(preview), grant)
    }
    func cancelBooking(_ intent: AIBookingIntent05, preview: AIBookingEnvelope05, grant: AIGrant) async throws -> AIBookingEnvelope05 {
        try intent.verify(preview)
        guard preview.details.state == .ready, let id = preview.details.quoteId else { throw AIFailure("invalid") }
        return try await bookingCall(.cancel, Lookup(requestId: intent.id, quoteId: id), grant)
    }

    private struct VoicePermit: Decodable {
        let v: Int
        let transport: String
        let realtime: Bool
        let revision: Int?
        let reason: String?
    }
    func voiceAccess(_ grant: AIGrant) async throws -> Int {
        var req = try request("voice/session", ["v": 1], grant)
        req.timeoutInterval = 8
        let (bytes, response) = try await session.bytes(for: req)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw AIFailure("unavailable") }
        if http.statusCode == 401 { throw AIFailure("unpaired") }
        guard http.statusCode == 200, http.mimeType == "application/json" else { throw AIFailure("unavailable") }
        var data = Data()
        for try await byte in bytes.prefix(513) { data.append(byte) }
        try Task.checkCancellation()
        guard grant.valid, data.count <= 512 else { throw AIFailure("unavailable") }
        let permit = try JSONDecoder().decode(VoicePermit.self, from: data)
        guard permit.v == 1, permit.transport == "device-text-v1", !permit.realtime,
              permit.reason == nil, let revision = permit.revision, (1...9_007_199_254_740_991).contains(revision)
        else { throw AIFailure("voice_off") }
        return revision
    }

    func stream(_ input: AITurnRequest, grant: AIGrant,
                receive: @escaping @MainActor @Sendable (AIWireEvent) -> Void) async throws {
        // Retries, restored history, and manual forms bypass the composer.
        // Reject sensitive text on the transport actor before serializing it.
        func privateText(_ text: String) -> Bool {
            CompanionPrivacy08.blocked(CompanionPrivacy08.normalized(text))
        }
        guard !input.messages.contains(where: { privateText($0.text) }),
              input.travel?.query?.hotelName.map(privateText) != true
        else { throw AIFailure("private_input") }
        if let context = input.travel?.context,
           let fields = try? JSONDecoder().decode(AIJourneyFields.self, from: Data(context.utf8)),
           let hotel = fields.hotelName, privateText(hotel) { throw AIFailure("private_input") }
        var req = try request(input.voiceRevision == nil ? "turn" : "voice/turn", input, grant)
        if let revision = input.voiceRevision {
            guard (1...9_007_199_254_740_991).contains(revision), input.mode == "chat", input.travel?.query == nil else { throw AIFailure("invalid") }
            req.setValue(String(revision), forHTTPHeaderField: "X-Iumrah-Voice-Revision")
        }
        let (bytes, response) = try await session.bytes(for: req)
        let task = bytes.task
        defer { task.cancel() }
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await consume(bytes, response: response, input: input, receive: receive)
        } onCancel: {
            // Even a silent upstream must be cancelled while awaiting its next byte.
            task.cancel()
        }
    }

    private func consume(_ bytes: URLSession.AsyncBytes, response: URLResponse, input: AITurnRequest,
                         receive: @escaping @MainActor @Sendable (AIWireEvent) -> Void) async throws {
        guard let http = response as? HTTPURLResponse else { throw AIFailure("unavailable") }
        if http.statusCode == 401 { throw AIFailure("unpaired") }
        if http.statusCode == 429 { throw AIFailure("limit") }
        if http.statusCode != 200 {
            var data = Data()
            for try await byte in bytes.prefix(512) { data.append(byte) }
            let error = try? JSONDecoder().decode(Problem.self, from: data)
            throw AIFailure.stream(error?.error)
        }
        guard http.mimeType == "application/x-ndjson" else { throw AIFailure("incomplete") }
        var cursor = AIStreamCursor(input.runId, expectedCity: input.city, expectedQuery: input.travel?.query,
                                    priorContext: input.travel?.context, allowActions: input.mode == "chat" && input.travel?.controls == 1)
        var line = Data()
        let decoder = JSONDecoder()
        for try await byte in bytes {
            try Task.checkCancellation()
            guard byte == 10 else {
                guard line.count < 65536 else { throw AIFailure("incomplete") }
                line.append(byte)
                continue
            }
            guard let event = try? decoder.decode(AIWireEvent.self, from: line) else { throw AIFailure("incomplete") }
            line.removeAll(keepingCapacity: true)
            try cursor.consume(event)
            if cursor.ended { return }
            await receive(event)
        }
        throw AIFailure("incomplete")
    }
}
#endif
