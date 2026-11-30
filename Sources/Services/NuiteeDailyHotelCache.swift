import Foundation

/// Non-sensitive catalogue data only. Never cache final quotes or room-selection tokens here.
actor NuiteeDailyHotelCache {
    static let shared = NuiteeDailyHotelCache()
    private struct Entry: Codable {
        let savedAt: Date
        let response: NuiteeHotelListEnvelope
    }
    private let directory: URL
    private var hot: [String: Entry] = [:]
    private var order: [String] = []
    private var lastCleanup = Date.distantPast
    private func remember(_ entry: Entry, key: String) {
        hot[key] = entry
        order.removeAll { $0 == key }
        order.append(key)
        while order.count > 4 { hot.removeValue(forKey: order.removeFirst()) }
    }
    init(directory: URL? = nil) {
        self.directory = directory ?? (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("iumrah-nuitee-daily-v1", isDirectory: true)
    }
    static func isFresh(savedAt: Date, now: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        now >= savedAt && now.timeIntervalSince(savedAt) < 86_400 && calendar.isDate(savedAt, inSameDayAs: now)
    }
    private func file(_ key: String) -> URL {
        // All callers generate keys from normalized city, ISO dates and occupancy.
        let safe = key.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "_" }
        return directory.appendingPathComponent(String(safe) + ".json")
    }
    private func fresh(_ entry: Entry, key: String, now: Date) -> Bool {
        if key.hasPrefix("catalog-v2-") || key.hasPrefix("catalog-v3-") { return now >= entry.savedAt && now.timeIntervalSince(entry.savedAt) < 86_400 }
        if key.hasSuffix("-rates") { return now >= entry.savedAt && now.timeIntervalSince(entry.savedAt) < 900 }
        return Self.isFresh(savedAt: entry.savedAt, now: now)
    }
    func read(key: String, now: Date = Date(), allowStaleCatalogue: Bool = false) -> NuiteeHotelListEnvelope? {
        func usable(_ entry: Entry) -> Bool {
            fresh(entry, key: key, now: now) || (allowStaleCatalogue && key.hasPrefix("catalog-v3-") && entry.savedAt <= now && now.timeIntervalSince(entry.savedAt) < 7 * 86_400)
        }
        if let entry = hot[key], usable(entry) {
            remember(entry, key: key); return entry.response
        }
        hot.removeValue(forKey: key); order.removeAll { $0 == key }
        let url = file(key)
        guard let data = try? Data(contentsOf: url), let entry = try? JSONDecoder().decode(Entry.self, from: data) else {
            try? FileManager.default.removeItem(at: url); return nil
        }
        if !usable(entry) {
            // A strict freshness read must not delete the offline city fallback.
            if !(key.hasPrefix("catalog-v3-") && entry.savedAt <= now && now.timeIntervalSince(entry.savedAt) < 7 * 86_400) { try? FileManager.default.removeItem(at: url) }
            return nil
        }
        remember(entry, key: key)
        return entry.response
    }
    func write(_ response: NuiteeHotelListEnvelope, key: String, now: Date = Date()) {
        let entry = Entry(savedAt: now, response: response)
        remember(entry, key: key)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(entry)
            try data.write(to: file(key), options: .atomic)
            guard now.timeIntervalSince(lastCleanup) >= 3600 else { return }
            lastCleanup = now
            // Remove yesterday's records even for searches not revisited today.
            for url in (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
                if let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                   (date < now && now.timeIntervalSince(date) >= (url.lastPathComponent.hasPrefix("catalog-v3-") ? 7 * 86_400 : 86_400)) { try? FileManager.default.removeItem(at: url) }
            }
        } catch { /* Cache failures must never prevent search or booking. */ }
    }
}

/// Static hotel detail only. No rate or booking credentials can enter this cache.
actor NuiteeHotelDetailCache {
    static let shared = NuiteeHotelDetailCache()
    private struct Entry: Codable { let savedAt: Date; let detail: NuiteeHotelDetail }
    private let directory = (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory).appendingPathComponent("iumrah-hotel-details-v3", isDirectory: true)
    private func url(_ id: String, _ language: String) -> URL? {
        guard !id.isEmpty, id.count < 80, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }), language.count < 16, language.allSatisfy({ $0.isASCII && ($0.isLetter || $0 == "-") }) else { return nil }
        return directory.appendingPathComponent(id + "-" + language + ".json")
    }
    func read(_ id: String, language: String, allowStale: Bool = false) -> NuiteeHotelDetail? {
        guard let file = url(id,language), let bytes = try? Data(contentsOf: file),
              let entry = try? JSONDecoder().decode(Entry.self, from: bytes), entry.detail.id == id else { return nil }
        let age = Date().timeIntervalSince(entry.savedAt)
        return age >= 0 && age < (allowStale ? 7 * 86400 : 86400) ? entry.detail : nil
    }
    private var lastCleanup = Date.distantPast
    func write(_ detail: NuiteeHotelDetail, language: String) {
        guard let file = url(detail.id, language) else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(Entry(savedAt: Date(), detail: detail)).write(to: file, options: .atomic)
            let now = Date()
            guard now.timeIntervalSince(lastCleanup) > 3600 else { return }; lastCleanup = now
            let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            let ordered = files.compactMap { f -> (URL, Date)? in
                guard let date = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return nil }; return (f,date)
            }.sorted { $0.1 > $1.1 }
            for (index, f) in ordered.enumerated() where index >= 250 || now.timeIntervalSince(f.1) > 7 * 86400 { try? FileManager.default.removeItem(at: f.0) }
        } catch { }
    }
}
