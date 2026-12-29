#!/usr/bin/env bash
# origin: 5-medinix-core/51-access/516-crowdsec.nix:75-89 (Inventur S023, main e0f8948; extrahiert #248 Phase 2, Reparatur PR #260 Paket A)
# purpose: CrowdSec-Blocklist-Freshness-Gate
# invocation: systemd ExecStart
# contract: Env: MEDINIX_FRESHNESS_FILE, MEDINIX_MAX_LIST_AGE_HOURS, MEDINIX_COREUTILS; Exit!=0 bei veralteter Liste
# used-by: 5-medinix-core/51-access/516-crowdsec.nix:499 (ExecStart)
# issue: #248
# status: active
set -eu
file="$MEDINIX_FRESHNESS_FILE"
max_age=$(( "$MEDINIX_MAX_LIST_AGE_HOURS" * 3600 ))
if [ ! -s "$file" ]; then
  echo "FAIL: CrowdSec community blocklist missing ($file); refusing to run silently without a CAPI list." >&2
  exit 1
fi
now="$(${MEDINIX_COREUTILS}/bin/date +%s)"
mtime="$(${MEDINIX_COREUTILS}/bin/stat -c %Y "$file")"
if [ $((now - mtime)) -gt "$max_age" ]; then
  echo "FAIL: CrowdSec community blocklist stale ($file older than ${MEDINIX_MAX_LIST_AGE_HOURS}h)." >&2
  exit 1
fi
