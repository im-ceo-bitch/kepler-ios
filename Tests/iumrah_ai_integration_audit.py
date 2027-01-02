"""Offline contract and Swift freshness checks. This cannot execute a SwiftUI transition."""
from pathlib import Path
import re, sys, tempfile, subprocess
root=Path(__file__).resolve().parents[1]
def read(name): return next((root/'Sources').rglob(name+'.swift')).read_text()
care=read('CareHomeView')
assert 'showTeam = route.id == nil' in care and 'aiCareID05 = route.id' in care
assert 'requestedChatRevision == nil' in care and 'bookings.canUseCareChat(for: id)' in care
assert 'if !observer && !aiSuppressed' in care and 'openTeam: { showTeam = true }' in care
photo=read('BookingStore').split('func chatAttachmentData(')[1].split('\n    }')[0]
assert 'Data(contentsOf:' not in photo and '.write(to:' not in photo
assert photo.index('careHeaders(for:') < photo.index('chatService.loadAttachment') < photo.index('generation == chatAuthGeneration')
assert 'try Task.checkCancellation()' in photo
print('PASS static: pilot Care route without ID, staff priority, observer gating, no offline attachment read and post-await scope checks')
store=read('SmartConfiguratorStore')
flow=read('SmartConfiguratorFlow')
journey=read('JourneyStore')
days=re.search(r'static let allowedDays = (\[.*?\])',store)[1]
if len(sys.argv)>1:
    rust=(Path(sys.argv[1])/'crates/package/src/lib.rs').read_text().split('pub fn smart_query(')[1].split('\n')[0]
    options=re.search(r'durationDays.*?Some\(([0-9|]+)\)',rust)[1].split('|')
    assert [int(s) for s in options]==[int(s) for s in days.strip('[]').split(',')]
assert store.index('guard SmartConfiguratorPreferences.allowedDays.contains(p.duration)') < store.index('source: "published"') < store.index('source: "data"')
assert 'ForEach(SmartConfiguratorPreferences.allowedDays' in flow and 'if store.reusableReview' in flow
assert 'wasAssembled: store.reusableReview' in flow
assert 'assembledPreferences == preferences && reviewReady && result?.hasFreshLocalQuote == true' in store
assert 'cached.rateError == nil' in read('NuiteeHotelService')
fresh=journey.split('var hasFreshLocalQuote: Bool {')[1].split('\n    }')[0]
code='''
import Foundation
struct Quote { let tripSummary: Int? = 1; let bookingAllowed = true }
struct Scenario {
 var usesLocalJourney = true
 var completedQuoteAt: Date? = Date()
 var completedQuoteKey: String? = "local|request|3"
 var localBookingInputKey = "request"
 var packageQuoteRevision: UInt64 = 3
 var hasFinalGeneratorQuote = true
 var quote: Quote? = Quote()
 var fresh: Bool { '''+fresh+'''
 }
}
let options = '''+days+'''
precondition(options == [3,7,10,14,20,25] && !options.contains(5))
var x = Scenario()
precondition(x.fresh)
x.completedQuoteAt = Date().addingTimeInterval(-301)
precondition(!x.fresh)
x.completedQuoteAt = Date().addingTimeInterval(60)
precondition(!x.fresh)
x.completedQuoteAt = Date()
x.packageQuoteRevision += 1
precondition(!x.fresh)
x.packageQuoteRevision -= 1
x.localBookingInputKey = "another"
precondition(!x.fresh)
x.localBookingInputKey = "request"
x.quote = nil
precondition(!x.fresh)
print("PASS Swift Smart duration options, freshness, clock rollback, new revision, changed input and missing quote")
'''
with tempfile.TemporaryDirectory() as d:
    main=Path(d)/'main.swift'
    main.write_text(code)
    subprocess.run(['swiftc','-swift-version','5',main,'-o',Path(d)/'check'],check=True)
    subprocess.run([Path(d)/'check'],check=True)
