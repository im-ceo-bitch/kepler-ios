# iumrah Interface Architecture 1.0 — Block 03 / Discovery Experience

Implementation checkpoint on top of Blocks 01 and 02. Product scope remains discovery and selection: unchanged backend, pricing, booking contracts, supplier models, assets, authentication, navigation shell and build pipeline. This checkpoint is not a release ZIP. The user asked for a single cumulative update after Block 06.

## Implemented

- Discovery presentation layer: shared semantic content filter capsules, loading/empty/error cards, accessible choice cards, opaque native safe-area action area, and existing Foundation field surfaces (56pt minimum field/CTA, 44pt minimum target, 28pt continuous content cards, 30pt search silhouette). Real native Liquid Glass only through the established guarded chrome/search API; ordinary data cards remain opaque.
- Home: primary animated search sits immediately after the existing graphite masthead with its intended overlap. Original animation and map assets remain. Main content stacks uniformly; family entry is a localized compact navigational card, not a second header. Existing bonus and package-inclusions sections are preserved. Published packages and duration chips share the same appearance. The package section uses the selected locale for date/currency presentation and existing localization helpers with English fallback; no changes to eligibility, ranking, source, price, or request.
- Catalogs: applied search context visible in the collapsed hotel/flight summary. Standard input surfaces for hotel, airport, date, passenger, child age, room and cabin controls; native search field with existing binding. Search transitions, family configuration, saved hotels, and all underlying catalogue calls remain.
- Hotels: flexible full-width photo-first result card replacing 232pt fixed split card, real verified-photo pipeline retained; independent native open, favorite, and share actions. Rating displayed only when supported by review count; real price, freshness, and room/guest scope retained. Distinct loading, error/retry, saved-empty, no-match, and rate-availability states. Guided room selection and room details use unified card and safe-area action treatment; legacy hotel selection/detail entry also follows shared styles.
- Flights: shared card allows long airline/pricing text and dynamic route layout; estimated arrivals remain explicitly identified. Three-way state handling with filter reset and compatible-return guidance, real airline/stop/sort/date controls, original fare chart and itinerary calculations untouched. The "all tickets" terminal card grows rather than clips. Guided leg selection retains explicit existing confirmation and source compatibility.
- Guide and transfer: shared date/party forms, same guide/team profile data and availability guard, explicit no-match/retry messages, accessible auto-assignment choice and consistent CTA. Retain VIP dark presentation, vehicle animation, capacity checks, Haramain controls and real service quote; fixed footer uses safe-area reservation in standalone transfer flow.
- Manual package: single component-section title, shared selected/missing card treatment, explicit “price not calculated” before a quote exists instead of a misleading $0, same estimate/final-price checks and existing booking eligibility guard.
- Smart and standard configurator: selection UI uses shared Foundation choice cards, accessibility-size one-column grids, semantic step progress and opaque action footer; existing orbit animation, generation flow, review/replace logic, history and step guards preserved. Static progress icons are opaque instead of incidental glass. Legacy trip builder uses the same action footer.
- Language: newly changed strings in existing RU/EN/UZ/UZ-Cyrl helpers and fully localized family card / main navigation labels. Full translation of all legacy internal pages is not claimed; existing fallback rules remain.

## Verification

Five source-contract smoke tests pass:
- Tests/iumrah_interface_foundation_smoke.py
- Tests/iumrah_native_liquid_glass_smoke.py
- Tests/iumrah_navigation_shell_smoke.py
- Tests/iumrah_native_composer_integration_smoke.py
- Tests/iumrah_discovery_experience_smoke.py

Compared the prior Block 02 working source (overlay archive + original base) to current source. Exact unchanged sections: hotel save-rate freshness guard and photo task, hotel room allocation and search commit, flight clock, guide selection/load, published-package eligibility and ranking, manual package quote calculation, transfer interaction/pricing implementation. No Backend, resource, project or workflow modification in this block.

Known baseline caveats: four old source tests (home_direct_flights, home_experience_v2, home_storefront, native_components_integration) fail at the previously known assertions; not rewritten merely to pass. Three other tests require swiftc (dashboard_cache, guest_room_reprice, home_dual_selection). Linux workspace has neither swiftc nor Xcode. A compiled iOS build, simulator/device screenshots, accessibility rendering, performance and animation acceptance have not been verified. This is not a production build claim.

## Device acceptance for Block 06

1. Compact 320/375pt and larger iPhone; light/dark; long hotel names, stars, actual photos, stale prices and room unavailability; all detail buttons, favorites and share are individually accessible.
2. Five-tab root, safe-area black header and original horizontal navigation capsules; open/close Home search and edit dates/passengers with keyboard, switch catalogs, return from detail. Verify no overlap and visible status glyphs.
3. Dynamic Type including accessibility sizes and RTL: wrapping labels, route/option stacking, 44pt hit targets, reachable actions, no clipping under footer/tab bar, native glass under normal conditions and appropriate fallback for Reduce Transparency.
4. Use real supplier data and failure states: load/search/empty, date/cabin/airline filters, compatibility, full round-trip fare versus per-leg fare, exact price scope, stale rate refresh, selection/cancellation, family room/child age validation, guide and transfer capacity.
5. Both Smart and ordinary trip builder, first launch/resume and edits; real progress, review enablement, quote gate, cancellation and navigation. Verify preserved orbit, map and search animation with Reduce Motion enabled and disabled.

Next: Block 04 — Booking & Travel Experience. Block 05 Account & Services. Block 06 Global QA and final cumulative update covering 01–06.
