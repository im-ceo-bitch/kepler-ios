#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
set -- Sources/Core/FamilyPackageTemplate.swift Sources/Core/IumrahDiscoveryPolicy.swift \
       Sources/Models/CuratedFlightRecommendationModels.swift \
       Sources/Views/Package/FamilyRepeatPolicy.swift Tests/FamilyRepeatSmoke.swift
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -swift-version 5 -warnings-as-errors -typecheck "$@"
swiftc -swift-version 6 -warnings-as-errors -whole-module-optimization "$@" -o "$tmp/repeat"
for zone in Asia/Tashkent Asia/Riyadh America/Los_Angeles Pacific/Kiritimati; do
    TZ="$zone" "$tmp/repeat"
done
