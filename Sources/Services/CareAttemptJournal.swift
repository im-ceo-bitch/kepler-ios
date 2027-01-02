import Foundation

/// One opaque retry key per exact, unsent or unacknowledged request.
/// Forget a key only after the form has accepted the confirmed server result.
/// No contact details, messages, account tokens or booking data are stored.
actor CareAttemptJournal {
    static let shared = CareAttemptJournal()
    private let folder: URL?
    private let manager = FileManager.default
    init(folder: URL? = nil) { self.folder = folder }

    private func location(_ fingerprint: String) throws -> URL {
        guard fingerprint.utf8.count == 64, fingerprint.utf8.allSatisfy({
            (48...57).contains($0) || (97...102).contains($0)
        }) else { throw CocoaError(.fileWriteInvalidFileName) }
        let directory: URL
        if let folder { directory = folder }
        else {
            directory = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                        appropriateFor: nil, create: true)
                .appendingPathComponent("CarePending", isDirectory: true)
        }
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
        var local = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try local.setResourceValues(values)
        #endif
        return directory.appendingPathComponent(fingerprint)
    }

    func reserve(_ fingerprint: String) throws -> String {
        let url = try location(fingerprint)
        do {
            let data = try Data(contentsOf: url)
            guard let id = String(data: data, encoding: .utf8),
                  UUID(uuidString: id)?.uuidString.lowercased() == id else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return id
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            let id = UUID().uuidString.lowercased()
            var options: Data.WritingOptions = [.atomic]
            #if os(iOS)
            options.insert(.completeFileProtection)
            #endif
            try Data(id.utf8).write(to: url, options: options)
            return id
        }
    }

    func acknowledge(_ fingerprint: String, id: String) throws {
        let url = try location(fingerprint)
        // A delayed success from a previous form must not clear a later attempt.
        if try Data(contentsOf: url) == Data(id.utf8) { try manager.removeItem(at: url) }
    }
}
