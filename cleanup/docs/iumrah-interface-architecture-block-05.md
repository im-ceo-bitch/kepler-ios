# iumrah Interface Architecture 1.0 — Block 05: Account & Services

Source checkpoint, continuing Blocks 01–04. No change to backend, build workflows, dependencies, API models or network transports.

## Implemented

- Shared Account presentation layer: grouped headings, SF Pro semantic type styles, opaque cards/rows, existing navigation actions, read-only values separate from interactive inputs.
- Profile: keep animated ID card and rewards; place personal data, trips, benefits, settings and services in distinct groups, remove redundant service links. Restore the original guest authentication form and its scroll target. Existing sign-in, registration, SMS/email/Apple/Google flows and referral consent remain intact. The settings shortcut reaches settings; the family shortcut opens the family locator instead of traveler documents.
- Personal details: adaptive native section controls, capsule fields, focused state and date validation preserved, persistent save CTA in safe area. Account security and device sessions show loading/error/retry; verification, contact change, password and recovery forms use the same field foundation. Language sheet uses shared CTA and selection accessibility traits; appearance choices retain app-icon selection and adapt at accessibility sizes.
- Signal: shared adaptive capsule selector, distinct loading / empty / filtered / failed / cached states, refresh and retry, more usable actions.
- Support: localized hero navigation, primary chat entry for eligible sessions, actual consultant request entry for guests, common help rows; existing contacts and chat eligibility maintained. Chat contact/preferences use common rows and opaque surfaces, native Toggle labels. NativeComposer and the actual booking chat source were not changed.
- Care request: adaptive choices and visible native stepper values, bottom safe-area CTA, show only the confirmed result after submission. Reject unsuccessful/empty-ID responses before displaying success; server request payload unchanged; checkmark uses the common SF Symbol component and honors Reduce Motion.
- Pilgrims: separate from family locator, compact accessible passport rows, real loading/empty/retry states and pull to refresh. Existing scoped booking accessor used to avoid stale cross-account selections; async results checked against credential and load revision. Existing passport-access gates and upload/save methods unchanged.
- Family: shared visual treatment for selected connections and meaningful loading/empty states. Release gates, explicit consent, invite/relationship requests, push and location lifecycle remain unchanged.
- eSIM and Telegram: existing scoped booking accessor; actual usage and pending state differentiated, copy fields wrap; sample plans remain samples with disclaimer preceding them. Existing QR/activation, installation and linking actions maintained. Ziyarat city selector, real pull-to-refresh and shared page background; fallback and maps retained.
- Legacy ProfileSettings entry: common field styling, native Form/pickers retained.

## Validation and constraints

Five source smoke tests pass: interface foundation, native Liquid Glass, navigation shell, native composer integration, discovery experience. Four pre-existing test failures remain: home direct flights, home experience v2, home storefront, native components integration (legacy layout/TabView contracts). Three Swift-required tests cannot run here: dashboard cache, guest room reprice, home dual selection. No Xcode or Swift compiler in this environment. 63 protected member comparisons pass against Block 04, plus payload/route/scope checks. No claims of runtime/screenshot verification.

Block 06 must run final visual/runtime QA on supported iOS versions: profile sign-in/register OTP, long labels and Arabic RTL, keyboard/safe area, notifications and unread state, Care guest/auth/chat routing, actual Care submission and receipt, passport access after login/logout, family release/consent, eSIM and Telegram selection, rotation/Dynamic Type/Reduce Motion. Audit old test expectations rather than treating them as current evidence. Existing untranslated legacy copy has not been fully translated. Preserve actual data and native animations. No intermediate ZIP delivery; final update is cumulative after Block 06.
