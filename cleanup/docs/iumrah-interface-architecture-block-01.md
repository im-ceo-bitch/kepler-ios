# iumrah Interface Architecture 1.0 — Block 01 / Design System Foundation

Baseline: user-provided kepler-ios-main 2(9).zip, archive commit cadee595bd6a3c0b6b8020aaae315e50f076b97e (2026-12-18).

## Scope
Presentation-only migration on the current SwiftUI project. No backend, app identity,
signing, endpoints, pricing, booking state machine, navigation routes or asset changes.
Block 02 will handle app shell/safe-area, permanent five-tab navigation, horizontal
header capsule carousel, screen-level navigation and sidebar redesign. Block 01
deliberately does not implement those yet.

## One foundation
- `IumrahFoundation` owns geometry; `IumrahDesign` retains compatibility aliases.
- Page 20 pt, card inset 20 pt, card spacing 16 pt, section spacing 32 pt.
- Cards 28 pt, signature hero 30 pt; buttons/fields minimum 56 pt, chrome min 44 pt.
- SF Pro (system default) semantic Dynamic Type roles; explicit Rounded typography
  migrated across Sources. Existing Arabic/custom script fonts, monospaced numerical
  formatting, original wordmark and branded artwork remain intact.
- Light #F2F2F7 page/raised, white content surface; adaptive dark surfaces;
  #111111 signature header and main light-mode CTA. Neutral category icon roles;
  genuine warning/pending/success/error roles retain meaningful state colors.
  Existing special illustrations/brand assets and remaining screen-local colors
  are preserved for later screen migrations.
- Common card renderer with adaptive border and optional elevation.

## Component API
- `IumrahPrimaryButtonStyle()`: opaque adaptive black/white capsule.
- `IumrahSecondaryButtonStyle()`: opaque neutral capsule.
- `IumrahActionButtonStyle(appearance: .outline/.tertiary/.destructive)`:
  compact/full-width variants; no changes to target actions.
- `IumrahGlassActionButtonStyle()`: contextual glass capsule.
- `IumrahGlassIconButton`, `IumrahHeaderGlassButton`: shared native glass circle.
- `IumrahGlassGroup`: Apple's GlassEffectContainer, not custom rendering.
- `iumrahGlass`: uses the system's glassEffect on iOS 26+, explicit chrome role,
  accessibility Reduce Transparency and an opaque fallback on earlier OS versions.
  No artificial refraction or blur used as a fake Liquid Glass.
- `iumrahField(.standard/.search/.multiline/.oneTimeCode, symbol:, invalid:)`:
  standalone fields, existing binding/keyboard/AutoFill kept, focus handling,
  disabled and validation visuals. Native glass only for search.
- `iumrahFieldSurface(..., focused:, invalid:)`: compound controls or existing
  FocusState; pass real existing validation, not a new business rule.
- `IumrahSuccessMark`: native SF Symbol replacement/bounce, respects Reduce Motion.
  The real booking-created screen still owns the pre-existing sound, one-time
  haptic and actual created booking; no payment/confirmation state is inferred.

## Adopted UI
All 11 usages of stock roundedBorder were migrated in airport board, family,
post-travel, guide catalogue, Care request and package activity fields. Additional
field migration in account/login/registration/OTP, traveler profiles, passport
editor and hotel search (including existing search FocusState). Shared button
call sites now use unified style; hotel and package CTA, configurator retry and
account controls have been migrated as well. The existing booking-created
confirmation uses the real SF Symbol and retains the existing bundled sound.
Remaining per-screen styles are intentionally migrated in Blocks 02–05, rather
than blindly replacing layouts/gestures, localized content or specialized cards.

## Validation
Run:
```sh
python3 Tests/iumrah_interface_foundation_smoke.py
python3 Tests/iumrah_native_liquid_glass_smoke.py
```
The tests are source contracts, not a Swift compiler or visual verification.
The native-glass test was updated for the shared header icon implementation and
the already-existing non-sticky root header, replacing stale pinned-header checks.
Other previously observed home/sidebar layout smoke tests are not fixed in Block 01.

## Device QA before release
Build with Xcode 26+ and the project's existing iOS deployment configuration.
- iOS 26+: verify actual glass circle and search capsule, touch, keyboard, no fake blur.
- iOS 17/18: verify opaque fallback and correct contrast in both appearances.
- iPhone compact and large, iPad, Dynamic Type, VoiceOver, Reduce Motion and
  Reduce Transparency. Ensure text wraps and tap targets remain >=44 pt.
- Verify email and phone OTP AutoFill, secure inputs, passport/date formatting,
  hotel query clearing and submission, airport filtering, Care notes and disabled
  booking/package actions.
- Exercise real booking-created confirmation in a suitable test environment:
  one sound, one haptic, no simulated or inferred payment; reduce motion enabled.
- Confirm no clipping in previously custom CTA groups and no search/card overlap.
  Header safe-area, sidebar, Home overlap and navigation redesign belong to Block 02/03.

## Delivery
The update ZIP contains repository-relative changed Swift sources, the source
contracts and this document only. It matches the existing
`iumrah-beta-update-*.zip` workflow. Do not apply it to a newer incompatible
baseline without reviewing changes. No assets, signing or workflow changes.
