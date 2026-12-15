import Foundation

/// Public operational data only; never caches account IDs, ticket data or personal matches.
actor IumrahAirportBoardService {
    static let shared = IumrahAirportBoardService()
    private var requests: [String: Task<IumrahAirportBoardResult, Never>] = [:]
    private var memory: [String: (result: IumrahAirportBoardResult, until: Date)] = [:]
    private let maxFiles = 12
    private let directory: URL?
    init(directory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("IumrahAirportBoard-v1", isDirectory: true)) {
        self.directory = directory
    }
    private func file(_ airport: String) -> URL? { directory?.appendingPathComponent(airport + ".json") }
    private func load(_ airport: String) -> IumrahAirportBoardResult? {
        guard let file = file(airport), let bytes = try? Data(contentsOf: file), bytes.count <= 2_000_000, let value = try? JSONDecoder().decode(IumrahAirportBoardResult.self, from: bytes), value.airport == airport, value.allowOffline == true, value.usable() else {
            if let file = file(airport) { try? FileManager.default.removeItem(at: file) }; return nil
        }
        return value
    }
    private func persist(_ value: IumrahAirportBoardResult) {
        guard let directory, let file = file(value.airport) else { return }
        guard value.allowOffline == true else { try? FileManager.default.removeItem(at: file); return }
        guard value.fresh(), let bytes = try? JSONEncoder().encode(value), bytes.count <= 2_000_000 else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try bytes.write(to: file, options: [.atomic, .completeFileProtection])
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])
            let sorted = files.sorted { a,b in
                let aDate = (try? a.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                let bDate = (try? b.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                return aDate > bDate
            }
            for (i, url) in sorted.enumerated() {
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                if i >= maxFiles || Date().timeIntervalSince(modified) > 86400 { try? FileManager.default.removeItem(at: url) }
            }
        } catch { /* Disk caching is optional; online data remains available. */ }
    }
    func board(airport raw: String) async -> IumrahAirportBoardResult {
        guard let airport = IumrahAirportBoardPolicy.code(raw) else { return .init(airport: raw, reason: "invalid_request") }
        if let request = requests[airport] { return await request.value }
        if let entry = memory[airport], entry.until > .now { return entry.result }
        let old = memory[airport]?.result
        let fallback = (old?.allowOffline == true && old?.usable() == true) ? old : load(airport)
        let request = Task<IumrahAirportBoardResult, Never> {
            do {
                let value: IumrahAirportBoardResult = try await APIClient.shared.get("/api/package/airports/board", query: [.init(name: "airport", value: airport)], timeoutInterval: 15)
                guard value.airport == airport, (value.board?.rows.count ?? 0) <= 3000, value.board?.rows.allSatisfy({ $0.own.airport == airport }) != false else { return .init(airport: airport, reason: "invalid_response") }
                if value.board == nil, value.allowOffline == true, ["quota_exhausted", "provider_quota", "provider_error", "refresh_in_progress", "cache_error"].contains(value.reason ?? ""), var fallback, fallback.usable() {
                    fallback.stale = true; fallback.reason = value.reason; return fallback
                }
                return value
            } catch let error as APIError {
                var reason = "request_failed"
                switch error {
                case .status(let code), .server(let code, _): reason = "http_\(code)"
                case .decoding: reason = "invalid_response"
                default: break
                }
                if var fallback, fallback.usable(), reason != "http_401", reason != "http_403" { fallback.stale = true; fallback.reason = reason; return fallback }
                return .init(airport: airport, reason: reason)
            } catch {
                if var fallback, fallback.usable() { fallback.stale = true; fallback.reason = "network_error"; return fallback }
                return .init(airport: airport, reason: "network_error")
            }
        }
        requests[airport] = request
        let result = await request.value
        requests[airport] = nil
        if memory.count >= 32, let oldest = memory.min(by: { $0.value.until < $1.value.until })?.key { memory[oldest] = nil }
        memory[airport] = (result, Date().addingTimeInterval(result.reason == nil ? 60 : 15))
        if result.reason == "provider_unconfigured" || result.reason == "airport_not_enabled" || result.allowOffline == false { if let file = file(airport) { try? FileManager.default.removeItem(at: file) } }
        else { persist(result) }
        return result
    }
}
