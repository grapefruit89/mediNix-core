#!/usr/bin/env bash
# origin: 5-medinix-core/52-security/528-geoip.nix:332-346 (Inventur S033, main e0f8948; extrahiert #248 Phase 2)
# purpose: GeoIP-Allowlist-Stale-Guard
# invocation: systemd ExecStart
# contract: Env: MEDINIX_MAX_AGE_HOURS, MEDINIX_COREUTILS; Exit!=0 bei Stale
# used-by: 5-medinix-core/52-security/528-geoip.nix:290 (ExecStart); Unit: systemd.services.mediNix-geoip-allow = lib.mkIf managed {
# issue: #248
# status: active
set -eu
file=/var/lib/geoip-allow/allow.nft
max_age=$(( "$MEDINIX_MAX_AGE_HOURS" * 3600 ))
if [ ! -s "$file" ]; then
  echo "FAIL: GeoIP-Allowlist fehlt ($file); Kette bleibt fail-closed zu." >&2
  exit 1
fi
now="$(${MEDINIX_COREUTILS}/bin/date +%s)"
mtime="$(${MEDINIX_COREUTILS}/bin/stat -c %Y "$file")"
if [ $((now - mtime)) -gt "$max_age" ]; then
  echo "FAIL: GeoIP-Allowlist veraltet ($file aelter als ${MEDINIX_MAX_AGE_HOURS}h)." >&2
  exit 1
fi
