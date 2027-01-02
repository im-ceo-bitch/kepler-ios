"""Offline test of the guest request journal. Never contacts a booking service."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

src = Path(__file__).resolve().parents[1] / "Sources"
model = (src / "Models/BookingModels.swift").read_text()
api = (src / "Networking/APITransport.swift").read_text()
view = (src / "Views/Booking/IumrahBookingConfirmationView.swift").read_text()
store = (src / "State/BookingStore.swift").read_text()
assert view.index("GuestBookingGuard.shared.check(") < view.index("try await createBooking(profile, intent)")
assert store.index("GuestBookingGuard.shared.begin(") < store.index("try await bookingService.createBooking(payload)") < store.index("returnedSession = true")
assert "if !isFinished && uncertainAttempt == nil" in view and "chrome.navigate(to: .care)" in view

with TemporaryDirectory() as tmp:
    work = Path(tmp)
    types = "import Foundation\n" + api[api.index("enum APIError:"):api.index("private struct APIErrorEnvelope")]
    types += model[model.index("struct BookingCreationNotificationIntent:"):model.index("struct BookingDraftRequest:")]
    (work / "Types.swift").write_text(types)
    (work / "Run.swift").write_text(r"""
import Foundation

@main struct Run {
    static func main() async throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("test")
        let first = GuestBookingAttempt(scope: String(repeating:"a",count:64), requestID: UUID().uuidString)
        let second = GuestBookingAttempt(scope: first.scope, requestID: UUID().uuidString)
        let different = GuestBookingAttempt(scope: String(repeating:"b",count:64), requestID: UUID().uuidString)
        let guard1 = GuestBookingGuard(directory: directory)
        try await guard1.begin(first)
        let stored = try Data(contentsOf:directory.appendingPathComponent(first.scope))
        precondition(stored == Data(first.requestID.utf8))
        do { try await guard1.begin(second); fatalError() } catch GuestBookingGuard.Failure.busy {}
        do { try await guard1.acknowledge(first); fatalError() } catch GuestBookingGuard.Failure.unavailable {}
        try await guard1.begin(different)
        await guard1.finish(different, resolved: true)
        try await guard1.check(different)
        await guard1.finish(first, resolved: false)
        let relaunched = GuestBookingGuard(directory:directory)
        for candidate in [first, second] {
            do { try await relaunched.begin(candidate); fatalError() }
            catch let prior as GuestBookingAttempt { precondition(prior == first) }
        }
        do { try await relaunched.acknowledge(second); fatalError() } catch GuestBookingGuard.Failure.unavailable {}
        try await relaunched.acknowledge(first)
        try await relaunched.begin(second)
        await relaunched.finish(first, resolved: true)
        do { try await relaunched.check(first); fatalError() } catch GuestBookingGuard.Failure.busy {}
        do { try await relaunched.acknowledge(first); fatalError() } catch GuestBookingGuard.Failure.unavailable {}
        await relaunched.finish(second, resolved: true)
        try await relaunched.check(second)
        try Data("invalid".utf8).write(to:directory.appendingPathComponent(first.scope))
        do { try await relaunched.begin(second); fatalError() } catch GuestBookingGuard.Failure.unavailable {}

        let ambiguous: [Error] = [URLError(.networkConnectionLost), URLError(.timedOut), CancellationError(),
             APIError.missingBookingToken, APIError.invalidResponse, APIError.status(500), APIError.status(409),
             APIError.server(409,"TRIP_UNAVAILABLE"), APIError.server(409,"BOOKING_CLAIM_REJECTED"),
             APIError.server(409,"PRICING_REPORT_PENDING_CONFLICT")]
        for error in ambiguous { precondition(!GuestBookingGuard.definitelyRejected(error)) }
        let rejected: [Error] = [APIError.status(400), APIError.server(409,"QUOTE_EXPIRED"), URLError(.badURL)]
        for error in rejected { precondition(GuestBookingGuard.definitelyRejected(error)) }
        print("Guest request guard OK: retained UUID, relaunch, scope, busy, stale confirmation, unreadable journal, HTTP and transport ambiguity.")
    }
}
""")
    subprocess.run(["swiftc","-swift-version","5", str(work / "Types.swift"), str(src / "State/GuestBookingGuard.swift"), str(work / "Run.swift"), "-o", str(work / "run")], check=True)
    subprocess.run([str(work / "run"), tmp], check=True)
