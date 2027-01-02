#!/bin/bash
# Offline checks. Does not publish an app or contact any service.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
chat=Sources/Intelligence/Chat
swiftc --version
sh scripts/test_ai_pilot.sh
bash scripts/test_ai_journey.sh
python3 -B Tests/iumrah_ai_catalogue04.py
python3 -B Tests/iumrah_ai_rich04.py
python3 -B Tests/iumrah_ai_choice_smoke.py
python3 -B Tests/iumrah_ai_action05.py
python3 -B Tests/iumrah_ai_checkout05.py
python3 -B Tests/iumrah_ai_trip05.py
python3 -B Tests/iumrah_ai_voice_wiring06.py
python3 -B Tests/iumrah_ai_core06.py
python3 -B Tests/iumrah_ai_audio06.py
python3 -B Tests/iumrah_ai_voice_wire06.py
python3 -B Tests/iumrah_ai_voice_dialog06.py
python3 -B Tests/iumrah_ai_feed07.py
python3 -B Tests/iumrah_ai_knowledge07.py
python3 -B Tests/iumrah_ai_memory07.py
python3 -B Tests/iumrah_ai_policy07.py
python3 -B Tests/iumrah_ai_onboarding09.py
python3 -B Tests/iumrah_ai_scope07.py
python3 -B Tests/iumrah_ai_privacy08.py
python3 -B Tests/iumrah_ai_chat08.py
python3 -B Tests/iumrah_ai_voice08.py
swiftc -frontend -parse -D IUMRAH_AI_PILOT -D DEBUG Sources/Intelligence/Companion/*.swift
swiftc -frontend -parse -D IUMRAH_AI_PILOT -D DEBUG "$chat"/*.swift
swiftc -frontend -parse PilotUITests/*.swift
bash -n scripts/test_ai_apple.sh
swiftc -swift-version 5 -D IUMRAH_AI_PILOT -parse-as-library "$chat"/IumrahAIReading.swift \
  "$chat"/IumrahAIFrameStats.swift Tests/IumrahAIReadingSmoke.swift -o "$tmp/reading"
"$tmp/reading"
for test in markdown composer store routing transfer; do
    python3 -B "Tests/iumrah_ai_${test}_smoke.py"
done
python3 -B Tests/iumrah_ai_long_transcript.py
python3 -B Tests/iumrah_ai_conversation_checks.py
python3 -B scripts/check_client_boundary.py
bash scripts/test_api_transport.sh
for regression in interface_foundation tab_header primary_header_routes native_components_integration native_composer_integration care_directory family_experience; do
    python3 -B "Tests/iumrah_${regression}_smoke.py"
done
echo "PASS conversation offline suite. Apple runtime, mobile network and live model are separate acceptance steps."
