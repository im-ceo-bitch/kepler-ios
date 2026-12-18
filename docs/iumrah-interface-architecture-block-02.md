# iumrah Interface Architecture 1.0 — Block 02: Navigation & App Shell

Cumulative Beta Update over the user's supplied kepler-ios-main 2(9).zip and Block 01 foundation. Scope: SwiftUI presentation, navigation and layout, not backend/provider/payment changes.

## Navigation contract

- Exactly five durable native TabView identities in every real journey phase: Home, Hotels, Trips, Care, Profile. Localized tab titles and invariant symbols. Trip selection/account scope can reset private stacks but changing phase does not forcibly select Home. The real profile remains reachable in every journey phase. The existing iPad split-view host is retained.
- Flights and Documents are scoped contextual destinations rather than replacements for two primary tabs. Notification, flight widget, external booking and adaptive-page routes retain the exact requested booking ID. Before opening an operational screen, resolve it only against BookingStore.journeySessions(accountToken:). Do not infer a positive lifecycle state or generate a booking. The previously phase-specific pages retain their operational panels, tracking/baggage/airport, preparation, passport and payment actions without the large repeated brand header. When no phase-specific page exists, reuse the existing authorized flight-details/wallet screen; missing/revoked access shows the real unavailable state. Account changes dismiss contextual navigation. Native close/navigation back returns to the previous primary tab; a cross-tab contextual action dismisses and selects its primary tab.
- Existing deep-link, guided search, saved package, support and eSIM entry points are preserved. The old explicit legacy-flow covers remain, with a compact close control.
- Existing tab bar renderer stays native. Common internal navigation modifier and selected core push destinations explicitly hide the native tab bar; no custom overlay replacement is added. Full page-specific audit remains part of subsequent blocks.

## Signature header and discovery navigation

- Root scroll and app navigation hosts use black top-safe-area backing with light content body. Removed Home's full light safe-area background and ineffective one-point masking overlays. The black header is scrollable, never an extra pinned masthead.
- Shared horizontal capsule carousel replaces the old grid and overflow menu. Native IumrahGlassGroup + IumrahGlassModifier use Apple's GlassEffectContainer/glassEffect on iOS 26 when available and solid semantic fallback otherwise. All actions remain visible through horizontal scrolling; active selection is surfaced visually and in accessibility, Reduce Motion disables scroll animation.
- Home and Hotels share the discovery masthead and actual routes; Home retains the guided flight entry and shortcut to published packages. Home's search sits directly after the black header, before Family, so its original intentional search overlap cannot obscure the family card. Existing animated search, world-dots map, brand image, included services and rewards remain.
- Airport board has a compact native toolbar, no repeated wordmark/title, smaller airport summary, unchanged favorite, airport picker, live data, filters and source notice. It and its pushed flight details hide the tab bar.

## Sidebar

- Retains NavigationOverlayKit motion, blur and edge-drag; uses a light native SwiftUI regularMaterial, opaque white under Reduce Transparency.
- Fixed brand and close row, scrollable grouped navigation/services/personal list, safe-area footer with opaque Create Trip CTA. Consistent SF Pro row sizes, symbols and active tab highlight. No absolute bottom padding or overlapping floating button. Top safe-area masking accounts for the existing white status glyph policy.
- Main tabs, airport, family, guide, prayer, eSIM, saved, notification, history, recent resume, language and appearance actions use their existing destinations. Trip status only reflects real authorized sessions or an actual sync issue. No customer-facing phase-preview controls. Pinned and collapsed groups use authorized sessions; duplicate pinned entries are excluded from groups, and saved offers open their existing archive instead of listing unscoped receipts. Main tab and drawer navigation labels cover the eight supported app languages. Existing service/body translations outside the navigation shell are not fully rewritten.
- No modifications to the package library, server, API transport, payment, booking mutation, signing or CI workflow.

## Verification

Run from the repo root:
- python Tests/iumrah_interface_foundation_smoke.py
- python Tests/iumrah_native_liquid_glass_smoke.py
- python Tests/iumrah_navigation_shell_smoke.py
- python Tests/iumrah_native_composer_integration_smoke.py

All four passed in the workspace. The following older source tests fail at the same pre-existing assertions in the original input ZIP: home_direct_flights, home_experience_v2, home_storefront, native_components_integration. They were not rewritten merely to pass. The dashboard_cache, guest_room_reprice and home_dual_selection tests require swiftc, unavailable here. No Xcode build, Swift typecheck or device screenshot was possible; do not treat source checks as a build result.

Required device acceptance:
1. iPhone with Dynamic Island and compact iPhone: black top safe area on all five roots, no logo clipping, complete white status glyphs on black, no unwanted gap or fixed masthead.
2. iOS 26+ light/dark themes, Reduce Transparency and Reduce Motion: genuine responsive Liquid Glass caps, fallback solid surfaces, active capsule readable, horizontal swipes reach every route, native bottom bar selection and safe-area behavior.
3. Every journey lifecycle state and pending/unavailable status: exactly five tabs, same order/labels/icons; switch selected journey while staying on the current primary tab; verify no stale account/booking details.
4. Real notification links for flight/documents: correct ID, provider status, wallet authentication, flight detail, passport/payment route, close/back and cross-tab selection. Verify inaccessible IDs cannot open operational content.
5. Sidebar portrait, short viewport, large Dynamic Type, RTL and iPad split width: close/header/CTA visible; scrolling reaches final row; no clipped or overlapping items. Verify pinned/grouped bookings and recent/saved routes, guest and signed-in modes.
6. Home: search directly below header; expand/collapse and continue into original guided flight/hotel flow; family card and package shortcut unaffected; bottom bar never blocks the final usable controls.
7. Airport: one title, live/saved/source states, filters, search, favorite and flight detail. Verify native Back and bottom-bar restoration.
8. Full detail-screen typography/geometry and contrast, including legacy global status style on light internal sheets, are part of Blocks 03–06 and require physical-device verification.

Deployment: use one cumulative ZIP named iumrah-beta-update-interface-architecture-block-02.zip with repo-relative paths and the existing apply-beta-update workflow. It can be applied over the input base or Block 01.
