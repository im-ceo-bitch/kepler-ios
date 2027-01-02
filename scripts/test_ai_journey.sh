#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
swiftc -swift-version 5 -warnings-as-errors -D IUMRAH_AI_PILOT -parse-as-library \
    Sources/Intelligence/Chat/{IumrahAIProtocol,IumrahAIJourney}.swift \
    Sources/Intelligence/Catalog/IumrahAIHotel.swift Tests/IumrahAIJourneySmoke.swift -o "$tmp/verify"
"$tmp/verify" "${1:-Tests/iumrah_ai_journey.ndjson}"
python3 -B Tests/iumrah_ai_journey_display.py
