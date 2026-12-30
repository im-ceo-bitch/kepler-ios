# iUmrah Engineering Stabilization — Blocks 01–02, iteration 1

Base: `kepler-ios-main 3.zip`. Date: 2026-12-06. Status: review / CI candidate, NOT a verified production release. This is a root-relative additive overlay, not a full checkout. No existing files were deleted. No signing, release workflow, pricing policy, live services, or assets were modified.

## Implemented

- Centralized HTTP request construction, validation, response decoding in `APITransport.swift`; preserved APIClient public method signatures, origin/redirect policy, timeout configuration, authorization and referral handling. Empty error code no longer suppresses a useful server message. Preserve existing signed query bytes while encoding appended query values separately (including literal plus).
- Include child ages in local quote fingerprint and invalidate memoized key when they change. Revalidate room responses against existing `NuiteeRateScope` (dates, adults, children, contradictory hotel IDs; legacy omitted hotel ID remains supported). Reject invalid stay/occupancy inputs, discard responses when the user edited a selection or the trip revision changed, or task was cancelled. Shared `matchesPricingSelection` checks room, city, hotel, rate, occupancy, dates, meals and pending state. Existing server-authoritative pricing and legacy compatibility retained.
- Move hotel gallery/viewer to `HotelGalleryView.swift`, traveler form/country helpers to `TravelerFormEditorSheet.swift`. Extracted bodies verified byte-for-byte against original (only traveler editor access changed from private to internal). No design or flow redesign. `project.yml` auto-discovers Sources.
- Reconcile 14 previously failing static checks with current client routing, component ownership, verified-contact exchange, hotel data flow and shared quote wrapper. Retain unresolved assertions; no skips or forced success. Telegram surface assertion updated, but endpoint compatibility remains an explicit failing check. These source-contract changes are not evidence of 14 runtime bugs fixed.
- `npm test` now runs BOTH static and runtime suites even if static fails, with nonzero final exit for any failing suite. Added transport and pricing regression tests to existing preflight; expanded Nuitee scope fixtures.

## Verification

| Check | Result |
|---|---|
| TypeScript `npm run typecheck` | PASS |
| Node static contract suite | 136/152 pass; 16 fail (baseline 122/152 pass; 30 fail) |
| Legacy PackageEngine runtime suite | 71/71 pass |
| `test_api_transport.sh` (real transport/config source) | 22/22 pass |
| `test_all_configurator_pricing.sh` (real pricing/selection models with Linux framework/transport stubs) | 42/42 pass |
| Nuitee snapshot fixture tests | PASS, including wrong hotel, dates, occupancy and missing child echo |
| `ci_preflight.py` | PASS: 359 Swift files parsed, 409 language switches checked, 96 assets/plists validated |
| `npm test` overall | FAIL, intentionally preserved due to unresolved static checks |

The two pre-existing unassigned asset warnings remain: TelegramIntegrationHero.jpg and iumrah-flights-home-card.jpg. No deletion without visual validation. Full iOS semantic compilation, signing, simulator/device UX, live API and performance measurements not available in this Linux environment. Swift parse is not an Xcode build.

## Outstanding contract failures (16)

The following names come from the final actual test run. They are NOT automatically equivalent to 16 runtime bugs. Some reflect historic UI contracts; others require verifying real deployed service behavior or current product specification. Keep red until resolved with evidence.

- test/aviasales-data-contract.test.mjs
- booking status is passport-first and gates later fulfillment stages
- Booking and status switch in place with one native compact segmented control
- Care chat composer stays compact and maps authorization failures
- Bookings empty state keeps the Explore packages button declaration
- panoramic hotel photos are constrained by the card viewport and the meal UI remains intact
- home configurator keeps its white card, CTA and the actual search navigation
- deployment requires and installs the DevSMS secret before health passes
- test/generator-production-pricing.test.mjs
- iOS exposes Telegram booking connection on Home, Account, Booking and completion surfaces
- five root tabs use shared height and do not paint white status-bar safe area
- header chrome uses only native glass rendering, and root CTA/search are opaque capsules
- hotel discovery has separate real searches and never invents a multi-room price
- booking and support feature functional hero capsules
- the installed Services carousel and full screen survive the fix with every app language
- all primary tabs center the same brand row, with flat lower edge outside Home

## Release blockers / remaining scope

- Active production backend snapshot is missing: `Backend/UnifiedDeploySnapshot/business-v10.tar.gz`, `SHA256SUMS`, `prepare-existing-config.py` are required by the existing deploy workflow. The checked-in PackageEngine is a legacy adapter; successful local tests do not establish production backend health. Do not deploy it as a substitute. Telegram and DevSMS production contracts need the matching actual backend source.
- Historical passport-first, configurator/booking screens, header and carousel requirements need reconciliation against the approved current product UX and verification on iOS. Do not revert UI to satisfy historic regex assertions. Additional large-file and dead-code cleanup requires real compile and regression coverage; this iteration does not claim complete removal of technical debt.
- Run actual Xcode build / TestFlight workflow on a review branch before production use. Overlay matches the existing `iumrah-beta-update-*.zip` naming and root-relative patch layout; no live deployment performed.
- Blocks 03–05 not undertaken. Blocks 01–02 have substantive implemented changes but cannot be signed off as fully complete with the above unresolved gates.
