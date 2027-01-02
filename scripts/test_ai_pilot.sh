#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
python3 -B Tests/iumrah_ai_product_layout.py
find Sources -path Sources/Intelligence -prune -o -name '*.swift' -print0 | xargs -0 swiftc -frontend -parse -D IUMRAH_AI_PILOT
find Sources -path Sources/Intelligence -prune -o -name '*.swift' -print0 | xargs -0 swiftc -frontend -parse
swiftc -D IUMRAH_AI_PILOT -parse-as-library "Sources/iumrah AI"/Chat/IumrahAIJourney.swift "Sources/iumrah AI"/Chat/IumrahAIProtocol.swift \
    "Sources/iumrah AI"/Catalog/IumrahAIHotel.swift Tests/IumrahAIProtocolSmoke.swift -o "$tmp/protocol"
"$tmp/protocol" Tests/iumrah_ai_stream.ndjson
swiftc -D IUMRAH_AI_PILOT -parse-as-library Sources/Core/IumrahJourneyState.swift \
    Sources/Core/IumrahFlightIntelligencePolicy.swift "Sources/iumrah AI"/Travel/IumrahAITransferPolicy.swift \
    "Sources/iumrah AI"/Travel/IumrahAIPilotAccess.swift Tests/IumrahAITransferPolicySmoke.swift -o "$tmp/transfer"
"$tmp/transfer"
