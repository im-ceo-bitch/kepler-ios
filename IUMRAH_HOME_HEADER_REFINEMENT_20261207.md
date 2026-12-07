# iumrah — Home, Sidebar & Header refinement

Base: original repository with the previously issued stabilization, brand, Home v1/v2/v3, native navigation/splash, native Liquid Glass, composer and composer build-fix patches applied in order. Install this delta after those updates.

- Home search starts expanded. Remove the saved-trip shortcut and Telegram notifications promotion from the active Home layout; retain their destinations in Account/Bookings/Sidebar. Existing search collapse on explicit navigation remains.
- Sidebar: 1.7× wordmark bounds (112×38 → 190.4×64.6 pt, constrained by available width), translated tagline, exact Umrah Guide name, stronger primary/section weights, no top overflow/close buttons, single full-width text CTA. Existing edge/dismiss gestures and outside-tap/VoiceOver escape remain. Library gains backward-compatible font-weight parameters only; motion code is unchanged.
- Shared black header buttons use one fixed 44×44 pt label and Apple's interactive regular glassEffect on a circle. Identical 19 pt medium symbols; 6 pt gap between trailing controls. No custom border, tint, blur, shadow or duplicate glass layer. Older iOS: solid circle. Root masthead, compact pinned bar, journey and final package header use this shared control. Header category pills are intentionally unchanged (selection controls, not the three circular icons).
- No changes to workflow, signing, backend, app identifier, Home style or composer build fix.

Verification: Swift parser on all 8 edited Swift files, portable NavigationOverlayKit motion tests (16/16), 8 integration/behavior smoke scripts (Home storefront 12/12, Home v2, header glass, native overlay integration, composer, direct/dual flights, dashboard cache). Updated old source assertions to reflect intended removal of redundant shortcuts and existing v3 geometry. These tests are not an iOS SDK build; Xcode compilation and on-device appearance must be confirmed.
