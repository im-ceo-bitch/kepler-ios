"""Offline transfer pilot checks. Swift behavior is run only when swiftc exists."""
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = root / "Sources"
travel = source / "Intelligence/Travel"
chat = (source / "Views/Chat/BookingChatView.swift").read_text()


def variant(code, enabled):
    # Select our pilot branches only. Leave all pre-existing platform guards alone.
    lines, keep = [], None
    for line in code.splitlines():
        token = line.strip()
        if token == "#if IUMRAH_AI_PILOT":
            assert keep is None
            keep = enabled
        elif keep is not None and token == "#else":
            keep = not keep
        elif keep is not None and token == "#endif":
            keep = None
        elif keep is not False:
            lines.append(line)
    assert keep is None
    return "\n".join(lines)


files = list(travel.glob("*.swift"))
assert files and all(not variant(p.read_text(), False).strip() for p in files)
pilot = "\n".join(variant(p.read_text(), True) for p in files)
ordinary, preview = variant(chat, False), variant(chat, True)
assert "pilotDraft" not in ordinary and "IumrahAI" not in ordinary
assert ordinary.count("composer(proxy: proxy)") == 1
assert "composer(proxy: proxy)" not in preview
assert "IumrahAICareDraftEditor(text: $draft" in preview
dispatch = preview.split("private func submitComposer", 1)[1].split("private func composerScopeIsCurrent", 1)[0]
assert "return" in dispatch and "await sendText(" not in dispatch and "await sendPhoto(" not in dispatch
store = (source / "State/BookingStore.swift").read_text()
normal_store, guest_store = variant(store, False), variant(store, True)
assert "pilotGuestDeadline" not in normal_store and "clearPilotGuest()" not in normal_store
assert "let created = try await chatService.send" not in guest_store
assert "let created = try await chatService.sendPhoto" not in guest_store
assert "try await chatService.send(" in normal_store and "try await chatService.sendPhoto(" in normal_store
assert "func installPilotGuest(" in guest_store and "pilotAccessEnded(error)" in guest_store
assert "pilotExpiryTask?.cancel()" in guest_store and "self.clearPilotGuest()" in guest_store
assert "clearPilotGuest(); throw error" in guest_store and "purgeLocalBooking(id: session.id)" in guest_store
assert "loadFromStorage()" not in guest_store.split("init() {", 1)[1].split("}", 1)[0]
assert "BookingSessionVault.save" not in guest_store.split("private func persist() {", 1)[1].split("}", 1)[0]
assert "SecureField(" in pilot and "print(" not in pilot and "Logger(" not in pilot
assert "AppConfig.apiBaseURL.absoluteString" in pilot and "https://kepler-pilot.iumrah.app" in pilot
assert '"x-booking-token": token' in pilot and "booking.booking.id == id" in pilot and "trip.trip.bookingID == id" in pilot
assert "TextField(copy.prepare, text: $text, axis: .vertical)" in pilot
for forbidden in ("bookings.send(", ".sendPhoto(", "UNUserNotificationCenter", "IumrahAIConnection", "URLSession", ".post("):
    assert forbidden not in pilot, forbidden
assert "AppStorage(wrappedValue: false, scope.enabledKey)" in pilot
assert "enabled && visible" in pilot and "scene == .active" in pilot
assert "context.current(item)" in pilot and "stage = .withdrawn" in pilot
assert "bookings.cachedItinerary(" in pilot and "bookings.itineraryOffline" in pilot
assert "IumrahFlightIntelligencePolicy.isFresh(" in pilot
assert "observer" in pilot and "snapshot.presentation == .actual(.travel)" in pilot
assert "account.bearerToken" in pilot and "bookings.journeySessions(accountToken: token)" in pilot
assert "UserDefaults.standard.set(" not in pilot
copy = (travel / "IumrahAITravelCopy.swift").read_text()
enum = (source / "AppShell/AppSettingsStore.swift").read_text().split("enum Language:", 1)[1].split("var id:", 1)[0]
languages = re.findall(r"case (\w+) = ", enum)
assert languages and all(f"case .{name}: return " in copy for name in languages)
assert "if reason.confirmed" in copy and "if reason.confirmed" in pilot
assert "IumrahTravelContextPolicy.zone" in copy and "language.isRightToLeft" in copy
print(f"PASS static: pilot isolation, read-only Care draft, opt-in, freshness gates, all {len(languages)} languages")

if not shutil.which("swiftc"):
    print("SKIP native behavior: swiftc unavailable")
else:
    with tempfile.TemporaryDirectory() as tmp:
        binary = Path(tmp) / "transfer"
        subprocess.run(["swiftc", "-D", "IUMRAH_AI_PILOT", "-parse-as-library",
                        source / "Core/IumrahJourneyState.swift", source / "Core/IumrahFlightIntelligencePolicy.swift",
                        travel / "IumrahAITransferPolicy.swift", travel / "IumrahAIPilotAccess.swift", root / "Tests/IumrahAITransferPolicySmoke.swift",
                        "-o", binary], check=True)
        subprocess.run([binary], check=True)
