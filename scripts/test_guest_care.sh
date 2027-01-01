#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc Sources/Core/IumrahSeamlessBookingPolicy.swift Tests/IumrahGuestCarePolicySmoke.swift -o "$tmp/care"
"$tmp/care"
# Observation requires macOS 14. Swift 6.2 on Linux ships a dynamic
# Observation runtime with an unresolved threading symbol, so link statically there.
case "$(uname -s)" in
  Darwin) care_flags=(-target "$(uname -m)-apple-macosx14.0") ;;
  Linux) care_flags=(-static-stdlib) ;;
  *) care_flags=() ;;
esac
swiftc "${care_flags[@]}" Sources/Views/Chat/IumrahCareContacts.swift Tests/IumrahCareContactsSmoke.swift -o "$tmp/contacts"
"$tmp/contacts"
python3 - <<'PY2'
from pathlib import Path
r=Path('Sources')
store=(r/'State/BookingStore.swift').read_text()
care=(r/'Views/Tabs/CareHomeView.swift').read_text()
chat=(r/'Views/Chat/BookingChatView.swift').read_text()
root=(r/'Views/RootView.swift').read_text()
request=(r/'Views/Home/IumrahCareRequestView.swift').read_text()
assert 'IumrahNativeTabPage(.support' in care and 'bookings.refreshAll()' not in care
assert 'contacts.consultantURL' in request and 'loadCarePhone()' not in request
assert 'syncPushSubscriptions(' not in chat and 'loadCareProfile()' not in chat
assert 'var canUseCareChat: Bool { defaultCareChatKey != nil }' in store
assert 'careScope(for: session) == bookingID' in store and '["x-booking-token": session.accessToken]' in store
assert 'guard !hasCareAccount else' not in store
assert 'registerBookingPushes(token:' in store and 'pushHeaderCandidates(for: session)' in store
assert 'BookingChatView(bookingID: key, initialDraft: inquiry).id(key)' in care and 'BookingChatView(bookingID: "account")' not in care
assert 'bookings.canUseCareChat(for: requestedBookingID)' in chat
assert 'bookings.careChatKey(for: event) == bookingID' in chat
assert 'bookings.careChatKey(for: event)' in root
assert 'chatCacheKey(for: bookingID) == key' in store
print('PASS: static integration of guest chat, push registration, payload routing, credential-scoped cache')
PY2
