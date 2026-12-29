#!/usr/bin/env bash
# origin: 5-medinix-core/57-maintenance/575-update-notifier.nix:28-48 (Inventur S054, main e0f8948; extrahiert #248 Phase 2)
# purpose: Update-Notifier via ntfy-UDS
# invocation: systemd script= + Timer
# contract: Env: MEDINIX_NTFY_UDS_PATH, MEDINIX_NTFY_UDS_URL, MEDINIX_NTFY_TOPIC
# used-by: 5-medinix-core/57-maintenance/575-update-notifier.nix:76 (script=); Unit: systemd.timers.mediNix-update-notifier = {
# issue: #248
# status: active
current=$(nix flake metadata github:grapefruit89/mediNix-core --json 2>/dev/null \
  | jq -r '.locks.nodes."mediNix-core".locked.lastModified' || echo "0")
local=$(nix flake metadata . --json 2>/dev/null \
  | jq -r '.locks.nodes."mediNix-core".locked.lastModified' || echo "0")

if [ "$current" != "$local" ] && [ "$current" != "0" ]; then
  msg="mediNix-core update available (remote=$current, local=$local) — please run nixos-rebuild"
  curl -s --unix-socket "${MEDINIX_NTFY_UDS_PATH}" -d "$msg" "${MEDINIX_NTFY_UDS_URL}/${MEDINIX_NTFY_TOPIC}" || true
  echo "$msg"
else
  echo "mediNix-core is up to date (local=$local)"
fi
