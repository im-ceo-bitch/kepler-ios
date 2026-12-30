#!/usr/bin/env bash
# Run both suites even when one fails; preserve a failing exit code.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
static_status=0
runtime_status=0
node --test test/*.test.mjs || static_status=$?
bash scripts/runtime-tests.sh || runtime_status=$?
printf '\nContract suite exit: %s; runtime suite exit: %s\n' "$static_status" "$runtime_status"
if (( static_status != 0 || runtime_status != 0 )); then exit 1; fi
