#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -swift-version 5 Sources/Core/AppConfig.swift Sources/Networking/APITransport.swift Tests/APITransportSmoke.swift -o "$tmp/smoke"
"$tmp/smoke"
