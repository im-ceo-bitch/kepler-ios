#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sources=(Sources/AppShell/TogetherNearbyPolicy.swift Tests/TogetherNearbySmoke.swift)
swiftc -swift-version 5 -warnings-as-errors -typecheck "${sources[@]}"
swiftc -swift-version 6 -warnings-as-errors "${sources[@]}" -o "$tmp/nearby"
"$tmp/nearby"
