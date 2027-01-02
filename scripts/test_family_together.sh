#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sources=( Sources/Core/{IumrahClientReleasePolicy,IumrahFamilyPolicy,FamilyModeState,FamilyAccessVault,FamilyGrant,FamilyCarePayload,FamilyPackageTemplate,FamilyPackageShelf,FamilyAccessModels,FamilyRevocationQueue,AppConfig,IumrahAdaptivePageModel,IumrahJourneyState,TogetherModels,TogetherReliability}.swift Sources/Networking/APITransport.swift Sources/Services/FamilyAccessService.swift Sources/Services/TogetherService.swift )
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Xcode builds the app in Swift 5 language mode, check both concurrency models.
swiftc -swift-version 5 -warnings-as-errors -typecheck "${sources[@]}" Tests/TogetherSmoke.swift
swiftc -swift-version 6 -warnings-as-errors "${sources[@]}" Tests/TogetherSmoke.swift -o "$tmp/logic"
"$tmp/logic"
if [[ -n "${1:-}" ]]; then
    printf '#!/bin/bash\nexec "%s" --worker\n' "$tmp/logic" > "$tmp/worker"
    chmod +x "$tmp/worker"
    python3 "$1/scripts/test_family_access.py" --swift "$tmp/worker"
fi
