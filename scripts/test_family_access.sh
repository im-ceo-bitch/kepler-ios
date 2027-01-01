#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sources=( Sources/Core/{IumrahClientReleasePolicy,IumrahFamilyPolicy,FamilyModeState,FamilyAccessVault,FamilyGrant,FamilyCarePayload,FamilyPackageTemplate,FamilyPackageShelf,FamilyAccessModels,FamilyRevocationQueue,AppConfig}.swift Sources/Networking/APITransport.swift Sources/Services/FamilyAccessService.swift Sources/State/FamilyAccessStore.swift )
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Xcode builds the app in Swift 5 language mode, check both concurrency models.
swiftc -swift-version 5 -warnings-as-errors -typecheck "${sources[@]}" Tests/FamilyAccessSmoke.swift
swiftc -swift-version 6 -warnings-as-errors "${sources[@]}" Tests/FamilyAccessSmoke.swift -o "$tmp/logic"
"$tmp/logic"
if [[ -n "${1:-}" ]]; then
    swiftc -swift-version 6 -warnings-as-errors "${sources[@]}" Tests/FamilyAccessWorker.swift -o "$tmp/worker"
    python3 "$1/scripts/test_family_access.py" --swift "$tmp/worker"
fi
