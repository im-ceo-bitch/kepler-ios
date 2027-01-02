#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
find Sources -name '*.swift' -print0 | xargs -0 swiftc -frontend -parse -D IUMRAH_AI_PILOT
find Sources -name '*.swift' -print0 | xargs -0 swiftc -frontend -parse
swiftc -D IUMRAH_AI_PILOT -parse-as-library Sources/Intelligence/Chat/IumrahAIJourney.swift Sources/Intelligence/Chat/IumrahAIProtocol.swift \
    Sources/Intelligence/Catalog/IumrahAIHotel.swift Tests/IumrahAIProtocolSmoke.swift -o "$tmp/protocol"
"$tmp/protocol" Tests/iumrah_ai_stream.ndjson
swiftc -D IUMRAH_AI_PILOT -parse-as-library Sources/Core/IumrahJourneyState.swift \
    Sources/Core/IumrahFlightIntelligencePolicy.swift Sources/Intelligence/Travel/IumrahAITransferPolicy.swift \
    Sources/Intelligence/Travel/IumrahAIPilotAccess.swift Tests/IumrahAITransferPolicySmoke.swift -o "$tmp/transfer"
"$tmp/transfer"
