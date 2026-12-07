# Native Composer build hotfix — 2026-12-07

Source: TestFlight log archive 129332440296, Xcode 26.6, arm64, version 2.1.11, build 207. Preflight, Apple credentials, profiles, XcodeGen and Metal succeeded; Xcode archive failed at NativeComposerKit/Composer.swift:146:16, Swift type-check timeout on attachment panel conditional. IPA export and upload were skipped. No other compiler error was reported in this log; later errors can be masked by the first failure.

Changes:
- Split the ComposerSurface body into opaque typed view boundaries for morph layers, attachment/model panels, menu, voice layer, animation, pickers and lifecycle. Preserve persistent editor, bindings, animation constants, gestures, send/attachment semantics and public package API. Explicit CGFloat and gradient stop types reduce solver ambiguity. No AnyView, disabled feature or timeout suppression.
- Existing scripts/ci_preflight.py now parses each local package in iOS target mode and runs a genuine NativeComposerKit iPhoneOS SDK semantic typecheck on macOS before signing and archiving (Swift 5 mode, arm64 iOS 17 target). Linux prints an explicit skip for this SDK check. This does not replace the full Xcode archive.

Verified locally: all 12 package source files parsed for iOS, 17/17 platform-independent NativeComposerKit tests, composer integration source contract, navigation/splash integration, native glass source contract, home layout, flight selection, dashboard cache, language audit, Python script syntax. Full preflight did not finish within local execution limit; no iPhoneOS SDK or Xcode available here. iOS semantic typecheck, archive, signing, upload and visual behavior remain unverified until CI/device test. No workflow, version, signing, or backend files changed.

Apply after native-composer-v1. Wait for ZIP application commit before starting TestFlight on either runner. The existing CI invokes ci_preflight.py automatically.
