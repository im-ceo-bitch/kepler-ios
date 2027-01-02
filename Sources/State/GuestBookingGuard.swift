import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// Only the request UUID is persisted. The filename binds it to a verified
/// contact on this installation, independent of quote and OTP rotation.
struct GuestBookingAttempt: Error, Equatable, Sendable {
    let scope: String
    let requestID: String
}

#if canImport(CryptoKit)
extension GuestBookingAttempt {
    init(_ intent: BookingCreationNotificationIntent) {
        let context = [intent.installationID, intent.contactChannel, intent.contact.lowercased()].joined(separator: "|")
        let digest = SHA256.hash(data: Data(context.utf8)).map { String(format: "%02x", $0) }.joined()
        self.init(scope: digest, requestID: intent.requestID)
    }
}
#endif

/// This is a local interlock, never a claim that the server rolled back.
/// A new quote cannot prove absence of a previous booking.
actor GuestBookingGuard {
    static let shared = GuestBookingGuard(directory: FileManager.default.urls(for: .applicationSupportDirectory,
        in: .userDomainMask).first?.appendingPathComponent("GuestRequests", isDirectory: true))
    enum Failure: Error { case busy, unavailable }
    private let directory: URL?
    private var active: [String: String] = [:]

    init(directory: URL?) { self.directory = directory }

    private func file(_ attempt: GuestBookingAttempt) throws -> URL {
        guard let directory, attempt.scope.count == 64, attempt.scope.allSatisfy(\.isHexDigit),
              UUID(uuidString: attempt.requestID) != nil else { throw Failure.unavailable }
        return directory.appendingPathComponent(attempt.scope)
    }

    private func pending(_ attempt: GuestBookingAttempt) throws -> GuestBookingAttempt? {
        let url = try file(attempt)
        do {
            let requestID = String(decoding: try Data(contentsOf: url), as: UTF8.self)
            guard UUID(uuidString: requestID) != nil else { throw Failure.unavailable }
            return GuestBookingAttempt(scope: attempt.scope, requestID: requestID)
        } catch CocoaError.fileReadNoSuchFile { return nil }
        catch { throw Failure.unavailable }
    }

    func check(_ attempt: GuestBookingAttempt) throws {
        guard active[attempt.scope] == nil else { throw Failure.busy }
        if let previous = try pending(attempt) { throw previous }
    }

    func begin(_ attempt: GuestBookingAttempt) throws {
        try check(attempt)
        let url = try file(attempt)
        do {
            var folder = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            #if os(iOS)
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try folder.setResourceValues(attributes)
            #endif
            try Data(attempt.requestID.utf8).write(to: url, options: [.atomic, .completeFileProtection])
            active[attempt.scope] = attempt.requestID
        } catch { throw Failure.unavailable }
    }

    func finish(_ attempt: GuestBookingAttempt, resolved: Bool) {
        guard active[attempt.scope] == attempt.requestID else { return }
        active[attempt.scope] = nil
        guard resolved else { return }
        try? acknowledge(attempt) // If cleanup fails, keep the conservative warning.
    }

    func acknowledge(_ attempt: GuestBookingAttempt) throws {
        guard active[attempt.scope] == nil, try pending(attempt) == attempt else { throw Failure.unavailable }
        do { try FileManager.default.removeItem(at: file(attempt)) }
        catch { throw Failure.unavailable }
    }

    nonisolated static func definitelyRejected(_ error: Error) -> Bool {
        if error is EncodingError { return true }
        if let error = error as? URLError {
            return [.badURL, .unsupportedURL, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .notConnectedToInternet].contains(error.code)
        }
        // Kepler can return 409 *after* insertion (TRIP_UNAVAILABLE,
        // BOOKING_CONFLICT and pricing attachment conflicts).
        guard let error = error as? APIError else { return false }
        switch error {
        case .server(409, "QUOTE_EXPIRED"): return true
        case .server(let status, _), .status(let status):
            return [400, 401, 403, 404, 405, 413, 422, 429].contains(status)
        default: return false
        }
    }
}
