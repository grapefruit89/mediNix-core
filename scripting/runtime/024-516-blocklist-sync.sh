#!/usr/bin/env bash
# origin: 5-medinix-core/51-access/516-crowdsec.nix:81-93 (Inventur S024, main e0f8948; extrahiert #248 Phase 2)
# purpose: CrowdSec-CAPI-Blocklist-Sync/Count
# invocation: systemd ExecStart
# contract: Env: MEDINIX_CSCLI, MEDINIX_PYTHON3, MEDINIX_COREUTILS, MEDINIX_FRESHNESS_FILE
# used-by: 5-medinix-core/51-access/516-crowdsec.nix:499 (ExecStart)
# issue: #248
# status: active
    set -eu
    count="$(${MEDINIX_CSCLI} decisions list --all --origin CAPI --limit 0 -o json | ${MEDINIX_PYTHON3}/bin/python3 -c 'import json, sys
d = json.load(sys.stdin)
items = d if isinstance(d, list) else d.get("decisions", [])
print(len(items))
sys.exit(0 if items else 1)')"
    if [ "$count" -lt 1 ]; then
      echo "FAIL: keine aktiven CAPI-Entscheidungen (Community-Blockliste leer/abgelaufen)." >&2
      exit 1
    fi
    "$MEDINIX_COREUTILS"/bin/touch "$MEDINIX_FRESHNESS_FILE"
