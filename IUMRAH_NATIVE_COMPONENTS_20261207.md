# iumrah — Native Navigation & Splash

- Integration baseline: original repository plus stabilization 01–02, brand normalization, Home Storefront v1/v2 and Home Style v3. This is an incremental patch, not a replacement repository.
- NavigationOverlayKit motion and renderer are byte-for-byte originals from the supplied library. A single root host wraps the five native TabView tabs on compact layouts. Existing regular-width iPad/Mac Catalyst NavigationSplitView is preserved.
- Menu: My trips, Umrah guide (existing guide entry), Support, saved trips shown under Pinned (no independent pin-management system), current owner-scoped recent activity, Create trip, search (opens existing trip search), account, overflow settings. No mock entries. Saved offers are the existing device-local Keychain-backed records, not a new account-synced list.
- NativeSplashKit: first/blur reveal variant adapted to the single iumrah wordmark, white system launch background, 0.5s reveal, original 1.28s minimum duration and 0.22s fade. No docking or startup sound. Reduce Motion, cold-launch gate, quick actions and deep links preserved.
- Verification: 16/16 NavigationOverlayKit and 16/16 NativeSplashKit portable model/timing tests passed. Swift parse and integration source checks passed. No iOS SDK here: Xcode compilation, simulator/device UI, gesture coexistence, native tab bar layering and FPS not verified.
- No workflow, backend, bundle ID, signing or version changes. XcodeGen resolves local packages from project.yml.
