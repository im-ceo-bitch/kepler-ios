#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sources=( Sources/Core/{FamilyGrant,FamilyAccessModels,FamilyHomePolicy,FamilyHomeAlertPolicy}.swift
          Sources/FlightEngine/FlightReferenceCatalog.swift Tests/FamilyHomePolicySmoke.swift )
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -swift-version 5 -warnings-as-errors -typecheck "${sources[@]}"
swiftc -swift-version 6 -warnings-as-errors "${sources[@]}" -o "$tmp/home"
"$tmp/home"
