#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
from pathlib import Path
root=Path('Sources')
b=(root/'Views/Tabs/BookingsHomeView.swift').read_text()
a=(root/'AppShell/IumrahAccountView.swift').read_text()
l=(root/'App/IumrahLaunchExperience.swift').read_text()
s=(root/'App/IumrahSignatureLaunchLayer.swift').read_text()
r=(root/'Views/Booking/IumrahBookingAccessCard.swift').read_text()
store=(root/'State/BookingStore.swift').read_text()
e=b.split('private var emptyBookingHome: some View {',1)[1].split('// MARK: - Shared helpers',1)[0]
controls=b.split('private func bookingControls(',1)[1].split('// MARK: - Booking progress',1)[0]
active,empty=controls.split('        } else {\n            IumrahHeaderPills(',1)
checks={
 'empty state skips obsolete promo modules':all(x not in e for x in ['emptyConfiguratorCard','emptyCareCard','IumrahTelegramEntryCard','explorePackagesButton']),
 'new trip CTA performs existing action':'startNewTrip()' in e,
 'exactly one verified booking destination': b.count('IumrahFindBookingView()') == 1 and 'initiallyExpanded: true' in r,
 'one saved journeys destination': b.count('SavedJourneysView()') == 1,
 'guest actions in header only': all(x in empty for x in ['startNewTrip()', 'discoveryDestination = .find', 'discoveryDestination = .saved']) and all(x not in e for x in ['IumrahFindBookingView', 'SavedJourneysView', 'NavigationLink']),
 'signed-in active trips keep both actions': all(x in active for x in ['discoveryDestination = .find', 'discoveryDestination = .saved']),
 'archive contextual, never a shortcut capsule': 'clock.arrow.circlepath' not in controls and 'if trips.hasPastTrips {' in b and 'case .pastTrips: IumrahTripsHistoryView' in b,
 'account no longer duplicates Trips links': 'IumrahFindBookingView()' not in a and 'SavedJourneysView()' not in a,
 'native Trips with no tab-triggered global refresh': 'IumrahNativeTabPage(.trips' in b and '.task(id: activeTab' not in b and 'bookings.refreshAll()' not in b and b.count('await bookings.refreshTrips()') == 1,
 'existing OTP access preserved':'startEmailLogin(' in r and 'confirmPhoneLogin(' in r,
 'static splash':'TimelineView' not in s and 'IumrahSignatureLaunchLayer()' in l,
 'one cancellable splash interval':l.count('Task.sleep') == 1 and 'SplashTiming.minimumDuration' in l and 'if !reduceMotion' in l,
 'no duplicate launch effects': 'IumrahLaunchGate.claim()' in l and 'CHHapticEngine' not in l and 'NativeLaunchMark(' in s,
 'cold links preserved':'onOpenURL' in l and 'onContinueUserActivity' in l,
 'network failure is not empty': 'accountTripsRestoreState == .failed' in b and 'accountTripsRestoreState = .failed' in store,
 'server response distinguished from empty list': 'accountTripsRestoreState = failedTripDetails ? .failed : .loaded' in store,
}
for label,passed in checks.items(): print(('PASS' if passed else 'FAIL')+': '+label)
assert all(checks.values())
PY
