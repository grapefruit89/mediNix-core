#!/usr/bin/env bash
# origin: packages/geoip-allow/default.nix:24-35 (Inventur S095, main e0f8948; extrahiert #248 Phase 2)
# purpose: GeoIP-Allowlist erzeugen + nft anwenden
# invocation: writeShellApplication mediNix-geoip-allow (528)
# contract: Env: MEDINIX_GEOIP_OUT (Pflicht, :?), MEDINIX_BUILD_ALLOW_SETS (Store-Pfad)
# used-by: packages/geoip-allow/default.nix:39
# issue: #248
# status: active
set -euo pipefail
out="${MEDINIX_GEOIP_OUT:?MEDINIX_GEOIP_OUT fehlt}"
python3 "$MEDINIX_BUILD_ALLOW_SETS"
nft -f "$out"
