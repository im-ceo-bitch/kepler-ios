# iumrah Home Experience 2.0 — repository patch

Base: `kepler-ios-main 3.zip` with the previously delivered stabilization 01–02, brand normalization, and Home Storefront v1 changes applied locally. This patch is for the same repository, after those changes. It neither changes Xcode workflow/signing nor deploys the server. No production verification is claimed.

## Implemented
- Home order: journey search, two existing direct-flight boards, one completely black automatic planner card (original `IumrahOrbitV5`), Why iumrah, contextual account/booking/notification elements, planning/services/available packages/destinations, bonuses/offers, preference management, recent activity, full-width brand footer.
- Standard editorial card geometry is 32 pt radius, 192 pt media and 192 pt base text panel (Dynamic Type scales the panel), shared viewport width; activity cards use the same component at 70% width and height, same radius. Flight cards retain functional flight layout, with 32 pt radius. Long text is line-limited, full text is available to VoiceOver and details screens; actual Dynamic Type and rendering need device tests.
- Native SF Symbols for section headings and relevant rows; no additional icon dependency.
- Automatic planner, audio guide and loyalty benefits display labels use a common eight-language table. Audio narration screen uses its existing ten-language guide-language enum. New footer/sidebar phrases have explicit translations in the eight app languages; other older descriptions may still use the existing fallback path when translations are missing.
- Reuses original photos, native animated world map, logo, and published team directory. The footer selects up to three active, public, non-owner guide profiles. No fabricated photos, names or personal contacts. Profile sheet reuses public bio, languages, experience and support route. Geographical labels identify service regions rather than claiming office addresses. Map markers are not placed without a verified projection. The requested team heading remains exactly `the iumrah team`.
- Footer links open existing service screens, support, verified in-app policy screens (refund, privacy, payment security), phone, Telegram, email and listed web domains. A separate Terms of Use destination was not found in the supplied repository, so no guessed link is included.
- Compact iPhone drawer no longer duplicates primary tabs. Existing saved journeys, recent activity shortcut, recommendation controls, account data, balance, benefits, referrals, notifications, language, appearance, security, audio guide, mobile internet, help and sharing. Authentication-gated screens are only offered to signed-in users. Regular-width iPad/Mac split navigation retained. A separate currency control and dedicated document vault were not added: no matching independent existing screen was identified. The existing account data screen is reused.
- Original flight selection, booking and supplier contracts remain unchanged. Existing Telegram integration and account preferences retain entry points. Removed duplicate planner promotion and redundant home marketing cards; existing feature destinations preserved.

## Verification
- `swiftc -frontend -parse` all 361 Swift files: pass (Linux syntax only, not Xcode compilation).
- `Tests/iumrah_home_storefront_smoke.py`: 10/10 static contracts (historical layout expectations updated to the approved design).
- `Tests/iumrah_home_experience_v2_smoke.py`: pass, including executable Swift localization/geometry checks (stubbed localization fallback, real shared geometry and service labels) and static route/asset/layout checks.
- `Tests/iumrah_home_direct_flights_smoke.py`: pass, executable 354-leg projection; updated only explicit Home ordering contract.
- `Tests/iumrah_home_dual_selection_smoke.py`: pass, executable compatible selection and hotel handoff checks.
- `Tests/iumrah_dashboard_cache_smoke.py`: pass.
- `git diff --check`: pass.
- Existing `Tests/iumrah_guest_room_reprice_smoke.py` fails to compile its isolated mock because `invalidateLocalJourneyQuote()` is not present in the mock. This patch does not change those production hotel files or that test. Not a newly verified real-world hotel failure.
- Full iOS/Xcode build, device rendering and production team endpoint must still be verified. No changes to Apple bundle ID, build workflow, server or signing.
