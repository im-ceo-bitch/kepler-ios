#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B scripts/check_client_boundary.py
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -swift-version 5 Sources/Core/AppConfig.swift Sources/Networking/APITransport.swift \
    Tests/UnifiedBackendRoutingSmoke.swift -o "$tmp/routing"
"$tmp/routing"
