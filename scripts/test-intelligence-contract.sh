#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# enterBackground schedules a real flush. Use a non-network scheme in this
# disposable configuration so the queue test never depends on DNS or connectivity.
python3 - "$tmp/AppConfig.swift" <<'PY'
from pathlib import Path
import sys
source = Path('Sources/Core/AppConfig.swift').read_text()
scheme = 'parts.scheme = "https"'
if source.count(scheme) != 1:
    raise SystemExit("Cannot isolate the analytics transport")
Path(sys.argv[1]).write_text(source.replace(scheme, 'parts.scheme = "iumrah-offline-test"'))
PY
swiftc -parse-as-library "$tmp/AppConfig.swift" Sources/Services/IumrahIntelligence.swift Tests/IntelligenceAnalyticsSmoke.swift -o "$tmp/analytics"
"$tmp/analytics"
