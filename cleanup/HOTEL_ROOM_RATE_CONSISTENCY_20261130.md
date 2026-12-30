# Hotel room rate consistency — 2026-11-30

## Scope
Overlay for `kepler-ios-main 11.zip`. This changes the iOS client only. Upload this single ZIP at the root of the existing repository using the existing `Apply iumrah Beta ZIP update` workflow. After it applies, run the existing TestFlight workflow. No signing, provisioning profiles, migrations, pricing formulas, or deployment workflow changes.

## Root cause and invariants
- The catalogue previously published `/hotels` minimum-only values, while detail independently loaded `/rates`. A minimum is not a full room offer. The catalogue now publishes the lowest valid **actual** room offer from the same `/api/package/nuitee/rates` snapshot used by the detail page.
- Exact in-memory snapshot identity: property ID, check-in/out ISO local days, adults, children ages. The service verifies dates/adults and property/children when echoed by the backend. Legacy responses without these two echo fields remain supported. The cache holds full offers only in memory and joins concurrent requests for the same key. Language changes do not discard monetary offers. The initial request uses the selected language; fallback may be English.
- A valid offer must have a nonempty real offer ID, positive finite USD total. No synthetic rooms or prices. An unmapped room ID does not erase the original valid offer. A corrupt sibling rate no longer invalidates the entire response. Missing/invalid rates are not confirmed sold-out. Explicit confirmed empty invalidates the previous minimum.
- Detail loads existing offers first; the same-scope refresh failure retains them, visibly marks them as last received, and prevents stale selection. Selection requires same key, valid rate and a successful snapshot received less than 5 minutes ago. This is a client refresh window, not a guarantee of upstream offer validity. Existing final booking validation remains authoritative.
- The initial 12 properties and newly visible cards receive prices progressively in groups of three. Filtering does not reorder existing cards. This intentionally sacrifices instant minimum-only prices to guarantee that displayed prices are backed by actual returned room offers. Provider rate-limit stops the catalogue queue; targeted retry and explicit refresh remain available.
- List price caches are stay-scoped and old responses cannot replace newer detail minima. The catalogue labels retained/aged prices as last price on render. The supplier may legitimately change prices or availability after a refresh.

## Verification
- Real Swift executable snapshot tests: shared list/detail offer and price, concurrent request deduplication, age, exact property and child scope, malformed sibling, unsuccessful refresh retention, confirmed sold-out.
- Real extracted catalogue model with mocked service: first 12, visible-card pricing, no minimum-only batch requests, child occupancy, local filters, retries, unavailability and stable metadata.
- Existing pagination/compatibility, review cache, room title, image fingerprint, source regression guards passed.
- Swift service/model type-check on Linux with API/settings stubs; repository preflight parsed all 356 Swift files and checked 409 language switches and 96 assets/plists. New executable tests are now called by TestFlight preflight.
- Two unrelated pre-existing unassigned asset warnings: TelegramIntegrationHero.jpg and iumrah-flights-home-card.jpg.

## Remaining production verification
The supplied ZIP does not contain `Backend/UnifiedDeploySnapshot/business-v10.tar.gz` or `Backend/UnifiedDeploySnapshot/SHA256SUMS`, which the current deploy workflow requires. The `Backend/PackageEngine` TypeScript adapter is not the complete unified deployment source. No production backend changes were made; do not deploy the legacy adapter as a substitute. The production API and actual Nuitee offer validity have not been verified. macOS/Xcode signing and real iPhone TestFlight validation have not been run in this Linux environment. For a full server audit, obtain the actual deployed Business/Unified Backend source; verify supplier rates contract, hotel ID/occupancy echo, confirmed-empty semantics and offer expiry.
