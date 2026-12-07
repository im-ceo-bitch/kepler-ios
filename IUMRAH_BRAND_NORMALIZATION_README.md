# iumrah — brand normalization

Manual repository overlay, based on Engineering Stabilization Blocks 01–02. Apply that update first if not yet applied.

IMPORTANT: Do not submit this ZIP to the beta ZIP auto-applier. It intentionally protects .github/workflows/testflight.yml. Extract the files into the repository root and commit the project.yml and updated TestFlight workflow together in a single commit. The previous generated iUmra.xcodeproj can be removed locally and regenerated with xcodegen generate.

Brand name: iumrah. Xcode project and scheme: iumrah. Product: iumrah.app. Widget target: iumrahwidgets. The Bundle IDs, App Store ID, team, entitlement contents, secret keys, existing technical filenames and Swift identifiers are unchanged. Historical documents and external Apple account metadata are not modified.

Verification: syntax parse of 32 Swift files passed; TypeScript typecheck passed; 71/71 backend runtime tests passed; language audit and Apple signing identity checks passed; YAML parse and target dependency checks passed. Full Xcode archive and TestFlight upload not executed in this Linux environment.

App Store Connect: edit localized App Information Name to iumrah when the app version status allows. If a Wallet pass is issued by the external production backend, deploy the corresponding server-side branding changes there only after confirming compatibility; external deployment is not included.
